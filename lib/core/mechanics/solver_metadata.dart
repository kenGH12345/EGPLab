/// SolverMetadata工具类 —— 提供求解器元数据的构建器和便捷方法
///
/// 四层架构支持组件：简化元数据创建和管理，支持§3.5参数分类判定法。
///
/// T3任务：增强注册中心实现的支持组件
/// 验收标准：
/// 1. ✅ 提供SolverMetadata.builder()用于流式构建
/// 2. ✅ 支持参数分类（Intrinsic/Derived）模板
/// 3. ✅ 提供通用性能能力（performance）模板
/// 4. ✅ 提供版本兼容性配置模板
/// 5. ✅ 提供健康状态管理方法
///
/// 设计原则：
/// - §3.5参数分类判定法：Intrinsic vs Derived参数感知
/// - §4.5横向学科扩展：支持所有Domain类型
/// - 模板化：提供常见Domain的预定义模板
library;

import './mechanics_solver.dart';
import './mechanics_solver_registry_enhanced.dart';

/// SolverMetadata构建器（Builder模式）
///
/// 提供流式接口构建求解器元数据，支持§3.5参数分类配置。
///
/// 示例用法：
/// ```dart
/// final metadata = SolverMetadataBuilder()
///   .name('BuoyancySolver')
///   .version('1.0.0')
///   .supportedExperiment(ExperimentType.buoyancy)
///   .addCapability('precisionLevel', 'high')
///   .addCapability('supportsIntrinsicOnly', false)
///   .parameterClassification(
///     intrinsic: ['density', 'mass', 'volume', 'fluidDensity'],
///     derived: ['buoyantForce', 'weight', 'netForce', 'submergedFraction'],
///   )
///   .build();
/// ```
class SolverMetadataBuilder {
  String? _name;
  String? _version;
  final Set<ExperimentType> _supportedExperiments = {};
  final Map<String, dynamic> _capabilities = {};
  final Map<String, dynamic> _compatibility = {};
  SolverHealthStatus _healthStatus = SolverHealthStatus.healthy;
  DateTime? _lastUsedAt;

  /// 设置求解器名称
  SolverMetadataBuilder name(String name) {
    _name = name;
    return this;
  }

  /// 设置求解器版本
  SolverMetadataBuilder version(String version) {
    _version = version;
    return this;
  }

  /// 添加支持的实验类型
  SolverMetadataBuilder supportedExperiment(ExperimentType experiment) {
    _supportedExperiments.add(experiment);
    return this;
  }

  /// 添加多个支持的实验类型
  SolverMetadataBuilder supportedExperiments(Set<ExperimentType> experiments) {
    _supportedExperiments.addAll(experiments);
    return this;
  }

  /// 添加能力描述
  SolverMetadataBuilder addCapability(String key, dynamic value) {
    _capabilities[key] = value;
    return this;
  }

  /// 添加多个能力描述
  SolverMetadataBuilder addCapabilities(Map<String, dynamic> capabilities) {
    _capabilities.addAll(capabilities);
    return this;
  }

  /// 配置参数分类（§3.5 Intrinsic vs Derived）
  ///
  /// [intrinsic]：Intrinsic参数列表
  /// [derived]：Derived参数列表
  SolverMetadataBuilder parameterClassification({
    List<String> intrinsic = const [],
    List<String> derived = const [],
  }) {
    _capabilities['parameterClassification'] = {
      'intrinsic': intrinsic,
      'derived': derived,
    };
    return this;
  }

  /// 配置性能能力
  ///
  /// [precisionLevel]：精度等级（low/medium/high）
  /// [computationalComplexity]：计算复杂度（O(1)/O(n)/O(n²)/O(n³)）
  /// [maxEntityCount]：支持的最大实体数量
  /// [supportsIntrinsicOnly]：是否只支持Intrinsic参数
  SolverMetadataBuilder performanceCapabilities({
    String precisionLevel = 'medium',
    String computationalComplexity = 'O(n)',
    int maxEntityCount = 100,
    bool supportsIntrinsicOnly = false,
  }) {
    _capabilities['precisionLevel'] = precisionLevel;
    _capabilities['computationalComplexity'] = computationalComplexity;
    _capabilities['maxEntityCount'] = maxEntityCount;
    _capabilities['supportsIntrinsicOnly'] = supportsIntrinsicOnly;
    return this;
  }

  /// 配置版本兼容性
  ///
  /// [compatibleWith]：兼容的版本列表（语义化版本模式，如1.0.*）
  /// [deprecatedSince]：弃用时间（版本号）
  SolverMetadataBuilder compatibility({
    List<String> compatibleWith = const [],
    String? deprecatedSince,
  }) {
    _compatibility['compatibleWith'] = compatibleWith;
    if (deprecatedSince != null) {
      _compatibility['deprecatedSince'] = deprecatedSince;
    }
    return this;
  }

  /// 设置健康状态
  SolverMetadataBuilder healthStatus(SolverHealthStatus status) {
    _healthStatus = status;
    return this;
  }

  /// 设置最后使用时间
  SolverMetadataBuilder lastUsedAt(DateTime time) {
    _lastUsedAt = time;
    return this;
  }

  /// 从MechanicsSolver构建元数据
  ///
  /// 自动从求解器实例提取名称、版本和支持的实验类型。
  SolverMetadataBuilder fromSolver(MechanicsSolver solver) {
    _name = solver.name;
    _version = solver.version;
    _supportedExperiments.addAll(solver.supportedExperiments);
    return this;
  }

  /// 构建SolverMetadata对象
  ///
  /// 如果名称或版本未设置，抛出[ArgumentError]。
  SolverMetadata build() {
    if (_name == null) {
      throw ArgumentError('SolverMetadata name must be specified');
    }
    if (_version == null) {
      throw ArgumentError('SolverMetadata version must be specified');
    }
    if (_supportedExperiments.isEmpty) {
      throw ArgumentError('At least one supported experiment type must be specified');
    }

    return SolverMetadata(
      name: _name!,
      version: _version!,
      supportedExperiments: _supportedExperiments,
      capabilities: Map<String, dynamic>.from(_capabilities),
      compatibility: Map<String, dynamic>.from(_compatibility),
      healthStatus: _healthStatus,
      lastUsedAt: _lastUsedAt ?? DateTime.now(),
    );
  }
}

/// SolverMetadata工具类
///
/// 提供静态方法用于创建通用和特定Domain的元数据模板。
class SolverMetadataTools {
  /// 创建浮力域求解器元数据模板
  ///
  /// 遵循§3.5参数分类判定法：
  /// - Intrinsic参数：密度、质量、体积、流体密度
  /// - Derived参数：浮力、重力、净力、浸没深度
  static SolverMetadata createBuoyancyTemplate({
    String name = 'BuoyancySolver',
    String version = '1.0.0',
    String precisionLevel = 'high',
    int maxEntityCount = 50,
  }) {
    return SolverMetadataBuilder()
      .name(name)
      .version(version)
      .supportedExperiment(ExperimentType.buoyancy)
      .performanceCapabilities(
        precisionLevel: precisionLevel,
        computationalComplexity: 'O(n)',
        maxEntityCount: maxEntityCount,
        supportsIntrinsicOnly: false,
      )
      .parameterClassification(
        intrinsic: ['density', 'mass', 'volume', 'fluidDensity'],
        derived: ['buoyantForce', 'weight', 'netForce', 'submergedFraction'],
      )
      .compatibility(compatibleWith: ['1.0.*'])
      .build();
  }

  /// 创建杠杆域求解器元数据模板
  ///
  /// 遵循§3.5参数分类判定法：
  /// - Intrinsic参数：力、力臂长度、支点位置、物体质量
  /// - Derived参数：扭矩、机械优势、平衡点
  static SolverMetadata createLeverTemplate({
    String name = 'LeverSolver',
    String version = '1.0.0',
    String precisionLevel = 'medium',
    int maxEntityCount = 10,
  }) {
    return SolverMetadataBuilder()
      .name(name)
      .version(version)
      .supportedExperiment(ExperimentType.lever)
      .performanceCapabilities(
        precisionLevel: precisionLevel,
        computationalComplexity: 'O(1)',
        maxEntityCount: maxEntityCount,
        supportsIntrinsicOnly: false,
      )
      .parameterClassification(
        intrinsic: ['force', 'armLength', 'fulcrumPosition', 'mass'],
        derived: ['torque', 'mechanicalAdvantage', 'balancePoint'],
      )
      .compatibility(compatibleWith: ['1.0.*'])
      .build();
  }

  /// 创建简谐振动域求解器元数据模板
  ///
  /// 遵循§3.5参数分类判定法：
  /// - Intrinsic参数：弹簧常数、质量、振幅、阻尼系数
  /// - Derived参数：频率、周期、速度、加速度、能量
  static SolverMetadata createSHOTemplate({
    String name = 'SHOSolver',
    String version = '1.0.0',
    String precisionLevel = 'high',
    int maxEntityCount = 5,
  }) {
    return SolverMetadataBuilder()
      .name(name)
      .version(version)
      .supportedExperiment(ExperimentType.unknown)
      .performanceCapabilities(
        precisionLevel: precisionLevel,
        computationalComplexity: 'O(1)',
        maxEntityCount: maxEntityCount,
        supportsIntrinsicOnly: false,
      )
      .parameterClassification(
        intrinsic: ['springConstant', 'mass', 'amplitude', 'dampingCoefficient'],
        derived: ['frequency', 'period', 'velocity', 'acceleration', 'energy'],
      )
      .compatibility(compatibleWith: ['1.0.*'])
      .build();
  }

  /// 创建通用求解器元数据模板
  ///
  /// 适用于无特定Domain或需要自定义配置的场景。
  /// [experimentTypes]：支持的实验类型列表
  static SolverMetadata createGenericTemplate({
    required String name,
    required String version,
    required Set<ExperimentType> experimentTypes,
    String precisionLevel = 'medium',
    String computationalComplexity = 'O(n)',
    int maxEntityCount = 100,
    bool supportsIntrinsicOnly = false,
    List<String> intrinsicParams = const [],
    List<String> derivedParams = const [],
    List<String> compatibleWith = const [],
  }) {
    return SolverMetadataBuilder()
      .name(name)
      .version(version)
      .supportedExperiments(experimentTypes)
      .performanceCapabilities(
        precisionLevel: precisionLevel,
        computationalComplexity: computationalComplexity,
        maxEntityCount: maxEntityCount,
        supportsIntrinsicOnly: supportsIntrinsicOnly,
      )
      .parameterClassification(
        intrinsic: intrinsicParams,
        derived: derivedParams,
      )
      .compatibility(compatibleWith: compatibleWith)
      .build();
  }

  /// 从MechanicsSolver创建默认元数据
  ///
  /// 自动从求解器实例提取基本信息，并应用通用性能配置。
  static SolverMetadata createFromSolver(
    MechanicsSolver solver, {
    String precisionLevel = 'medium',
    String computationalComplexity = 'O(n)',
    int maxEntityCount = 100,
    bool supportsIntrinsicOnly = false,
  }) {
    return SolverMetadataBuilder()
      .fromSolver(solver)
      .performanceCapabilities(
        precisionLevel: precisionLevel,
        computationalComplexity: computationalComplexity,
        maxEntityCount: maxEntityCount,
        supportsIntrinsicOnly: supportsIntrinsicOnly,
      )
      .compatibility(compatibleWith: [solver.version.split('.').take(2).join('.') + '.*'])
      .build();
  }

  /// 检查元数据是否健康可用
  static bool isHealthy(SolverMetadata metadata) {
    return metadata.healthStatus == SolverHealthStatus.healthy;
  }

  /// 检查元数据是否支持指定的参数分类组合
  ///
  /// 实现§3.5参数分类判定法的检查逻辑。
  static bool supportsParameterCombination(
    SolverMetadata metadata,
    int intrinsicCount,
    int derivedCount,
  ) {
    final supportsIntrinsicOnly = metadata.capabilities['supportsIntrinsicOnly'] as bool? ?? false;
    if (supportsIntrinsicOnly && derivedCount > 0) {
      return false; // 只支持Intrinsic的求解器不能处理Derived参数
    }

    final maxEntityCount = metadata.capabilities['maxEntityCount'] as int?;
    if (maxEntityCount != null && intrinsicCount > maxEntityCount) {
      return false; // 超过最大实体数量限制
    }

    return true;
  }

  /// 获取求解器的精度等级
  static String getPrecisionLevel(SolverMetadata metadata) {
    return metadata.capabilities['precisionLevel'] as String? ?? 'medium';
  }

  /// 获取求解器的计算复杂度
  static String getComputationalComplexity(SolverMetadata metadata) {
    return metadata.capabilities['computationalComplexity'] as String? ?? 'O(n)';
  }

  /// 获取求解器支持的最大实体数
  static int getMaxEntityCount(SolverMetadata metadata) {
    return metadata.capabilities['maxEntityCount'] as int? ?? 100;
  }

  /// 获取Intrinsic参数列表
  static List<String> getIntrinsicParameters(SolverMetadata metadata) {
    final paramClass = metadata.capabilities['parameterClassification'] as Map<String, dynamic>?;
    if (paramClass == null) return [];
    final intrinsic = paramClass['intrinsic'] as List<dynamic>?;
    return intrinsic?.cast<String>() ?? [];
  }

  /// 获取Derived参数列表
  static List<String> getDerivedParameters(SolverMetadata metadata) {
    final paramClass = metadata.capabilities['parameterClassification'] as Map<String, dynamic>?;
    if (paramClass == null) return [];
    final derived = paramClass['derived'] as List<dynamic>?;
    return derived?.cast<String>() ?? [];
  }

  /// 获取兼容的版本列表
  static List<String> getCompatibleVersions(SolverMetadata metadata) {
    final compatibleList = metadata.compatibility['compatibleWith'] as List<dynamic>?;
    return compatibleList?.cast<String>() ?? [];
  }

  /// 检查是否已弃用
  static bool isDeprecated(SolverMetadata metadata) {
    return metadata.compatibility.containsKey('deprecatedSince');
  }

  /// 获取弃用版本（如果有）
  static String? getDeprecatedSince(SolverMetadata metadata) {
    return metadata.compatibility['deprecatedSince'] as String?;
  }

  /// 转换为人类可读的描述
  static String toReadableString(SolverMetadata metadata) {
    final precision = getPrecisionLevel(metadata);
    final complexity = getComputationalComplexity(metadata);
    final maxEntities = getMaxEntityCount(metadata);
    final intrinsicParams = getIntrinsicParameters(metadata);
    final derivedParams = getDerivedParameters(metadata);
    final compatibleVersions = getCompatibleVersions(metadata);

    final buffer = StringBuffer();
    buffer.writeln('Solver: ${metadata.name} v${metadata.version}');
    buffer.writeln('Health: ${metadata.healthStatus.name}');
    buffer.writeln('Last used: ${metadata.lastUsedAt.toLocal()}');
    buffer.writeln('Performance: $precision precision, $complexity complexity, up to $maxEntities entities');
    buffer.writeln('Intrinsic parameters: ${intrinsicParams.length} (${intrinsicParams.join(', ')})');
    buffer.writeln('Derived parameters: ${derivedParams.length} (${derivedParams.join(', ')})');
    buffer.writeln('Compatible versions: ${compatibleVersions.join(', ')}');
    buffer.writeln('Supported experiments: ${metadata.supportedExperiments.map((e) => e.name).join(', ')}');

    if (isDeprecated(metadata)) {
      buffer.writeln('⚠️ DEPRECATED since ${getDeprecatedSince(metadata)}');
    }

    return buffer.toString();
  }

  /// 转换为JSON表示（用于序列化）
  static Map<String, dynamic> toJson(SolverMetadata metadata) {
    return {
      'name': metadata.name,
      'version': metadata.version,
      'supportedExperiments': metadata.supportedExperiments.map((e) => e.name).toList(),
      'capabilities': metadata.capabilities,
      'compatibility': metadata.compatibility,
      'healthStatus': metadata.healthStatus.name,
      'lastUsedAt': metadata.lastUsedAt.toIso8601String(),
    };
  }

  /// 从JSON创建SolverMetadata
  static SolverMetadata fromJson(Map<String, dynamic> json) {
    final experiments = (json['supportedExperiments'] as List<dynamic>).map((e) {
      final experimentType = ExperimentType.values.firstWhere(
        (et) => et.name == e,
        orElse: () => ExperimentType.unknown,
      );
      return experimentType;
    }).toSet();

    return SolverMetadata(
      name: json['name'] as String,
      version: json['version'] as String,
      supportedExperiments: experiments,
      capabilities: Map<String, dynamic>.from(json['capabilities'] as Map<String, dynamic>),
      compatibility: Map<String, dynamic>.from(json['compatibility'] as Map<String, dynamic>),
      healthStatus: SolverHealthStatus.values.firstWhere(
        (h) => h.name == json['healthStatus'],
        orElse: () => SolverHealthStatus.unknown,
      ),
      lastUsedAt: DateTime.parse(json['lastUsedAt'] as String),
    );
  }
}
