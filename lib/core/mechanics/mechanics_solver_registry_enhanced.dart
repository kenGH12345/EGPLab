/// EnhancedMechanicsSolverRegistry —— 增强的求解器注册中心接口
///
/// 四层架构的第一层：注册发现层（Registration & Discovery Layer）
/// 设计目标：支持§4.5横向学科扩展，实现§3.5参数分类感知的求解器智能匹配。
///
/// 主要功能增强：
/// 1. 版本管理与兼容性检查：求解器元数据（version, capabilities, compatibility）
/// 2. 智能匹配：根据参数分类（Intrinsic/Derived）和实验类型自动推荐最优求解器
/// 3. 健康检查：求解器实例健康状态监控和故障自动切换
/// 4. 分布式扩展支持：支持求解器池化和负载均衡（未来）
///
/// 设计参考：
/// - 现有MechanicsSolverRegistry接口（向后兼容）
/// - §3.5参数分类判定法：Intrinsic vs Derived参数感知
/// - §4.5.5 EGPSpace模式：解耦计算与渲染
/// - §4.6实验知识检索：Q1-Q10答案集成
library;

import 'dart:developer' show log;
import 'mechanics_solver.dart';
import '../contracts/domain.dart';
import '../contracts/assembly.dart';

/// 求解器元数据 —— 增强的求解器描述信息
///
/// 包含版本、能力、配置、健康状态等元信息，
/// 支持§3.5参数分类感知的智能匹配。
class SolverMetadata {
  /// 求解器名称（唯一标识）
  final String name;
  
  /// 求解器版本（语义化版本 x.y.z）
  final String version;
  
  /// 支持的实验类型
  final Set<ExperimentType> supportedExperiments;
  
  /// 求解器能力描述（key-value对）
  ///
  /// 常用键：
  /// - "supportsIntrinsicOnly": 是否只支持Intrinsic参数（true/false）
  /// - "maxEntityCount": 支持的最大实体数量
  /// - "precisionLevel": 精度等级（low/medium/high）
  /// - "computationalComplexity": 计算复杂度（O(1)/O(n)/O(n²)）
  final Map<String, dynamic> capabilities;
  
  /// 兼容性信息（向前/向后兼容）
  ///
  /// 常用键：
  /// - "compatibleWith": 兼容的版本列表 ["1.0.x", "1.1.x"]
  /// - "deprecatedSince": 弃用时间（版本号）
  final Map<String, dynamic> compatibility;
  
  /// 健康状态（用于故障切换）
  final SolverHealthStatus healthStatus;
  
  /// 最后使用时间（用于LRU淘汰）
  final DateTime lastUsedAt;
  
  const SolverMetadata({
    required this.name,
    required this.version,
    required this.supportedExperiments,
    this.capabilities = const {},
    this.compatibility = const {},
    this.healthStatus = SolverHealthStatus.healthy,
    required this.lastUsedAt,
  });
  
  /// 检查是否兼容指定版本
  bool isCompatibleWith(String targetVersion) {
    if (compatibility.containsKey('compatibleWith')) {
      final compatibleList = compatibility['compatibleWith'] as List<String>?;
      if (compatibleList != null) {
        for (final pattern in compatibleList) {
          if (_versionMatchesPattern(version, pattern)) {
            return true;
          }
        }
      }
    }
    return false;
  }
  
  /// 检查是否支持指定实验类型
  bool supports(ExperimentType type) => supportedExperiments.contains(type);
  
  /// 检查是否支持参数分类（§3.5）
  ///
  /// [intrinsicCount]：Intrinsic参数数量
  /// [derivedCount]：Derived参数数量
  /// 返回：true表示该求解器可以处理此参数组合
  bool supportsParameterClassification(int intrinsicCount, int derivedCount) {
    final supportsIntrinsicOnly = capabilities['supportsIntrinsicOnly'] as bool? ?? false;
    if (supportsIntrinsicOnly && derivedCount > 0) {
      return false; // 只支持Intrinsic的求解器不能处理Derived参数
    }
    
    final maxEntityCount = capabilities['maxEntityCount'] as int?;
    if (maxEntityCount != null && intrinsicCount > maxEntityCount) {
      return false; // 超过最大实体数量限制
    }
    
    return true;
  }
  
  /// 简单版本模式匹配（语义化版本通配符）
  bool _versionMatchesPattern(String version, String pattern) {
    if (pattern.endsWith('.*') || pattern.endsWith('.x')) {
      // 主版本或次版本匹配：1.0.* 匹配 1.0.0, 1.0.1, 1.0.2等
      final basePattern = pattern.substring(0, pattern.length - 2);
      return version.startsWith(basePattern);
    } else if (pattern.contains('-')) {
      // 范围匹配：1.0.0-1.2.0
      final parts = pattern.split('-');
      if (parts.length == 2) {
        return _versionCompare(version, parts[0]) >= 0 && 
               _versionCompare(version, parts[1]) <= 0;
      }
    }
    return version == pattern; // 精确匹配
  }
  
  /// 版本比较（语义化版本）
  int _versionCompare(String a, String b) {
    final ap = a.split('.').map(int.parse).toList();
    final bp = b.split('.').map(int.parse).toList();
    for (var i = 0; i < ap.length && i < bp.length; i++) {
      if (ap[i] != bp[i]) return ap[i] - bp[i];
    }
    return ap.length - bp.length;
  }
  
  @override
  String toString() {
    return 'SolverMetadata($name v$version, health: $healthStatus, used: $lastUsedAt)';
  }
}

/// 求解器健康状态枚举
///
/// 用于健康检查和故障切换。
enum SolverHealthStatus {
  /// 健康，可正常使用
  healthy,
  
  /// 降级，部分功能不可用
  degraded,
  
  /// 故障，需要排除故障
  faulty,
  
  /// 未知状态
  unknown,
}

/// 求解器匹配结果
///
/// 包含匹配的求解器实例和匹配度评分。
class SolverMatch {
  /// 匹配的求解器实例
  final MechanicsSolver solver;
  
  /// 求解器元数据
  final SolverMetadata metadata;
  
  /// 匹配度评分（0-100，越高越匹配）
  final int matchScore;
  
  /// 匹配理由（用于调试和日志）
  final String reason;
  
  const SolverMatch({
    required this.solver,
    required this.metadata,
    required this.matchScore,
    required this.reason,
  });
  
  @override
  String toString() {
    return 'SolverMatch(${solver.name} score=$matchScore, reason="$reason")';
  }
}

/// 增强的MechanicsSolverRegistry —— 具体实现类
///
/// 四层架构的第一层：注册发现层（Registration & Discovery Layer）
/// 设计目标：支持§4.5横向学科扩展，实现§3.5参数分类感知的求解器智能匹配。
///
/// 主要功能增强：
/// 1. 版本管理与兼容性检查：求解器元数据（version, capabilities, compatibility）
/// 2. 智能匹配：根据参数分类（Intrinsic/Derived）和实验类型自动推荐最优求解器
/// 3. 健康检查：求解器实例健康状态监控和故障自动切换
/// 4. 分布式扩展支持：支持求解器池化和负载均衡（未来）
///
/// 设计参考：
/// - 现有MechanicsSolverRegistry接口（向后兼容）
/// - §3.5参数分类判定法：Intrinsic vs Derived参数感知
/// - §4.5.5 EGPSpace模式：解耦计算与渲染
/// - §4.6实验知识检索：Q1-Q10答案集成
///
/// T3.2 合并说明：
/// 原 `EnhancedMechanicsSolverRegistry` 接口已合并为单一具体类。
/// Phase 3 合并后，各域通过 `extends EnhancedMechanicsSolverRegistry` 复用通用逻辑，
/// 只覆写域特有的 `getSolverForSpec()` 等方法。
/// 遵循 §3.4 YAGNI 兜底（Rule of Three）：只有 ≥3 个实现才值得接口抽象。
/// 当前只有1个实现，接口层是纯开销。
// ignore: prefer_interfaces_over_abstracts
class EnhancedMechanicsSolverRegistry {
  /// 求解器实例存储（名称 -> 求解器）
  final Map<String, MechanicsSolver> _solvers = {};

  /// 求解器元数据存储（名称 -> 元数据）
  final Map<String, SolverMetadata> _metadata = {};

  /// 健康状态存储（名称 -> 状态）
  final Map<String, SolverHealthStatus> _healthStatus = {};

  /// 使用计数（用于LRU淘汰和负载均衡）
  final Map<String, int> _usageCounter = {};

  /// 最后使用时间戳（用于热求解器检测）
  final Map<String, DateTime> _lastUsedAt = {};

  /// 读写锁（保护并发访问）
  final _lock = <dynamic>[]; // 简化的锁实现，实际应使用dart:async的Lock

  /// 初始化增强注册中心
  EnhancedMechanicsSolverRegistry();

  /// 注册求解器（增强版本，带元数据）
  ///
  /// [solver] 求解器实例
  /// [metadata] 求解器元数据（可选，可自动生成）
  void registerEnhanced(MechanicsSolver solver, {SolverMetadata? metadata}) {
    final solverName = solver.name;

    // 写入锁
    _lock.add(null);
    try {
      // 存储求解器实例
      _solvers[solverName] = solver;

      // 存储元数据（如果提供）
      if (metadata != null) {
        _metadata[solverName] = metadata;
      } else {
        // 自动生成通用元数据
        final defaultMetadata = SolverMetadata(
          name: solverName,
          version: solver.version,
          supportedExperiments: solver.supportedExperiments,
          lastUsedAt: DateTime.now(),
        );
        _metadata[solverName] = defaultMetadata;
      }

      // 初始化健康状态和计数器
      _healthStatus[solverName] = SolverHealthStatus.healthy;
      _usageCounter[solverName] = 0;
      _lastUsedAt[solverName] = DateTime.now();
    } finally {
      _lock.removeLast();
    }
  }

  /// 注册求解器（兼容现有接口）
  ///
  /// 提供向后兼容，调用此方法会生成默认元数据。
  void register(ExperimentType type, MechanicsSolver solver) {
    final metadata = SolverMetadata(
      name: solver.name,
      version: solver.version,
      supportedExperiments: solver.supportedExperiments,
      lastUsedAt: DateTime.now(),
    );
    registerEnhanced(solver, metadata: metadata);
  }

  /// 智能匹配求解器（根据参数分类和实验需求）
  ///
  /// [experimentType] 实验类型
  /// [parameterRequirements] 参数要求（Intrinsic/Derived分类和数量）
  /// 返回匹配的求解器列表，按匹配度排序
  List<SolverMatch> findMatchingSolvers(
    ExperimentType experimentType,
    Map<String, dynamic> parameterRequirements,
  ) {
    final matches = <SolverMatch>[];

    // 读取锁
    _lock.add(null);
    try {
      for (final metadata in _metadata.values) {
        // 1. 健康状态检查（跳过不健康的求解器）
        final health = _healthStatus[metadata.name];
        if (health == null || health != SolverHealthStatus.healthy) {
          continue;
        }

        // 2. 实验类型支持检查
        if (!metadata.supports(experimentType)) {
          continue;
        }

        // 3. 参数分类支持检查（§3.5）
        if (!_checkParameterClassification(
            metadata, parameterRequirements)) {
          continue;
        }

        // 4. 性能能力匹配检查
        if (!_checkPerformanceCapabilities(metadata, parameterRequirements)) {
          continue;
        }

        // 5. 获取求解器实例
        final solver = _solvers[metadata.name];
        if (solver == null) {
          continue;
        }

        // 6. 计算多维度匹配度分数
        final matchScore = _calculateMultiDimensionMatchScore(
          metadata,
          experimentType,
          parameterRequirements,
        );

        matches.add(SolverMatch(
          solver: solver,
          metadata: metadata,
          matchScore: matchScore,
          reason: _buildMatchReason(
            metadata,
            experimentType,
            parameterRequirements,
            matchScore,
          ),
        ));

        // 7. 更新使用计数器（用于负载均衡）
        _usageCounter[metadata.name] = (_usageCounter[metadata.name] ?? 0) + 1;
        _lastUsedAt[metadata.name] = DateTime.now();
      }
    } finally {
      _lock.removeLast();
    }

    // 8. 按匹配度降序排序
    matches.sort((a, b) => b.matchScore.compareTo(a.matchScore));

    return matches;
  }

  /// 获取最佳求解器（自动选择）
  ///
  /// 根据参数分类（§3.5）和实验需求自动选择最优求解器。
  /// 如果无匹配求解器，返回null。
  MechanicsSolver? getBestSolver(
    ExperimentType experimentType,
    Map<String, dynamic> parameterRequirements,
  ) {
    final matches = findMatchingSolvers(experimentType, parameterRequirements);
    if (matches.isEmpty) return null;
    return matches.first.solver; // 最高分
  }

  /// 检查参数分类支持（§3.5）
  bool _checkParameterClassification(
    SolverMetadata metadata,
    Map<String, dynamic> requirements,
  ) {
    final intrinsicCount = (requirements['intrinsicCount'] as int?) ?? 0;
    final derivedCount = (requirements['derivedCount'] as int?) ?? 0;
    return metadata.supportsParameterClassification(intrinsicCount, derivedCount);
  }

  /// 检查性能能力匹配
  bool _checkPerformanceCapabilities(
    SolverMetadata metadata,
    Map<String, dynamic> requirements,
  ) {
    final capabilities = metadata.capabilities;

    // 1. 精度要求匹配
    final requiredPrecision = requirements['precisionLevel'] as String?;
    if (requiredPrecision != null) {
      final solverPrecision = capabilities['precisionLevel'] as String?;
      if (solverPrecision != null && requiredPrecision != solverPrecision) {
        return false;
      }
    }

    // 2. 复杂度要求匹配
    final requiredComplexity = requirements['computationalComplexity'] as String?;
    if (requiredComplexity != null) {
      final solverComplexity = capabilities['computationalComplexity'] as String?;
      if (solverComplexity != null) {
        final complexityOrder = ['O(1)', 'O(n)', 'O(n²)'];
        final requiredIndex = complexityOrder.indexOf(requiredComplexity);
        final solverIndex = complexityOrder.indexOf(solverComplexity);
        if (requiredIndex >= 0 && solverIndex >= 0 && requiredIndex < solverIndex) {
          return true; // 需求更简单，但求解器更复杂——允许
        } else if (requiredIndex > solverIndex) {
          return false; // 需求更复杂，但求解器更简单——不允许
        }
      }
    }

    // 3. 最大实体数检查
    final requiredEntityCount = (requirements['maxEntityCount'] as int?) ?? 0;
    final solverMaxEntity = capabilities['maxEntityCount'] as int?;
    if (solverMaxEntity != null && requiredEntityCount > solverMaxEntity) {
      return false;
    }

    return true;
  }

  /// 计算多维度匹配度分数（0-100）
  int _calculateMultiDimensionMatchScore(
    SolverMetadata metadata,
    ExperimentType experimentType,
    Map<String, dynamic> requirements,
  ) {
    var totalScore = 0;

    // 1. 实验类型匹配度（30%）
    totalScore += metadata.supports(experimentType) ? 30 : 0;

    // 2. 参数分类匹配度（25%）
    if (_checkParameterClassification(metadata, requirements)) {
      totalScore += 25;
    }

    // 3. 性能能力匹配度（20%）
    if (_checkPerformanceCapabilities(metadata, requirements)) {
      totalScore += 20;
    } else {
      totalScore += 5; // 性能不匹配，降级但允许使用
    }

    // 4. 健康状态和负载均衡（15%）
    final health = _healthStatus[metadata.name];
    if (health == SolverHealthStatus.healthy) {
      totalScore += 15;
    } else if (health == SolverHealthStatus.degraded) {
      totalScore += 5;
    }

    // 5. 使用频率和热度（10%）
    final lastUsed = _lastUsedAt[metadata.name];
    if (lastUsed != null) {
      final hoursSinceLastUsed = DateTime.now().difference(lastUsed).inHours;
      if (hoursSinceLastUsed < 1) {
        totalScore += 5; // 1小时内使用过，非常热
      } else if (hoursSinceLastUsed < 24) {
        totalScore += 3; // 1天内使用过，热
      }
    }
    final usage = _usageCounter[metadata.name] ?? 0;
    if (usage < 10) {
      totalScore += 5; // 低使用率，优先使用（负载均衡）
    }

    return totalScore.clamp(0, 100);
  }

  /// 构建匹配理由
  String _buildMatchReason(
    SolverMetadata metadata,
    ExperimentType experimentType,
    Map<String, dynamic> requirements,
    int matchScore,
  ) {
    final reasons = <String>[];

    reasons.add('${experimentType.name} support');

    final intrinsicCount = (requirements['intrinsicCount'] as int?) ?? 0;
    final derivedCount = (requirements['derivedCount'] as int?) ?? 0;
    if (intrinsicCount > 0 || derivedCount > 0) {
      reasons.add('$intrinsicCount Intrinsic, $derivedCount Derived parameters');
    }

    final capabilities = metadata.capabilities;
    final precision = capabilities['precisionLevel'] as String?;
    final complexity = capabilities['computationalComplexity'] as String?;
    if (precision != null) reasons.add('precision: $precision');
    if (complexity != null) reasons.add('complexity: $complexity');

    final health = _healthStatus[metadata.name];
    if (health != null) reasons.add('health: ${health.name}');

    reasons.add('score: $matchScore/100');

    return reasons.join('; ');
  }

  /// 获取求解器元数据（按名称）
  SolverMetadata? getSolverMetadata(String solverName) {
    _lock.add(null);
    try {
      return _metadata[solverName];
    } finally {
      _lock.removeLast();
    }
  }

  /// 根据实验规格和领域获取求解器（增强版本）
  SolverMatch? getSolverForSpec(AssemblySpec spec, IDomain domain) {
    // 将 domain 字符串映射为 ExperimentType
    final experimentType = domainToExperimentType(spec.domain);

    // 使用 findMatchingSolvers 进行智能匹配
    final matches = findMatchingSolvers(experimentType, {
      'domain': spec.domain,
      'componentCount': spec.components.length,
      'hasMetadata': spec.metadata != null,
    });

    if (matches.isEmpty) {
      log('No solver found for domain: ${spec.domain}', level: 900); // WARNING level
      return null;
    }

    return matches.first;
  }

  /// 将 domain 字符串映射为 ExperimentType 枚举
  /// 子类可复用此方法完成 domain → ExperimentType 映射。
  static ExperimentType domainToExperimentType(String domain) {
    switch (domain.toLowerCase()) {
      case 'buoyancy':
        return ExperimentType.buoyancy;
      case 'lever':
        return ExperimentType.lever;
      case 'pulley':
        return ExperimentType.pulley;
      case 'circuit':
        return ExperimentType.circuit;
      case 'physics':
      case 'mechanics':
      case 'rigid_body':
        return ExperimentType.mechanics;
      default:
        return ExperimentType.unknown;
    }
  }

  /// 获取所有求解器元数据
  List<SolverMetadata> getAllMetadata() {
    _lock.add(null);
    try {
      return _metadata.values.toList();
    } finally {
      _lock.removeLast();
    }
  }

  /// 健康检查（返回不健康的求解器列表）
  List<String> healthCheck() {
    final unhealthy = <String>[];

    _lock.add(null);
    try {
      for (final entry in _healthStatus.entries) {
        if (entry.value != SolverHealthStatus.healthy) {
          unhealthy.add(entry.key);
        }
      }
    } finally {
      _lock.removeLast();
    }

    return unhealthy;
  }

  /// 标记求解器健康状态
  void markSolverHealth(String solverName, SolverHealthStatus status) {
    _lock.add(null);
    try {
      _healthStatus[solverName] = status;

      final metadata = _metadata[solverName];
      if (metadata != null) {
        final updatedMetadata = SolverMetadata(
          name: metadata.name,
          version: metadata.version,
          supportedExperiments: metadata.supportedExperiments,
          capabilities: metadata.capabilities,
          compatibility: metadata.compatibility,
          healthStatus: status,
          lastUsedAt: metadata.lastUsedAt,
        );
        _metadata[solverName] = updatedMetadata;
      }


    } finally {
      _lock.removeLast();
    }
  }

  /// 兼容性检查
  bool checkCompatibility(String solverName, ExperimentType experimentType) {
    _lock.add(null);
    try {
      final metadata = _metadata[solverName];
      if (metadata == null) return false;

      if (!metadata.supports(experimentType)) return false;

      final health = _healthStatus[solverName];
      if (health != null && health != SolverHealthStatus.healthy) {
        return false;
      }

      if (metadata.compatibility.containsKey('compatibleWith')) {
        final compatibleList = metadata.compatibility['compatibleWith'] as List<String>?;
        if (compatibleList != null && compatibleList.isEmpty) {
          return false;
        }
      }

      return true;
    } finally {
      _lock.removeLast();
    }
  }

  /// 获取注册表快照（增强版本，包含元数据）
  Map<String, dynamic> getEnhancedSnapshot() {
    final snapshot = <String, dynamic>{};

    _lock.add(null);
    try {
      for (final metadata in _metadata.values) {
        final solverName = metadata.name;
        final solverInfo = <String, dynamic>{
          'name': solverName,
          'version': metadata.version,
          'health': _healthStatus[solverName]?.name ?? 'unknown',
          'usedCount': _usageCounter[solverName] ?? 0,
          'lastUsed': _lastUsedAt[solverName]?.toIso8601String() ?? 'never',
          'experiments': metadata.supportedExperiments.map((e) => e.name).toList(),
          'capabilities': metadata.capabilities,
          'compatibility': metadata.compatibility,
        };
        snapshot[solverName] = solverInfo;
      }

      final totalSolvers = _metadata.length;
      final healthySolvers = _healthStatus.values
          .where((h) => h == SolverHealthStatus.healthy).length;
      final totalUsage = _usageCounter.values.fold(0, (sum, count) => sum + count);

      snapshot['stats'] = {
        'totalSolvers': totalSolvers,
        'healthySolvers': healthySolvers,
        'totalUsage': totalUsage,
        'healthRatio': totalSolvers > 0 ? healthySolvers / totalSolvers : 0.0,
        'avgUsagePerSolver': totalSolvers > 0 ? totalUsage / totalSolvers : 0.0,
      };
    } finally {
      _lock.removeLast();
    }

    return snapshot;
  }

  /// 获取注册表快照（兼容现有接口）
  Map<String, List<String>> get snapshot {
    final enhanced = getEnhancedSnapshot();
    final result = <String, List<String>>{};

    for (final entry in enhanced.entries) {
      if (entry.value is List) {
        result[entry.key] = (entry.value as List).cast<String>();
      }
    }

    return result;
  }

  /// 检查是否有指定实验类型的求解器
  bool hasSolverFor(ExperimentType type) {
    final matches = findMatchingSolvers(type, {});
    return matches.isNotEmpty;
  }

  /// 卸载求解器（按名称）
  void unregister(String solverName) {
    _lock.add(null);
    try {
      _solvers.remove(solverName);
      _metadata.remove(solverName);
      _healthStatus.remove(solverName);
      _usageCounter.remove(solverName);
      _lastUsedAt.remove(solverName);


    } finally {
      _lock.removeLast();
    }
  }

  /// 清空注册表
  void clear() {
    _lock.add(null);
    try {
      _solvers.clear();
      _metadata.clear();
      _healthStatus.clear();
      _usageCounter.clear();
      _lastUsedAt.clear();


    } finally {
      _lock.removeLast();
    }
  }

  /// 获取指定实验类型的所有求解器
  List<MechanicsSolver> getSolversForType(ExperimentType type) {
    final allMetadata = getAllMetadata();
    final result = <MechanicsSolver>[];

    for (final metadata in allMetadata) {
      if (metadata.supports(type)) {
        final solver = _solvers[metadata.name];
        if (solver != null) {
          result.add(solver);
        }
      }
    }

    return result;
  }

  /// 获取所有求解器
  List<MechanicsSolver> get allSolvers {
    final allMetadata = getAllMetadata();
    return allMetadata.map((m) => _solvers[m.name]).whereType<MechanicsSolver>().toList();
  }

  /// 根据名称获取求解器
  // ignore: unused_element
  MechanicsSolver? _getSolverByName(String solverName) {
    _lock.add(null);
    try {
      return _solvers[solverName];
    } finally {
      _lock.removeLast();
    }
  }

  @override
  String toString() {
    final snapshot = getEnhancedSnapshot();
    return 'EnhancedMechanicsSolverRegistry(solvers: ${snapshot.keys.length}, healthy: ${healthCheck().isEmpty})';
  }
}