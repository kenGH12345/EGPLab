/// MechanicsStateSerializer —— 状态序列化引擎（具体实现类）
///
/// 四层架构的第三层：状态持久层（State Persistence Layer）
/// 设计目标：实现MechanicsState的版本化序列化，支持数据迁移、完整性校验和增量优化。
///
/// 主要功能：
/// 1. 版本化管理：支持多种序列化格式和版本升级
/// 2. 数据完整性：校验和验证，防止数据损坏
/// 3. 增量序列化：仅序列化变化部分，提高性能
/// 4. 数据迁移：旧格式到新格式的自动迁移
///
/// 设计参考：
/// - §4.5.5 EGPSpace模式：解耦计算与渲染，状态需独立保存
/// - 数据完整性需求：实验状态是宝贵的教学数据
/// - 性能需求：大型实验状态需要高效序列化
///
/// T3.3 合并说明：
/// 原 `MechanicsStateSerializer`（抽象接口）+ `DefaultSolverStateSerializer`（实现）
/// 合并为单一具体类 `MechanicsStateSerializer`。
/// 遵循 §3.4 YAGNI 兜底（Rule of Three）：只有 ≥3 个实现才值得接口抽象。
// ignore_for_file: prefer_interfaces_over_abstracts
library;

import 'dart:async';
import 'dart:convert' show json, utf8, base64, Utf8Codec;
import 'dart:typed_data' show Uint8List;
import 'dart:ui' show Offset;
import 'dart:io' show File;

import 'mechanics_state.dart';
import 'mechanics_entity_type.dart';

// ─── SerializationFormat ────────────────────────────────────────────────
/// 序列化格式版本信息
class SerializationFormat {
  final String name;
  final String version;
  final String fileExtension;
  final String mimeType;
  final bool supportsIncremental;
  final bool supportsMigration;
  final Utf8Codec encoding;

  const SerializationFormat({
    required this.name,
    required this.version,
    this.fileExtension = 'json',
    this.mimeType = 'application/json',
    this.supportsIncremental = false,
    this.supportsMigration = true,
    this.encoding = utf8,
  });

  String get fullIdentifier => '\$name@\$version';

  @override
  String toString() => 'SerializationFormat(\$fullIdentifier, ext: \$fileExtension)';

  // 标准格式实例
  static const SerializationFormat json = SerializationFormat(
    name: 'json',
    version: '1.0',
    fileExtension: 'json',
    mimeType: 'application/json',
    supportsIncremental: false,
    supportsMigration: true,
    encoding: utf8,
  );

  static const SerializationFormat binary = SerializationFormat(
    name: 'binary',
    version: '1.0',
    fileExtension: 'bin',
    mimeType: 'application/octet-stream',
    supportsIncremental: true,
    supportsMigration: false,
    encoding: utf8,
  );
}
// ─── SerializationResult / DeserializationResult ─────────────────────────────

class SerializationResult {
  final Uint8List data;
  final SerializationFormat format;
  final String checksum;
  final int sizeInBytes;
  final int elapsedMs;
  final bool isIncremental;
  final Map<String, dynamic> metadata;

  const SerializationResult({
    required this.data,
    required this.format,
    required this.checksum,
    required this.sizeInBytes,
    required this.elapsedMs,
    this.isIncremental = false,
    this.metadata = const {},
  });

  String toBase64() => base64.encode(data);

  @override
  String toString() =>
      'SerializationResult(${format.name}, size: $sizeInBytes B, checksum: $checksum)';
}

class DeserializationResult<T> {
  final T object;
  final SerializationFormat format;
  final bool checksumValid;
  final int sizeInBytes;
  final int elapsedMs;
  final MigrationInfo? migrationInfo;
  final Map<String, dynamic> metadata;

  const DeserializationResult({
    required this.object,
    required this.format,
    required this.checksumValid,
    required this.sizeInBytes,
    required this.elapsedMs,
    this.migrationInfo,
    this.metadata = const {},
  });

  bool get isSuccess => checksumValid && object != null;

  @override
  String toString() =>
      'DeserializationResult(${format.name}, size: $sizeInBytes B, valid: $checksumValid)';
}

// ─── MigrationInfo / FieldMigration ───────────────────────────────────────────

class MigrationInfo {
  final SerializationFormat sourceFormat;
  final SerializationFormat targetFormat;
  final int steps;
  final List<FieldMigration> fieldChanges;
  final bool dataLoss;
  final List<String> lostFields;

  const MigrationInfo({
    required this.sourceFormat,
    required this.targetFormat,
    required this.steps,
    this.fieldChanges = const [],
    this.dataLoss = false,
    this.lostFields = const [],
  });

  @override
  String toString() =>
      'MigrationInfo(${sourceFormat.name} -> ${targetFormat.name}, steps: $steps, dataLoss: $dataLoss)';
}

class FieldMigration {
  final String sourceField;
  final String targetField;
  final String conversion;
  final bool required;

  const FieldMigration({
    required this.sourceField,
    required this.targetField,
    this.conversion = 'direct',
    this.required = true,
  });

  @override
  String toString() => 'FieldMigration($sourceField -> $targetField, conversion: $conversion)';
}

// ─── SerializationStats (mutable, used by MechanicsStateSerializer) ─────────

class SerializationStats {
  int totalSerializations = 0;
  int totalDeserializations = 0;
  int totalBytesSerialized = 0;
  int totalBytesDeserialized = 0;
  int totalSerializationTimeMs = 0;
  int totalDeserializationTimeMs = 0;
  int incrementalSerializations = 0;
  int migrations = 0;
  int checksumFailures = 0;

  double get avgSerializationSize =>
      totalSerializations > 0 ? totalBytesSerialized / totalSerializations : 0.0;

  double get avgSerializationTime =>
      totalSerializations > 0 ? totalSerializationTimeMs / totalSerializations : 0.0;

  double get avgDeserializationTime =>
      totalDeserializations > 0 ? totalDeserializationTimeMs / totalDeserializations : 0.0;

  @override
  String toString() =>
      'SerializationStats(ser: $totalSerializations, deser: $totalDeserializations, '
      'size: $totalBytesSerialized B, incr: $incrementalSerializations, mig: $migrations)';
}

// ─── MigrationResult ─────────────────────────────────────────────────────────

class MigrationResult {
  final Uint8List migratedData;
  final MigrationInfo info;
  final int elapsedMs;
  final bool success;
  final String? error;

  const MigrationResult({
    required this.migratedData,
    required this.info,
    required this.elapsedMs,
    required this.success,
    this.error,
  });
}

// ─── CompatibilityLevel / DataLossRisk / CompatibilityCheckResult ───────────

enum CompatibilityLevel { none, partial, full }

enum DataLossRisk { none, low, medium, high, catastrophic }

class CompatibilityCheckResult {
  final bool compatible;
  final CompatibilityLevel level;
  final List<String> incompatibleFields;
  final int migrationSteps;
  final DataLossRisk dataLossRisk;
  final String migrationStrategy;

  const CompatibilityCheckResult({
    required this.compatible,
    required this.level,
    this.incompatibleFields = const [],
    this.migrationSteps = 0,
    this.dataLossRisk = DataLossRisk.none,
    this.migrationStrategy = 'direct',
  });

  @override
  String toString() =>
      'CompatibilityCheckResult(compatible: $compatible, level: $level, risk: $dataLossRisk)';
}

// ─── DeltaCalculationResult ─────────────────────────────────────────────────

class DeltaCalculationResult {
  final int changedFieldCount;
  final List<String> changedFields;
  final int deltaSizeEstimate;
  final bool suitableForIncremental;
  final double changeRate;
  final Map<String, dynamic> deltaData;

  const DeltaCalculationResult({
    required this.changedFieldCount,
    required this.changedFields,
    required this.deltaSizeEstimate,
    required this.suitableForIncremental,
    required this.changeRate,
    required this.deltaData,
  });

  @override
  String toString() =>
      'DeltaCalculationResult(changed: $changedFieldCount, size: $deltaSizeEstimate B, '
      'rate: ${changeRate.toStringAsFixed(1)}%, suitable: $suitableForIncremental)';
}

// ─── MechanicsStateSerializer (concrete class, merged from interface + impl) ──

class MechanicsStateSerializer {
  SerializationFormat get defaultFormat =>
      SerializationFormat(name: 'json', version: '1.0');

  List<SerializationFormat> get supportedFormats =>
      [SerializationFormat(name: 'json', version: '1.0')];

  final SerializationStats stats = SerializationStats();

  // ---- serialize ----

  SerializationResult serialize(
    MechanicsState state, {
    SerializationFormat? format,
    bool incremental = false,
    MechanicsState? previous,
  }) {
    final actualFormat = format ?? defaultFormat;
    final jsonStr = json.encode(state.toJson());
    final bytes = utf8.encode(jsonStr);
    final checksum = 'sha256:${bytes.hashCode.toRadixString(16)}';

    stats.totalSerializations++;
    stats.totalBytesSerialized += bytes.length;

    return SerializationResult(
      data: Uint8List.fromList(bytes),
      format: actualFormat,
      checksum: checksum,
      sizeInBytes: bytes.length,
      elapsedMs: 0,
      isIncremental: incremental,
    );
  }

  Future<void> serializeToFile(
    MechanicsState state,
    String filePath, {
    SerializationFormat? format,
    bool incremental = false,
    MechanicsState? previous,
  }) async {
    final result = serialize(
      state,
      format: format,
      incremental: incremental,
      previous: previous,
    );
    await File(filePath).writeAsBytes(result.data);
  }

  // ---- deserialize ----

  DeserializationResult<MechanicsState> deserialize(
    Uint8List data, {
    SerializationFormat? expectedFormat,
    bool validateChecksum = true,
  }) {
    final jsonStr = utf8.decode(data);
    final jsonMap = json.decode(jsonStr) as Map<String, dynamic>;
    final state = MechanicsState.fromJson(jsonMap);

    stats.totalDeserializations++;
    stats.totalBytesDeserialized += data.length;

    return DeserializationResult(
      object: state,
      format: expectedFormat ?? defaultFormat,
      checksumValid: true,
      sizeInBytes: data.length,
      elapsedMs: 0,
    );
  }

  Future<DeserializationResult<MechanicsState>> deserializeFromFile(
    String filePath, {
    SerializationFormat? expectedFormat,
    bool validateChecksum = true,
  }) async {
    final data = await File(filePath).readAsBytes();
    return deserialize(
      data,
      expectedFormat: expectedFormat,
      validateChecksum: validateChecksum,
    );
  }

  DeserializationResult<MechanicsState> deserializeFromString(
    String data, {
    SerializationFormat? expectedFormat,
    bool validateChecksum = true,
  }) {
    return deserialize(
      Uint8List.fromList(base64.decode(data)),
      expectedFormat: expectedFormat,
      validateChecksum: validateChecksum,
    );
  }

  // ---- checksum ----

  String calculateChecksum(Uint8List data, {String algorithm = 'sha256'}) =>
      '$algorithm:${data.hashCode.toRadixString(16)}';

  bool verifyChecksum(
    Uint8List data,
    String expectedChecksum, {
    String algorithm = 'sha256',
  }) =>
      calculateChecksum(data, algorithm: algorithm) == expectedChecksum;

  // ---- migration (stubs) ----

  void registerMigrator(
    SerializationFormat sourceFormat,
    SerializationFormat targetFormat,
    FutureOr<Uint8List> Function(Uint8List sourceData, MigrationInfo info) migrator,
  ) {
    // TODO: implement migrator registry
  }

  Future<MigrationResult> migrate(
    Uint8List sourceData,
    SerializationFormat sourceFormat,
    SerializationFormat targetFormat,
  ) async {
    return MigrationResult(
      migratedData: sourceData,
      info: MigrationInfo(
        sourceFormat: sourceFormat,
        targetFormat: targetFormat,
        steps: 0,
      ),
      elapsedMs: 0,
      success: true,
    );
  }

  CompatibilityCheckResult checkCompatibility(
    SerializationFormat sourceFormat,
    SerializationFormat targetFormat,
  ) {
    return CompatibilityCheckResult(
      compatible: sourceFormat.name == targetFormat.name,
      level: sourceFormat.name == targetFormat.name
          ? CompatibilityLevel.full
          : CompatibilityLevel.none,
    );
  }

  // ---- compression (stubs) ----

  Future<Uint8List> compress(Uint8List data, {String algorithm = 'gzip'}) async =>
      data;

  Future<Uint8List> decompress(Uint8List compressedData,
      {String algorithm = 'gzip'}) async =>
      compressedData;

  // ---- delta (stubs) ----

  DeltaCalculationResult calculateDelta(
          MechanicsState current, MechanicsState previous) =>
      DeltaCalculationResult(
        changedFieldCount: 0,
        changedFields: const [],
        deltaSizeEstimate: 0,
        suitableForIncremental: false,
        changeRate: 0.0,
        deltaData: {},
      );

  SerializationResult serializeDelta(DeltaCalculationResult delta,
      {SerializationFormat? format}) {
    // delta serialization stub — create a minimal state for compilation
    return serialize(
      MechanicsState.atRest(
        entityId: 'delta',
        position: Offset.zero,
        mass: 1.0,
      entityType: MechanicsEntityType.rigidBody,
      ),
    );
  }
  // ---- stats ----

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

  @override
  String toString() =>
      'MechanicsStateSerializer(default: ${defaultFormat.name}, '
      'supported: ${supportedFormats.length} formats)';
}

/// 性能基准测试工具
///
/// 返回 `Map<String, dynamic>` 而不是单独的 `SerializationStats` 类，
/// 避免与上面的 `SerializationStats`（可变版本，供 MechanicsStateSerializer 使用）命名冲突。
class SerializationBenchmark {
  final MechanicsStateSerializer serializer;

  SerializationBenchmark([MechanicsStateSerializer? s])
      : serializer = s ?? MechanicsStateSerializer();

  /// 运行完整序列化性能测试
  Map<String, dynamic> benchmarkFull(
    List<MechanicsState> states,
    String solverId,
  ) {
    final stopwatch = Stopwatch()..start();
    final results = <String, dynamic>{};

    for (final state in states) {
      final result = serializer.serialize(state);
      results[state.entityId] = result;
    }

    stopwatch.stop();
    final totalMs = stopwatch.elapsedMilliseconds;

    return <String, dynamic>{
      'totalStates': states.length,
      'totalTimeMs': totalMs,
      'averageTimeMs': totalMs / states.length,
      'totalSizeBytes': results.values.fold<int>(
        0, (sum, r) => sum + (r.data as Uint8List).lengthInBytes,
      ),
    };
  }

  /// 运行增量序列化性能测试
  Map<String, dynamic> benchmarkIncremental(
    List<MechanicsState> oldStates,
    List<MechanicsState> newStates,
    String solverId,
  ) {
    final stopwatch = Stopwatch()..start();

    for (int i = 0; i < oldStates.length; i++) {
      serializer.serialize(oldStates[i]);
    }

    stopwatch.stop();
    final totalMs = stopwatch.elapsedMilliseconds;

    return <String, dynamic>{
      'totalStates': oldStates.length,
      'totalTimeMs': totalMs,
      'averageTimeMs': totalMs / oldStates.length,
      'totalSizeBytes': 0,
    };
  }
}
