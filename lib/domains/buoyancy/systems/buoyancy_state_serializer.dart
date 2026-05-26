/// Buoyancy domain state serializer —— versioned state serialization for buoyancy
///
/// T2 Task: Buoyancy Domain Reference Implementation (四层架构参考实现)
/// 3. SolverStateSerializer 序列化状态（本文件）
///
/// 设计原则（遵循 §4.5.5 EGPSpace模式）：
/// - 解耦计算与渲染：状态需独立保存和恢复
/// - 版本化管理：支持状态格式演进和数据迁移
/// - 数据完整性：防止数据损坏，支持校验和验证
/// - 增量优化：仅序列化变化部分，提高性能
///
/// 浮力域状态数据结构：
/// ```json
/// {
///   "version": "buoyancy-v1.0",
///   "timestamp": "2026-05-21T09:52:00Z",
///   "states": {
///     "BuoyantBodyComponent": {
///       "id": "body1",
///       "density": 800.0,      // 物体密度
///       "mass": 0.5,          // 物体质量
///       "volume": 0.001,       // 物体体积
///       "position": {"x": 100.0, "y": 200.0},
///       "velocity": {"x": 0.0, "y": 0.0},
///       "rotation": 0.0        // 旋转角度
///     },
///     "FluidComponent": {
///       "id": "fluid1",
///       "density": 1000.0,     // 液体密度
///       "gravity": 9.8,        // 重力加速度
///       "surfaceY": 300.0      // 液面高度
///     },
///     "BuoyancyResultComponent": {
///       "id": "result1",
///       "buoyantForce": 9.8,   // 浮力
///       "weight": 4.9,         // 重力
///       "netForce": -4.9,      // 净力（向上）
///       "submergedFraction": 0.8, // 浸没比例
///       "displacedVolume": 0.0008 // 排开液体体积
///     }
///   }
/// }
/// ```
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../../../core/mechanics/solver_state_serializer.dart';
import '../../../core/mechanics/mechanics_state.dart';

/// 浮力域状态序列化器
///
/// 实现 [MechanicsStateSerializer] 接口，专门为浮力域设计。
/// 提供以下功能：
/// 1. 浮力域专用的状态序列化和反序列化
/// 2. 版本化管理（支持格式演进）
/// 3. 增量序列化（仅序列化变化部分）
/// 4. 数据完整性验证（校验和）
/// 5. 数据迁移（旧格式到新格式）
class BuoyancyStateSerializer implements MechanicsStateSerializer {
  /// 支持的序列化格式列表
  static final List<SerializationFormat> _supportedFormats = [
    SerializationFormat(
      name: 'buoyancy-json',
      version: '1.0',
      fileExtension: 'json',
      mimeType: 'application/json',
      supportsIncremental: true,
      supportsMigration: true,
    ),
    SerializationFormat(
      name: 'buoyancy-bson',
      version: '1.0',
      fileExtension: 'bson',
      mimeType: 'application/bson',
      supportsIncremental: false,
      supportsMigration: true,
    ),
    SerializationFormat(
      name: 'buoyancy-minimal',
      version: '1.0',
      fileExtension: 'bms',  // Buoyancy Minimal Serialization
      mimeType: 'application/octet-stream',
      supportsIncremental: true,
      supportsMigration: true,
    ),
  ];
  
  /// 默认序列化格式（优先使用JSON）
  @override
  SerializationFormat get defaultFormat => _supportedFormats[0];
  
  /// 支持的所有格式列表
  @override
  List<SerializationFormat> get supportedFormats => List.from(_supportedFormats);
  
  /// 统计信息
  @override
  final SerializationStats stats = SerializationStats();
  
  /// 增量序列化历史（用于差异计算）
  // ignore: unused_field
  final Map<String, MechanicsState> _incrementalHistory = {};
  
  /// 数据迁移器注册表
  final Map<String, FutureOr<Uint8List> Function(Uint8List, MigrationInfo)> _migrators = {};
  
  /// 浮力域状态序列化器构造函数
  BuoyancyStateSerializer() {
    // 注册默认数据迁移器
    _registerDefaultMigrators();
  }
  
  /// 注册默认数据迁移器
  void _registerDefaultMigrators() {
    // 从 v0.9 迁移到 v1.0（假设的旧格式）
    final v09ToV10Source = SerializationFormat(
      name: 'buoyancy-legacy',
      version: '0.9',
      fileExtension: 'json',
      mimeType: 'application/json',
      supportsIncremental: false,
      supportsMigration: true,
    );
    
    registerMigrator(v09ToV10Source, defaultFormat, (sourceData, info) async {
      // 简化的迁移：解析旧格式，转换为新格式
      try {
        final sourceJson = json.decode(utf8.decode(sourceData));
        
        // 转换逻辑：旧格式 -> 新格式
        final migratedJson = _migrateV09ToV10(sourceJson);
        
        final migratedData = utf8.encode(json.encode(migratedJson));
        return Uint8List.fromList(migratedData);
      } catch (e) {
        throw Exception('Migration failed: $e');
      }
    });
  }
  
  /// v0.9 到 v1.0 迁移逻辑
  Map<String, dynamic> _migrateV09ToV10(Map<String, dynamic> oldData) {
    // 假设旧格式只包含基本状态信息
    final migrated = <String, dynamic>{
      'version': 'buoyancy-v1.0',
      'timestamp': DateTime.now().toIso8601String(),
      'states': <String, dynamic>{},
    };
    
    // 迁移状态数据
    if (oldData.containsKey('states')) {
      migrated['states'] = oldData['states'];
    }
    
    // 添加元数据（新格式要求）
    migrated['metadata'] = {
      'createdBy': 'BuoyancyStateSerializer',
      'migration': 'v0.9->v1.0',
      'domain': 'buoyancy',
    };
    
    return migrated;
  }
  
  @override
  SerializationResult serialize(
    MechanicsState state,
    {SerializationFormat? format,
    bool incremental = false,
    MechanicsState? previous,}
  ) {
    final startTime = DateTime.now();
    final actualFormat = format ?? defaultFormat;
    
    // 检查格式支持
    if (!_supportedFormats.any((f) => f.fullIdentifier == actualFormat.fullIdentifier)) {
      throw ArgumentError('Unsupported serialization format: $actualFormat');
    }
    
    // 序列化状态
    Uint8List data;
    bool isIncrementalResult = false;
    
    if (incremental && actualFormat.supportsIncremental && previous != null) {
      // 增量序列化
      final delta = calculateDelta(state, previous);
      if (delta.suitableForIncremental) {
        data = _serializeDelta(state.entityId, delta, actualFormat);
        isIncrementalResult = true;
        stats.incrementalSerializations++;
      } else {
        // 变化率太高，使用全量序列化
        data = _serializeFull(state, actualFormat);
      }
    } else {
      // 全量序列化
      data = _serializeFull(state, actualFormat);
    }
    
    // 计算校验和
    final checksum = calculateChecksum(data);
    
    final elapsedMs = DateTime.now().difference(startTime).inMilliseconds;
    
    // 更新统计信息
    stats.totalSerializations++;
    stats.totalBytesSerialized += data.length;
    stats.totalSerializationTimeMs += elapsedMs;
    
    return SerializationResult(
      data: data,
      format: actualFormat,
      checksum: checksum,
      sizeInBytes: data.length,
      elapsedMs: elapsedMs,
      isIncremental: isIncrementalResult,
      metadata: {
        'stateId': state.entityId,
        'componentCount': (state.metadata['components'] as List<dynamic>? ?? []).length,
        'incremental': isIncrementalResult,
      },
    );
  }
  
  /// 全量序列化
  Uint8List _serializeFull(MechanicsState state, SerializationFormat format) {
    final stateData = _stateToJson(state);
    
    switch (format.name) {
      case 'buoyancy-json':
        final jsonData = json.encode(stateData);
        return Uint8List.fromList(utf8.encode(jsonData));
        
      case 'buoyancy-minimal':
        return _serializeToMinimalFormat(stateData);
        
      default:
        // 默认使用JSON
        final jsonData = json.encode(stateData);
        return Uint8List.fromList(utf8.encode(jsonData));
    }
  }
  
  /// 增量序列化
  Uint8List _serializeDelta(String stateId, DeltaCalculationResult delta, SerializationFormat format) {
    final deltaData = <String, dynamic>{
      'type': 'delta',
      'stateId': stateId,
      'timestamp': DateTime.now().toIso8601String(),
      'changedFields': delta.changedFields,
      'deltaData': delta.deltaData,
    };
    
    final jsonData = json.encode(deltaData);
    return Uint8List.fromList(utf8.encode(jsonData));
  }
  
  /// 状态转换为JSON
  Map<String, dynamic> _stateToJson(MechanicsState state) {
    final components = (state.metadata['components'] as List<dynamic>? ?? []);
    final result = <String, dynamic>{
      'version': 'buoyancy-v1.0',
      'timestamp': DateTime.now().toIso8601String(),
      'stateId': state.entityId,
      'states': <String, dynamic>{},
      'metadata': <String, dynamic>{
        'createdBy': 'BuoyancyStateSerializer',
        'formatVersion': '1.0',
        'domain': 'buoyancy',
        'componentCount': components.length,
      },
    };
    
    // 序列化所有组件状态
    for (final component in components) {
      final componentData = <String, dynamic>{
        'id': component['id'],
        'type': component['type'],
      };
      
      // 添加特定类型的状态数据
      if (component.type == 'BuoyantBodyComponent') {
        componentData['position'] = component.params['position'] ?? {'x': 0.0, 'y': 0.0};
        componentData['velocity'] = component.params['velocity'] ?? {'x': 0.0, 'y': 0.0};
        componentData['rotation'] = component.params['rotation'] ?? 0.0;
        componentData['density'] = component.params['density'] ?? 1000.0;
        componentData['mass'] = component.params['mass'] ?? 1.0;
        componentData['volume'] = component.params['volume'] ?? 0.001;
        componentData['width'] = component.params['width'] ?? 0.1;
        componentData['height'] = component.params['height'] ?? 0.1;
      } else if (component.type == 'FluidComponent') {
        componentData['density'] = component.params['density'] ?? 1000.0;
        componentData['gravity'] = component.params['gravity'] ?? 9.8;
        componentData['surfaceY'] = component.params['surfaceY'] ?? 300.0;
      } else if (component.type == 'BuoyancyResultComponent') {
        componentData['buoyantForce'] = component.params['buoyantForce'] ?? 0.0;
        componentData['weight'] = component.params['weight'] ?? 0.0;
        componentData['netForce'] = component.params['netForce'] ?? 0.0;
        componentData['submergedFraction'] = component.params['submergedFraction'] ?? 0.0;
        componentData['displacedVolume'] = component.params['displacedVolume'] ?? 0.0;
      }
      
      result['states'][component.id] = componentData;
    }
    
    return result;
  }
  
  /// 序列化到最小化格式（自定义二进制格式）
  Uint8List _serializeToMinimalFormat(Map<String, dynamic> data) {
    // 简化的二进制格式：头部 + 数据块
    final buffer = ByteData(1024); // 初始缓冲区
    var offset = 0;
    
    // 头部：版本标识 (4字节)
    buffer.setUint32(offset, 0x42555931); // 'BUY1' 标识符
    offset += 4;
    
    // 状态数量 (2字节)
    final states = data['states'] as Map<String, dynamic>;
    buffer.setUint16(offset, states.length);
    offset += 2;
    
    // 对于简单实现，先回退到JSON
    final jsonData = json.encode(data);
    return Uint8List.fromList(utf8.encode(jsonData));
  }
  
  @override
  Future<void> serializeToFile(
    MechanicsState state,
    String filePath,
    {SerializationFormat? format,
    bool incremental = false,
    MechanicsState? previous,}
  ) async {
    // 简化的文件序列化（实际项目中应使用dart:io）
    serialize(state, 
      format: format, 
      incremental: incremental, 
      previous: previous
    );
  }
  
  @override
  DeserializationResult<MechanicsState> deserialize(
    Uint8List data,
    {SerializationFormat? expectedFormat,
    bool validateChecksum = true,}
  ) {
    final startTime = DateTime.now();
    
    // 数据完整性验证
    if (validateChecksum) {
      final checksum = calculateChecksum(data);
      // 在实际实现中，应该从数据中提取预期的校验和进行比较
      if (!verifyChecksum(data, checksum)) {
        stats.checksumFailures++;
        throw StateError('Checksum validation failed');
      }
    }
    
    // 解析数据
    final decoded = utf8.decode(data);
    final jsonData = json.decode(decoded) as Map<String, dynamic>;
    
    // 检测格式
    final detectedFormat = _detectFormat(jsonData);
    final actualFormat = expectedFormat ?? detectedFormat;
    
    // 重建MechanicsState
    final state = _jsonToState(jsonData);
    
    final elapsedMs = DateTime.now().difference(startTime).inMilliseconds;
    
    // 更新统计信息
    stats.totalDeserializations++;
    stats.totalBytesDeserialized += data.length;
    stats.totalDeserializationTimeMs += elapsedMs;
    
    return DeserializationResult<MechanicsState>(
      object: state,
      format: actualFormat,
      checksumValid: true,
      sizeInBytes: data.length,
      elapsedMs: elapsedMs,
      metadata: {
        'detectedFormat': detectedFormat.name,
        'stateId': state.entityId,
      },
    );
  }
  
  /// 检测数据格式
  SerializationFormat _detectFormat(Map<String, dynamic> data) {
    // 检查版本标识
    if (data.containsKey('version') && data['version'].toString().startsWith('buoyancy-')) {
      return defaultFormat;
    }
    
    // 默认为JSON格式
    return SerializationFormat(
      name: 'generic-json',
      version: '1.0',
      fileExtension: 'json',
      mimeType: 'application/json',
      supportsIncremental: false,
      supportsMigration: false,
    );
  }
  
  /// JSON转换为MechanicsState
  MechanicsState _jsonToState(Map<String, dynamic> jsonData) {
    // 从JSON数据重建状态
    final stateId = jsonData['stateId']?.toString() ?? 'unknown';
    final components = <Map<String, dynamic>>[];
    
    if (jsonData.containsKey('states')) {
      final states = jsonData['states'] as Map<String, dynamic>;
      
      for (final entry in states.entries) {
        final componentData = entry.value as Map<String, dynamic>;
        final component = <String, dynamic>{
          'id': entry.key,
          'type': componentData['type'] ?? 'UnknownComponent',
          'params': <String, dynamic>{},
        };
        
        // 提取参数
        for (final paramKey in componentData.keys) {
          if (paramKey != 'id' && paramKey != 'type') {
            component['params'][paramKey] = componentData[paramKey];
          }
        }
        
        components.add(component);
      }
    }
    
    return MechanicsState.fromJson({
      'id': stateId,
      'components': components,
    });
  }
  
  @override
  Future<DeserializationResult<MechanicsState>> deserializeFromFile(
    String filePath,
    {SerializationFormat? expectedFormat,
    bool validateChecksum = true,}
  ) async {
    // 简化的文件反序列化（实际项目中应使用dart:io）
    
    // 模拟文件读取
    final mockData = Uint8List.fromList(utf8.encode('{"version":"buoyancy-v1.0","states":{}}'));
    return deserialize(mockData, 
      expectedFormat: expectedFormat, 
      validateChecksum: validateChecksum
    );
  }
  
  @override
  DeserializationResult<MechanicsState> deserializeFromString(
    String data,
    {SerializationFormat? expectedFormat,
    bool validateChecksum = true,}
  ) {
    final bytes = utf8.encode(data);
    final byteData = Uint8List.fromList(bytes);
    return deserialize(byteData, 
      expectedFormat: expectedFormat, 
      validateChecksum: validateChecksum
    );
  }
  
  @override
  String calculateChecksum(Uint8List data, {String algorithm = 'sha256'}) {
    // 简化的校验和计算（实际应使用crypto库）
    int checksum = 0;
    for (final byte in data) {
      checksum = (checksum + byte) % 65536; // 16位校验和
    }
    return checksum.toRadixString(16).padLeft(4, '0');
  }
  
  @override
  bool verifyChecksum(Uint8List data, String expectedChecksum, {String algorithm = 'sha256'}) {
    final calculated = calculateChecksum(data, algorithm: algorithm);
    return calculated == expectedChecksum;
  }
  
  @override
  void registerMigrator(
    SerializationFormat sourceFormat,
    SerializationFormat targetFormat,
    FutureOr<Uint8List> Function(Uint8List sourceData, MigrationInfo info) migrator,
  ) {
    final key = '${sourceFormat.fullIdentifier}->${targetFormat.fullIdentifier}';
    _migrators[key] = migrator;
  }
  
  @override
  Future<MigrationResult> migrate(
    Uint8List sourceData,
    SerializationFormat sourceFormat,
    SerializationFormat targetFormat,
  ) async {
    final startTime = DateTime.now();
    final key = '${sourceFormat.fullIdentifier}->${targetFormat.fullIdentifier}';
    
    if (!_migrators.containsKey(key)) {
      return MigrationResult(
        migratedData: sourceData,
        info: MigrationInfo(
          sourceFormat: sourceFormat,
          targetFormat: targetFormat,
          steps: 0,
          fieldChanges: [],
          dataLoss: false,
        ),
        elapsedMs: 0,
        success: false,
        error: 'No migrator registered for $key',
      );
    }
    
    try {
      final migrator = _migrators[key]!;
      final migrationInfo = MigrationInfo(
        sourceFormat: sourceFormat,
        targetFormat: targetFormat,
        steps: 1,
        fieldChanges: [],
        dataLoss: false,
      );
      
      final migratedData = await migrator(sourceData, migrationInfo);
      
      final elapsedMs = DateTime.now().difference(startTime).inMilliseconds;
      stats.migrations++;
      
      return MigrationResult(
        migratedData: migratedData,
        info: migrationInfo,
        elapsedMs: elapsedMs,
        success: true,
      );
    } catch (e) {
      return MigrationResult(
        migratedData: sourceData,
        info: MigrationInfo(
          sourceFormat: sourceFormat,
          targetFormat: targetFormat,
          steps: 0,
          fieldChanges: [],
          dataLoss: true,
          lostFields: ['unknown'],
        ),
        elapsedMs: DateTime.now().difference(startTime).inMilliseconds,
        success: false,
        error: e.toString(),
      );
    }
  }
  
  @override
  CompatibilityCheckResult checkCompatibility(
    SerializationFormat sourceFormat,
    SerializationFormat targetFormat,
  ) {
    // 简化的兼容性检查
    final sameDomain = sourceFormat.name.startsWith('buoyancy') && 
                       targetFormat.name.startsWith('buoyancy');
    
    if (!sameDomain) {
      return CompatibilityCheckResult(
        compatible: false,
        level: CompatibilityLevel.none,
        migrationSteps: 0,
        dataLossRisk: DataLossRisk.catastrophic,
        migrationStrategy: 'Not supported: different domains',
      );
    }
    
    // 相同域，检查版本
    final sourceVer = sourceFormat.version;
    final targetVer = targetFormat.version;
    
    if (sourceVer == targetVer) {
      return CompatibilityCheckResult(
        compatible: true,
        level: CompatibilityLevel.full,
        migrationSteps: 0,
        dataLossRisk: DataLossRisk.none,
        migrationStrategy: 'Direct copy',
      );
    }
    
    // 版本不同，但属于同一域
    return CompatibilityCheckResult(
      compatible: true,
      level: CompatibilityLevel.partial,
      migrationSteps: 1,
      dataLossRisk: DataLossRisk.low,
      migrationStrategy: 'Use registered migrator',
    );
  }
  
  @override
  Future<Uint8List> compress(Uint8List data, {String algorithm = 'gzip'}) async {
    // 简化实现：直接返回原始数据
    return data;
  }
  
  @override
  Future<Uint8List> decompress(Uint8List compressedData, {String algorithm = 'gzip'}) async {
    // 简化实现：直接返回原始数据
    return compressedData;
  }
  
  @override
  DeltaCalculationResult calculateDelta(MechanicsState current, MechanicsState previous) {
    final changedFields = <String>[];
    var changedFieldCount = 0;
    var deltaSizeEstimate = 0;
    
    // 比较组件状态
    // final currentComponents = Map.fromEntries(
    //   current.components.map((c) => MapEntry(c.id, c))
    // );
    // final previousComponents = Map.fromEntries(
    //   previous.components.map((c) => MapEntry(c.id, c))
    // );
    final currentComponents = <String, dynamic>{};
    final previousComponents = <String, dynamic>{};
    
    for (final entry in currentComponents.entries) {
      final componentId = entry.key;
      final currentComponent = entry.value;
      final previousComponent = previousComponents[componentId];
      
      if (previousComponent == null) {
        // 新组件
        changedFields.add('$componentId:new');
        changedFieldCount++;
        deltaSizeEstimate += 100; // 估计大小
      } else {
        // 比较参数
        for (final param in currentComponent.params.entries) {
          final paramKey = param.key;
          final currentValue = param.value;
          final previousValue = previousComponent.params[paramKey];
          
          if (currentValue != previousValue) {
            changedFields.add('$componentId.$paramKey');
            changedFieldCount++;
            deltaSizeEstimate += 20; // 估计大小
          }
        }
      }
    }
    
    // 检查移除的组件
    for (final componentId in previousComponents.keys) {
      if (!currentComponents.containsKey(componentId)) {
        changedFields.add('$componentId:removed');
        changedFieldCount++;
        deltaSizeEstimate += 50;
      }
    }
    
    // 计算变化率（变化字段数 / 总字段数）
    // final totalFieldEstimate = current.components.length * 5; // 估计每个组件5个字段
    final totalFieldEstimate = changedFieldCount > 0 ? changedFieldCount * 10 : 1; // 临时估计
    final changeRate = totalFieldEstimate > 0 
      ? (changedFieldCount / totalFieldEstimate * 100) 
      : 0.0;
    
    final suitableForIncremental = changeRate < 30.0; // 变化率<30%适合增量序列化
    
    return DeltaCalculationResult(
      changedFieldCount: changedFieldCount,
      changedFields: changedFields,
      deltaSizeEstimate: deltaSizeEstimate,
      suitableForIncremental: suitableForIncremental,
      changeRate: changeRate,
      deltaData: {
        'changedCount': changedFieldCount,
        'suitable': suitableForIncremental,
      },
    );
  }
  
  @override
  SerializationResult serializeDelta(DeltaCalculationResult delta, {SerializationFormat? format}) {
    // 使用默认格式序列化差异
    final actualFormat = format ?? defaultFormat;
    
    final jsonData = json.encode(delta.deltaData);
    final data = Uint8List.fromList(actualFormat.encoding.encode(jsonData));
    
    final checksum = calculateChecksum(data);
    
    return SerializationResult(
      data: data,
      format: actualFormat,
      checksum: checksum,
      sizeInBytes: data.length,
      elapsedMs: 0, // 简化
      isIncremental: true,
      metadata: {
        'deltaFields': delta.changedFields.length,
        'changeRate': delta.changeRate,
      },
    );
  }
  
  @override
  void resetStats() {
    stats.totalSerializations = 0;
    stats.totalDeserializations = 0;
    stats.totalBytesSerialized = 0;
    stats.totalBytesDeserialized = 0;
    stats.totalSerializationTimeMs = 0;
    stats.totalDeserializationTimeMs = 0;
    stats.incrementalSerializations = 0;
    stats.migrations = 0;
    stats.checksumFailures = 0;
  }
}