/// SolverState — 用于序列化/反序列化的完整状态结构
///
/// 设计原则：
/// 1. 版本化：支持状态格式的演进和兼容性检查
/// 2. 完整性：包含校验和，防止数据篡改
/// 3. 元数据：记录状态来源、时间、求解器信息
/// 4. 扩展性：预留字段供未来功能使用
///
/// 版本策略（§3.2）：
/// - 主版本（major）：破坏性变更，不兼容
/// - 次版本（minor）：功能增强，向前兼容
/// - 修订版本（patch）：错误修复，向前兼容
///
/// 序列化格式：
/// ```json
/// {
///   "version": "1.0.0",
///   "checksum": "sha256:...",
///   "createdAt": "2025-01-15T10:30:00Z",
///   "solverId": "buoyancy_equilibrium_solver_v1",
///   "solverVersion": "1.2.0",
///   "compression": "gzip",
///   "data": {
///     // 序列化后的MechanicsState数据
///   },
///   "metadata": {
///     // 额外元数据（如用户ID、实验ID等）
///   },
///   "deltaInfo": {
///     // 增量序列化信息（如基准版本、修改字段）
///   }
/// }
/// ```
library;

import 'dart:convert' show json, utf8;
import 'dart:ui' show Offset;
import 'package:meta/meta.dart' show sealed, immutable;
import 'package:crypto/crypto.dart' show sha256;

import 'mechanics_state.dart';
import 'mechanics_entity_type.dart';

// ─── SolverStateVersion ────────────────────────────────
class SolverStateVersion {
  final int major;
  final int minor;
  final int patch;
  
  const SolverStateVersion(this.major, this.minor, this.patch);  
  factory SolverStateVersion.fromString(String version) {
    final parts = version.split('.').map(int.parse).toList();
    if (parts.length != 3) {
      throw ArgumentError('版本号格式应为 X.Y.Z, 实际: $version');
    }
    return SolverStateVersion(parts[0], parts[1], parts[2]);
  }
  
  factory SolverStateVersion.current() => SolverStateVersion(1, 0, 0);
  
  @override
  String toString() => '$major.$minor.$patch';
  
  bool isCompatibleWith(SolverStateVersion other) {
    // 兼容性规则：主版本相同即为兼容
    return major == other.major;
  }
  
  bool operator ==(Object other) => 
      other is SolverStateVersion && 
      major == other.major && 
      minor == other.minor && 
      patch == other.patch;
  
  @override
  int get hashCode => Object.hash(major, minor, patch);
}

/// 压缩算法枚举
enum CompressionAlgorithm {
  none,
  gzip,
  deflate,
}

/// 增量序列化信息
class DeltaInfo {
  /// 基准状态的版本
  final SolverStateVersion baseVersion;
  
  /// 基准状态的校验和
  final String baseChecksum;
  
  /// 修改的字段列表（JSON路径格式）
  final List<String> modifiedPaths;
  
  /// 完整状态的大小（字节）
  final int fullSizeBytes;
  
  /// 增量大小（字节）
  final int deltaSizeBytes;
  
  /// 压缩比例（%）
  final double compressionRatio;
  
  const DeltaInfo({
    required this.baseVersion,
    required this.baseChecksum,
    required this.modifiedPaths,
    required this.fullSizeBytes,
    required this.deltaSizeBytes,
    required this.compressionRatio,
  });
  
  double get compressionPercentage => compressionRatio * 100.0;
  
  bool get hasDelta => deltaSizeBytes > 0 && modifiedPaths.isNotEmpty;
}

/// SolverState状态类型
enum SolverStateType {
  /// 完整状态
  full,
  
  /// 增量状态（基于某个基准状态）
  delta,
  
  /// 错误状态（序列化失败或校验失败）
  error,
}

/// 状态完整性校验结果
class IntegrityCheckResult {
  final bool isValid;
  final String? errorMessage;
  final String? expectedChecksum;
  final String? actualChecksum;
  
  const IntegrityCheckResult.valid()
      : isValid = true,
        errorMessage = null,
        expectedChecksum = null,
        actualChecksum = null;
  
  const IntegrityCheckResult.invalid(
    this.errorMessage, {
    this.expectedChecksum,
    this.actualChecksum,
  }) : isValid = false;
  
  @override
  String toString() => isValid
      ? 'IntegrityCheckResult(valid)'
      : 'IntegrityCheckResult(invalid: $errorMessage, expected: $expectedChecksum, actual: $actualChecksum)';
}

/// SolverState - 求解器状态的完整序列化结构
///
/// 设计用于长期存储和状态迁移。
@immutable
@sealed
class SolverState {
  /// 版本号
  final SolverStateVersion version;
  
  /// 状态类型
  final SolverStateType type;
  
  /// 创建时间戳（ISO 8601格式）
  final DateTime createdAt;
  
  /// 状态数据的SHA256校验和
  final String checksum;
  
  /// 求解器ID
  final String solverId;
  
  /// 求解器版本
  final String solverVersion;
  
  /// 压缩算法
  final CompressionAlgorithm compression;
  
  /// 实际的状态数据
  final MechanicsState mechanicsState;
  
  /// 额外元数据
  final Map<String, dynamic> metadata;
  
  /// 增量序列化信息（如果是增量状态）
  final DeltaInfo? deltaInfo;
  
  /// 序列化后的原始数据大小（字节）
  final int rawDataSizeBytes;
  
  /// 构造函数（私有，通过工厂方法创建）
  const SolverState._internal({
    required this.version,
    required this.type,
    required this.createdAt,
    required this.checksum,
    required this.solverId,
    required this.solverVersion,
    required this.compression,
    required this.mechanicsState,
    required this.metadata,
    this.deltaInfo,
    required this.rawDataSizeBytes,
  });
  
  /// 从MechanicsState创建新的完整SolverState
  factory SolverState.createFull({
    required MechanicsState mechanicsState,
    required String solverId,
    required String solverVersion,
    CompressionAlgorithm compression = CompressionAlgorithm.none,
    Map<String, dynamic>? metadata,
  }) {
    final now = DateTime.now().toUtc();
    final version = SolverStateVersion.current();
    
    // 计算校验和
    final serializedData = _serializeStateForChecksum(mechanicsState, metadata ?? {});
    final checksum = _computeChecksum(serializedData);
    
    final rawDataSize = serializedData.length;
    
    return SolverState._internal(
      version: version,
      type: SolverStateType.full,
      createdAt: now,
      checksum: checksum,
      solverId: solverId,
      solverVersion: solverVersion,
      compression: compression,
      mechanicsState: mechanicsState,
      metadata: metadata ?? {},
      deltaInfo: null,
      rawDataSizeBytes: rawDataSize,
    );
  }
  
  /// 从基准状态创建增量状态
  factory SolverState.createDelta({
    required SolverState baseState,
    required MechanicsState newMechanicsState,
    List<String>? modifiedPaths,
    CompressionAlgorithm compression = CompressionAlgorithm.none,
    Map<String, dynamic>? deltaMetadata,
  }) {
    final now = DateTime.now().toUtc();
    final version = SolverStateVersion.current();
    
    // 序列化新状态用于校验和
    final newData = _serializeStateForChecksum(newMechanicsState, deltaMetadata ?? {});
    final checksum = _computeChecksum(newData);
    
    // 计算增量信息
    final deltaInfo = DeltaInfo(
      baseVersion: baseState.version,
      baseChecksum: baseState.checksum,
      modifiedPaths: modifiedPaths ?? [],
      fullSizeBytes: newData.length,
      deltaSizeBytes: newData.length,
      compressionRatio: 0.0, // TODO: 实际计算压缩比例
    );
    
    final rawDataSize = newData.length;
    
    return SolverState._internal(
      version: version,
      type: SolverStateType.delta,
      createdAt: now,
      checksum: checksum,
      solverId: baseState.solverId,
      solverVersion: baseState.solverVersion,
      compression: compression,
      mechanicsState: newMechanicsState,
      metadata: {
        ...baseState.metadata,
        ...(deltaMetadata ?? {}),
        'deltaFrom': baseState.checksum,
        'deltaAt': now.toIso8601String(),
      },
      deltaInfo: deltaInfo,
      rawDataSizeBytes: rawDataSize,
    );
  }
  
  /// 从错误信息创建错误状态
  factory SolverState.createError({
    required String errorMessage,
    required String solverId,
    required String solverVersion,
    Exception? originalException,
  }) {
    final now = DateTime.now().toUtc();
    
    return SolverState._internal(
      version: SolverStateVersion.current(),
      type: SolverStateType.error,
      createdAt: now,
      checksum: 'error',
      solverId: solverId,
      solverVersion: solverVersion,
      compression: CompressionAlgorithm.none,
      mechanicsState: MechanicsState.atRest(
        entityId: 'error',
        position: Offset.zero,
        mass: 0,
        entityType: MechanicsEntityType.rigidBody,
      ), // 使用空状态
      metadata: {
        'error': errorMessage,
        'exception': originalException?.toString(),
        'stackTrace': originalException?.toString(),
      },
      deltaInfo: null,
      rawDataSizeBytes: 0,
    );
  }

  /// 获取状态ID（基于时间戳和校验和的唯一标识）
  String get id => '${createdAt.toIso8601String().replaceAll(RegExp(r'[^0-9]'), '')}_${checksum.substring(0, 8)}';
  
  /// 获取状态的哈希值（用于快速比较）
  String get fingerprint => '${version.toString()}:$checksum';
  
  /// 获取压缩后的大小估算
  int get estimatedCompressedSize {
    switch (compression) {
      case CompressionAlgorithm.none:
        return rawDataSizeBytes;
      case CompressionAlgorithm.gzip:
        return (rawDataSizeBytes * 0.6).round();
      case CompressionAlgorithm.deflate:
        return (rawDataSizeBytes * 0.7).round();
    }
  }
  
  /// 检查状态是否有效（非错误状态）
  bool get isValid => type != SolverStateType.error;
  
  /// 检查是否与指定版本兼容
  bool isCompatibleWith(SolverStateVersion otherVersion) =>
      version.isCompatibleWith(otherVersion);
  
  /// 执行完整性检查
  IntegrityCheckResult checkIntegrity() {
    if (type == SolverStateType.error) {
      return IntegrityCheckResult.invalid('状态为错误状态');
    }
    
    // 重新计算校验和
    final currentData = _serializeStateForChecksum(mechanicsState, metadata);
    final currentChecksum = _computeChecksum(currentData);
    
    if (currentChecksum != checksum) {
      return IntegrityCheckResult.invalid(
        '校验和不匹配',
        expectedChecksum: checksum,
        actualChecksum: currentChecksum,
      );
    }
    
    return IntegrityCheckResult.valid();
  }
  
  /// 转换为JSON表示（用于序列化）
  Map<String, dynamic> toJson() {
    return {
      'version': version.toString(),
      'type': type.name,
      'createdAt': createdAt.toIso8601String(),
      'checksum': checksum,
      'solverId': solverId,
      'solverVersion': solverVersion,
      'compression': compression.name,
      'data': mechanicsState.toJson(),
      'metadata': metadata,
      'deltaInfo': deltaInfo != null ? {
        'baseVersion': deltaInfo!.baseVersion.toString(),
        'baseChecksum': deltaInfo!.baseChecksum,
        'modifiedPaths': deltaInfo!.modifiedPaths,
        'fullSizeBytes': deltaInfo!.fullSizeBytes,
        'deltaSizeBytes': deltaInfo!.deltaSizeBytes,
        'compressionRatio': deltaInfo!.compressionRatio,
      } : null,
      'rawDataSizeBytes': rawDataSizeBytes,
    };
  }
  
  /// 从JSON表示恢复（用于反序列化）
  static SolverState fromJson(Map<String, dynamic> json) {
    try {
      final version = SolverStateVersion.fromString(json['version'] as String);
      final type = SolverStateType.values.firstWhere(
        (e) => e.name == json['type'],
        orElse: () => SolverStateType.full,
      );
      
      final createdAt = DateTime.parse(json['createdAt'] as String).toUtc();
      final checksum = json['checksum'] as String;
      final solverId = json['solverId'] as String;
      final solverVersion = json['solverVersion'] as String;
      
      final compression = CompressionAlgorithm.values.firstWhere(
        (e) => e.name == json['compression'],
        orElse: () => CompressionAlgorithm.none,
      );
      
      final mechanicsState = MechanicsState.fromJson(json['data'] as Map<String, dynamic>);
      final metadata = Map<String, dynamic>.from(json['metadata'] as Map<dynamic, dynamic>);
      
      DeltaInfo? deltaInfo;
      if (json['deltaInfo'] != null) {
        final deltaJson = json['deltaInfo'] as Map<dynamic, dynamic>;
        deltaInfo = DeltaInfo(
          baseVersion: SolverStateVersion.fromString(deltaJson['baseVersion'] as String),
          baseChecksum: deltaJson['baseChecksum'] as String,
          modifiedPaths: List<String>.from(deltaJson['modifiedPaths'] as List<dynamic>),
          fullSizeBytes: deltaJson['fullSizeBytes'] as int,
          deltaSizeBytes: deltaJson['deltaSizeBytes'] as int,
          compressionRatio: (deltaJson['compressionRatio'] as num).toDouble(),
        );
      }
      
      final rawDataSizeBytes = json['rawDataSizeBytes'] as int? ?? 0;
      
      return SolverState._internal(
        version: version,
        type: type,
        createdAt: createdAt,
        checksum: checksum,
        solverId: solverId,
        solverVersion: solverVersion,
        compression: compression,
        mechanicsState: mechanicsState,
        metadata: metadata,
        deltaInfo: deltaInfo,
        rawDataSizeBytes: rawDataSizeBytes,
      );
    } catch (e) {
      throw FormatException('SolverState反序列化失败: $e', e.toString());
    }
  }
  
  @override
  String toString() => 'SolverState(id: $id, type: $type, solver: $solverId, size: $rawDataSizeBytes B)';
  
  // === 私有辅助方法 ===
  
  /// 序列化状态数据用于计算校验和
  static String _serializeStateForChecksum(
    MechanicsState state,
    Map<String, dynamic> metadata,
  ) {
    final json = {
      'state': state.toJson(),
      'metadata': metadata,
    };
    
    // 使用确定性的JSON序列化（按字母顺序排序键）
    return _toSortedJsonString(json);
  }
  
  /// 计算字符串的SHA256校验和
  static String _computeChecksum(String data) {
    final bytes = utf8.encode(data);
    final digest = sha256.convert(bytes);
    return 'sha256:${digest.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join()}';
  }
  
  /// 将Map转换为按键排序的JSON字符串
  static String _toSortedJsonString(Map<String, dynamic> data) {
    // 深度排序所有键
    final sorted = _deepSortKeys(data);
    return json.encode(sorted);
  }
  
  /// 深度递归排序Map的键
  static Map<String, dynamic> _deepSortKeys(Map<String, dynamic> json) {
    final sorted = <String, dynamic>{};
    
    final keys = json.keys.toList()..sort();
    for (final key in keys) {
      final value = json[key];
      if (value is Map<String, dynamic>) {
        sorted[key] = _deepSortKeys(value);
      } else if (value is List<dynamic>) {
        sorted[key] = _deepSortList(value);
      } else {
        sorted[key] = value;
      }
    }
    
    return sorted;
  }
  
  /// 深度排序列表中的Map元素
  static List<dynamic> _deepSortList(List<dynamic> list) {
    return list.map((item) {
      if (item is Map<String, dynamic>) {
        return _deepSortKeys(item);
      } else if (item is List<dynamic>) {
        return _deepSortList(item);
      } else {
        return item;
      }
    }).toList();
  }
}

/// SolverState实用工具类
class SolverStateUtil {
  /// 计算状态大小类别
  static String sizeCategory(int bytes) {
    if (bytes < 1024) {
      return '\${bytes}B';
    } else if (bytes < 1024 * 1024) {
      return '\${(bytes / 1024).toStringAsFixed(1)}KB';
    } else {
      return '\${(bytes / (1024 * 1024)).toStringAsFixed(1)}MB';
    }
  }
  
  /// 计算压缩建议（基于大小）
  static CompressionAlgorithm recommendCompression(int bytes) {
    if (bytes > 1024 * 1024) { // > 1MB
      return CompressionAlgorithm.gzip;
    } else if (bytes > 1024 * 10) { // > 10KB
      return CompressionAlgorithm.deflate;
    } else {
      return CompressionAlgorithm.none;
    }
  }
  
  /// 比较两个状态的差异
  static List<String> compareStates(SolverState state1, SolverState state2) {
    final differences = <String>[];
    
    if (state1.version != state2.version) {
      differences.add('版本不同: \${state1.version} vs \${state2.version}');
    }
    
    if (state1.checksum != state2.checksum) {
      differences.add('校验和不同');
    }
    
    if (state1.solverId != state2.solverId) {
      differences.add('求解器不同: \${state1.solverId} vs \${state2.solverId}');
    }
    
    // TODO: 更深入的MechanicsState比较
    
    return differences;
  }
  
  /// 估算状态存储成本（简化模型）
  static double estimateStorageCost(SolverState state, double costPerMB) {
    final bytes = state.estimatedCompressedSize;
    final megabytes = bytes / (1024 * 1024);
    return megabytes * costPerMB;
  }
  
  /// 获取状态的年龄（天数）
  static int getAgeInDays(SolverState state) {
    final now = DateTime.now().toUtc();
    return now.difference(state.createdAt).inDays;
  }
  
  /// 检查状态是否已过期（超过最大年龄）
  static bool isExpired(SolverState state, int maxAgeDays) {
    return getAgeInDays(state) > maxAgeDays;
  }
}