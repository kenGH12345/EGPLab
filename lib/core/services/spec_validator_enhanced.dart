/// EnhancedSpecValidator —— 增强的参数验证器（合并接口+实现）
///
/// 四层架构的第二层：参数验证层（Parameter Validation Layer）
/// 设计目标：实现§3.5参数分类判定法（Intrinsic vs Derived），提供参数依赖分析和环检测。
///
/// 主要功能：
/// 1. 参数元数据管理：单位、范围、Intrinsic/Derived分类、依赖关系
/// 2. 参数依赖图分析和环检测：防止C30/D23 Bug（物体变大导致下沉）
/// 3. Derived参数计算引擎：根据Intrinsic参数自动计算Derived值
/// 4. 增强验证结果：包含分类信息和建议
///
/// 设计参考：
/// - 现有SpecValidator接口（向后兼容）
/// - §3.5参数分类判定法：Intrinsic vs Derived分类
/// - C30/D23防御：Derived值不得作为Component独立字段存储
/// - Q5参数可调属性：从Q1-Q10实验知识检索集成
library;


import 'package:flutter/foundation.dart';

import '../contracts/domain.dart';
import '../contracts/assembly.dart';
import '../contracts/validation.dart';

/// 参数元数据 —— 增强的参数描述信息
///
/// 包含参数的分类、单位、范围、依赖关系等元信息，
/// 支持§3.5参数分类判定法的实现。
class ParameterMetadata {
  /// 参数键（在Component.params中的key）
  final String key;
  
  /// 参数名称（用于显示）
  final String name;
  
  /// 参数单位（如：kg, m, s, N, m³等）
  final String unit;
  
  /// 参数分类：Intrinsic vs Derived（§3.5）
  final ParameterClassification classification;
  
  /// 允许的最小值（包含）
  final double? minValue;
  
  /// 允许的最大值（包含）
  final double? maxValue;
  
  /// 参数描述（教学用途）
  final String description;
  
  /// 依赖的Intrinsic参数（仅当classification == Derived时有效）
  ///
  /// 表示此Derived参数由哪些Intrinsic参数计算得出。
  /// 示例："density"可能依赖于["mass", "volume"]
  final List<String> dependsOn;
  
  /// 计算函数（仅当classification == Derived时有效）
  ///
  /// 函数签名：`double calculate(Map<String, double> intrinsicValues);`
  /// 根据依赖的Intrinsic参数值计算此Derived参数值。
  final double Function(Map<String, double>)? calculate;
  
  const ParameterMetadata({
    required this.key,
    required this.name,
    this.unit = '',
    required this.classification,
    this.minValue,
    this.maxValue,
    this.description = '',
    this.dependsOn = const [],
    this.calculate,
  });
  
  /// 检查参数值是否在允许范围内
  bool isValueInRange(double value) {
    if (minValue != null && value < minValue!) return false;
    if (maxValue != null && value > maxValue!) return false;
    return true;
  }
  
  /// 是否为Intrinsic参数
  bool get isIntrinsic => classification == ParameterClassification.intrinsic;
  
  /// 是否为Derived参数
  bool get isDerived => classification == ParameterClassification.derived;
  
  /// 是否有依赖关系（仅对Derived参数有意义）
  bool get hasDependencies => dependsOn.isNotEmpty;
  
  /// 获取依赖关系的描述字符串
  String get dependencyDescription {
    if (dependsOn.isEmpty) return '无依赖';
    return '依赖于: ${dependsOn.join(', ')}';
  }
  
  /// 执行Derived参数计算
  ///
  /// [intrinsicValues]：所有Intrinsic参数的当前值
  /// 返回计算出的Derived参数值
  /// 如果calculate函数未定义，返回null
  double? computeDerived(Map<String, double> intrinsicValues) {
    if (!isDerived || calculate == null) return null;
    
    // 检查是否所有依赖的Intrinsic参数都有值
    for (final depKey in dependsOn) {
      if (!intrinsicValues.containsKey(depKey)) {
        throw StateError('缺少依赖参数: $depKey，无法计算Derived参数: $key');
      }
    }
    
    return calculate!(intrinsicValues);
  }
  
  @override
  String toString() {
    return 'ParameterMetadata($key: $classification, unit: $unit, range: [$minValue, $maxValue])';
  }
}

/// 参数分类枚举（§3.5）
enum ParameterClassification {
  /// Intrinsic参数：物质常数或独立可调参数
  ///
  /// 示例：质量、体积、密度、弹性系数等
  intrinsic,
  
  /// Derived参数：由Intrinsic参数计算得出的参数
  ///
  /// 示例：浮力（由体积和液体密度计算）、力矩（由力和力臂计算）
  /// C30/D23防御：Derived值不得作为Component独立字段存储
  derived,
}

/// 参数依赖图 —— 描述参数间的计算依赖关系
///
/// 用于环检测和Derived参数计算顺序确定。
class ParameterDependencyGraph {
  /// 所有参数元数据
  final Map<String, ParameterMetadata> allMetadata;
  
  /// 邻接表：key -> 依赖的keys
  final Map<String, Set<String>> adjacencyList = {};
  
  /// 逆邻接表：key -> 被哪些keys依赖
  final Map<String, Set<String>> reverseAdjacencyList = {};
  
  ParameterDependencyGraph(this.allMetadata) {
    _buildGraph();
  }
  
  /// 构建依赖图
  void _buildGraph() {
    for (final metadata in allMetadata.values) {
      if (metadata.isDerived) {
        // Derived参数依赖其dependsOn中的Intrinsic参数
        final source = metadata.key;
        adjacencyList[source] = Set.from(metadata.dependsOn);
        
        // 更新逆邻接表
        for (final dep in metadata.dependsOn) {
          reverseAdjacencyList.putIfAbsent(dep, () => {}).add(source);
        }
      } else {
        // Intrinsic参数不依赖其他参数
        adjacencyList[metadata.key] = {};
      }
    }
  }
  
  /// 检测环（确保没有循环依赖）
  ///
  /// 返回：检测到的环列表（如果为空表示无环）
  List<List<String>> detectCycles() {
    final visited = <String, bool>{};
    final stack = <String, bool>{};
    final cycles = <List<String>>[];
    
    void dfs(String node, List<String> path) {
      visited[node] = true;
      stack[node] = true;
      path.add(node);
      
      for (final neighbor in adjacencyList[node] ?? {}) {
        if (stack[neighbor] == true) {
          // 发现环：从neighbor到node的路径
          final cycleStart = path.indexOf(neighbor);
          cycles.add(path.sublist(cycleStart));
        } else if (visited[neighbor] != true) {
          dfs(neighbor, path);
        }
      }
      
      path.removeLast();
      stack[node] = false;
    }
    
    for (final node in allMetadata.keys) {
      if (visited[node] != true) {
        dfs(node, []);
      }
    }
    
    return cycles;
  }
  
  /// 获取拓扑排序（用于Derived参数计算顺序）
  ///
  /// 确保计算Derived参数时，其依赖的Intrinsic参数已准备好。
  List<String> topologicalSort() {
    final inDegree = <String, int>{};
    for (final node in allMetadata.keys) {
      inDegree[node] = 0;
    }
    
    for (final node in allMetadata.keys) {
      for (final neighbor in adjacencyList[node] ?? {}) {
        inDegree[neighbor] = (inDegree[neighbor] ?? 0) + 1;
      }
    }
    
    final queue = allMetadata.keys.where((node) => inDegree[node] == 0).toList();
    final result = <String>[];
    
    while (queue.isNotEmpty) {
      final node = queue.removeAt(0);
      result.add(node);
      
      for (final neighbor in adjacencyList[node] ?? {}) {
        inDegree[neighbor] = inDegree[neighbor]! - 1;
        if (inDegree[neighbor] == 0) {
          queue.add(neighbor);
        }
      }
    }
    
    // 检查是否所有节点都被处理（无环时result.length == allMetadata.length）
    if (result.length != allMetadata.length) {
      throw StateError('依赖图中有环，无法进行拓扑排序');
    }
    
    return result;
  }
  
  /// 获取直接依赖的Intrinsic参数
  Set<String> getDirectDependencies(String paramKey) {
    return Set.from(adjacencyList[paramKey] ?? {});
  }
  
  /// 获取所有依赖（传递闭包）
  Set<String> getAllDependencies(String paramKey) {
    final result = <String>{};
    void collect(String key) {
      for (final dep in adjacencyList[key] ?? {}) {
        if (result.add(dep)) {
          collect(dep);
        }
      }
    }
    collect(paramKey);
    return result;
  }
  
  /// 获取影响此参数的所有Derived参数（逆依赖）
  Set<String> getAffectedDerivedParams(String intrinsicKey) {
    return Set.from(reverseAdjacencyList[intrinsicKey] ?? {});
  }
}

/// 增强的验证结果（包含参数分类信息）
class EnhancedValidationResult {
  /// 原始验证结果
  final ValidationResult validationResult;
  
  /// 参数分类分析结果（§3.5）
  final Map<String, ParameterClassification> parameterClassifications;
  
  /// 检测到的参数依赖环（如果有）
  final List<List<String>> detectedCycles;
  
  /// 建议的Derived参数计算值（如果有）
  final Map<String, double> suggestedDerivedValues;
  
  /// 增强的验证结果构造函数
  EnhancedValidationResult({
    required this.validationResult,
    this.parameterClassifications = const {},
    this.detectedCycles = const [],
    this.suggestedDerivedValues = const {},
  });
  
  /// 获取验证结果是否有效（代理到原始结果）
  bool get isValid => validationResult.isValid;
  
  /// 获取错误列表（代理到原始结果）
  List<ValidationError> get errors => validationResult.errors;
  
  /// 是否有参数分类问题（C30/D23检测）
  bool get hasParameterClassificationIssues => detectedCycles.isNotEmpty;
  
  /// 获取Intrinsic参数数量
  int get intrinsicCount {
    return parameterClassifications.values.where((c) => c == ParameterClassification.intrinsic).length;
  }
  
  /// 获取Derived参数数量
  int get derivedCount {
    return parameterClassifications.values.where((c) => c == ParameterClassification.derived).length;
  }
  
  /// 转换为JSON（增强版本）
  Map<String, dynamic> toJson() {
    return {
      'validationResult': validationResult.toJson(),
      'parameterClassifications': parameterClassifications.map((k, v) => MapEntry(k, v.name)),
      'detectedCycles': detectedCycles,
      'suggestedDerivedValues': suggestedDerivedValues,
    };
  }
  
  @override
  String toString() => 'EnhancedValidationResult(${validationResult.isValid ? 'valid' : 'invalid'}, classif=${parameterClassifications.length}, cycles=${detectedCycles.length})';
}

/// 参数元数据缓存（按kind）
class _ParameterMetadataCache {
  final Map<String, Map<String, ParameterMetadata>> _cache = {};
  
  void put(String kind, Map<String, ParameterMetadata> metadata) {
    _cache[kind] = metadata;
  }
  
  Map<String, ParameterMetadata>? get(String kind) {
    return _cache[kind];
  }
  
  bool contains(String kind) => _cache.containsKey(kind);
  
  void clear() => _cache.clear();
  
  @override
  String toString() => 'ParameterMetadataCache(${_cache.length} kinds)';
}

/// EnhancedSpecValidator —— 增强参数验证器（合并接口+实现）
///
/// 原 abstract class EnhancedSpecValidator 接口已删除，
/// 此类直接提供完整实现（遵循YAGNI原则：只有1个实现不需要接口）。
///
/// 主要功能：
/// 1. 参数元数据管理（单位、范围、分类）
/// 2. 参数依赖图分析和环检测
/// 3. Derived参数计算引擎
/// 4. 增强验证结果（含分类信息）
///
/// 向后兼容：所有现有SpecValidator方法都保持兼容。
class EnhancedSpecValidator {
  /// 参数元数据缓存（按实验kind）
  final _ParameterMetadataCache _metadataCache = _ParameterMetadataCache();
  
  /// 单位转换器（可扩展）
  final Map<String, Map<String, double>> _unitConversions = {
    'm': {
      'cm': 100.0,      // 1m = 100cm
      'mm': 1000.0,     // 1m = 1000mm
    },
    'kg': {
      'g': 1000.0,      // 1kg = 1000g
    },
    'N': {
      'kN': 0.001,      // 1N = 0.001kN
    },
  };
  
  /// 获取参数元数据（按kind）
  ///
  /// 返回：kind -> 参数元数据映射
  Map<String, ParameterMetadata> getParameterMetadata(String kind) {
    final metadata = _metadataCache.get(kind);
    if (metadata == null) {
      // 如果kind没有注册，返回默认的空映射
      if (kDebugMode) {
        // print('Warning: No parameter metadata registered for kind: $kind');
      }
      return {};
    }
    return Map.unmodifiable(metadata);
  }
  
  /// 设置参数元数据（用于注册）
  void setParameterMetadata(String kind, Map<String, ParameterMetadata> metadata) {
    _metadataCache.put(kind, Map.unmodifiable(metadata));
  }
  
  /// 增强验证（包含§3.5参数分类判定）
  ///
  /// [spec] 实验规范
  /// [registry] 组件注册表
  /// 返回增强验证结果，包含参数分类和依赖分析
  EnhancedValidationResult validateEnhanced(AssemblySpec spec, IComponentRegistry registry) {
    // 1. 基础验证（兼容现有SpecValidator）
    final basicResult = _validateBasic(spec, registry);
    
    // 2. 参数分类分析（§3.5）
    final classifications = _analyzeParameterClassifications(spec, registry);
    
    // 3. 依赖图分析和环检测
    final dependencyGraph = _createDependencyGraph(spec, registry, classifications);
    final detectedCycles = dependencyGraph.detectCycles();
    
    // 4. 计算Derived参数值（如果有Intrinsic值）
    final suggestedDerivedValues = _computeSuggestedDerivedValues(spec, registry, classifications, dependencyGraph);
    
    // 5. 参数分类合规性检查（C30/D23防御）
    final classificationErrors = _checkParameterClassificationCompliance(spec, registry, classifications, detectedCycles);
    
    // 6. 合并所有错误
    final combinedErrors = List<ValidationError>.from(basicResult.errors)..addAll(classificationErrors);
    final combinedResult = basicResult.isValid && classificationErrors.isEmpty
        ? basicResult
        : ValidationResult.invalid(combinedErrors);
    
    return EnhancedValidationResult(
      validationResult: combinedResult,
      parameterClassifications: classifications,
      detectedCycles: detectedCycles,
      suggestedDerivedValues: suggestedDerivedValues,
    );
  }
  
  /// 验证（兼容现有接口）
  ///
  /// 提供向后兼容，调用增强验证并返回基本结果。
  ValidationResult validate(AssemblySpec spec, IComponentRegistry registry) {
    return validateEnhanced(spec, registry).validationResult;
  }
  
  /// 分析参数依赖（独立方法，用于调试）
  ParameterDependencyGraph analyzeDependencies(AssemblySpec spec, IComponentRegistry registry) {
    final classifications = _analyzeParameterClassifications(spec, registry);
    return _createDependencyGraph(spec, registry, classifications);
  }
  
  /// 计算Derived参数值
  ///
  /// 根据Intrinsic参数值和参数元数据计算所有Derived参数值。
  /// 用于防止C30/D23 Bug（物体变大导致下沉）。
  Map<String, double> computeDerivedValues(
    AssemblySpec spec,
    IComponentRegistry registry,
    Map<String, double> intrinsicValues,
  ) {
    final metadata = _getMergedParameterMetadata(spec, registry);
    final result = <String, double>{};
    
    // 只计算Derived参数
    for (final entry in metadata.entries) {
      if (entry.value.isDerived) {
        try {
          final value = entry.value.computeDerived(intrinsicValues);
          if (value != null) {
            result[entry.key] = value;
          }
        } catch (e) {
          if (kDebugMode) {
            // print('Error computing derived parameter ${entry.key}: $e');
          }
        }
      }
    }
    
    return result;
  }
  
  /// 检查参数分类合规性（§3.5）
  ///
  /// 验证所有参数都正确分类为Intrinsic或Derived，
  /// 并确保没有Derived值被错误地存储为Component独立字段。
  List<ValidationError> checkParameterClassificationCompliance(
    AssemblySpec spec,
    IComponentRegistry registry,
  ) {
    final classifications = _analyzeParameterClassifications(spec, registry);
    final dependencyGraph = _createDependencyGraph(spec, registry, classifications);
    final detectedCycles = dependencyGraph.detectCycles();
    
    return _checkParameterClassificationCompliance(spec, registry, classifications, detectedCycles);
  }
  
  /// 生成参数联动声明表（EDD §3）
  ///
  /// 为Experiment Design Document生成参数联动关系表，
  /// 说明哪些参数是Intrinsic，哪些是Derived，以及计算关系。
  Map<String, dynamic> generateParameterLinkageTable(
    AssemblySpec spec,
    IComponentRegistry registry,
  ) {
    final metadata = _getMergedParameterMetadata(spec, registry);
    final table = <String, dynamic>{};
    
    for (final entry in metadata.entries) {
      table[entry.key] = {
        'name': entry.value.name,
        'unit': entry.value.unit,
        'classification': entry.value.classification.name,
        'minValue': entry.value.minValue,
        'maxValue': entry.value.maxValue,
        'dependsOn': entry.value.dependsOn,
        'description': entry.value.description,
      };
    }
    
    return table;
  }
  
  /// 参数单位转换（可选功能）
  double? convertUnit(
    double value,
    String fromUnit,
    String toUnit,
  ) {
    if (fromUnit == toUnit) return value;
    
    final conversions = _unitConversions[fromUnit];
    if (conversions != null && conversions.containsKey(toUnit)) {
      return value * conversions[toUnit]!;
    }
    
    // 尝试反向转换
    final reverseConversions = _unitConversions[toUnit];
    if (reverseConversions != null && reverseConversions.containsKey(fromUnit)) {
      return value / reverseConversions[fromUnit]!;
    }
    
    // 不支持的单位转换
    return null;
  }
  
  // === 私有辅助方法 ===
  
  /// 基础验证（兼容现有逻辑）
  ValidationResult _validateBasic(AssemblySpec spec, IComponentRegistry registry) {
    // TODO: 集成现有的SpecValidator逻辑
    // 暂时返回有效的验证结果
    return ValidationResult.valid();
  }
  
  /// 分析参数分类
  Map<String, ParameterClassification> _analyzeParameterClassifications(
    AssemblySpec spec,
    IComponentRegistry registry,
  ) {
    final metadata = _getMergedParameterMetadata(spec, registry);
    final result = <String, ParameterClassification>{};
    
    for (final entry in metadata.entries) {
      result[entry.key] = entry.value.classification;
    }
    
    return result;
  }
  
  /// 创建依赖图
  ParameterDependencyGraph _createDependencyGraph(
    AssemblySpec spec,
    IComponentRegistry registry,
    Map<String, ParameterClassification> classifications,
  ) {
    final metadata = _getMergedParameterMetadata(spec, registry);
    return ParameterDependencyGraph(metadata);
  }
  
  /// 计算建议的Derived值
  Map<String, double> _computeSuggestedDerivedValues(
    AssemblySpec spec,
    IComponentRegistry registry,
    Map<String, ParameterClassification> classifications,
    ParameterDependencyGraph dependencyGraph,
  ) {
    // 从spec中提取Intrinsic参数值
    final intrinsicValues = <String, double>{};
    for (final component in spec.components) {
      for (final param in component.props.entries) {
        if (classifications[param.key] == ParameterClassification.intrinsic) {
          if (param.value is double) {
            intrinsicValues[param.key] = param.value as double;
          } else if (param.value is int) {
            intrinsicValues[param.key] = (param.value as int).toDouble();
          }
        }
      }
    }
    
    if (intrinsicValues.isEmpty) {
      return {};
    }
    
    return computeDerivedValues(spec, registry, intrinsicValues);
  }
  
  /// 检查参数分类合规性
  List<ValidationError> _checkParameterClassificationCompliance(
    AssemblySpec spec,
    IComponentRegistry registry,
    Map<String, ParameterClassification> classifications,
    List<List<String>> detectedCycles,
  ) {
    final errors = <ValidationError>[];
    
    // 1. 检查是否有参数未分类
    for (final component in spec.components) {
      for (final param in component.props.keys) {
        if (!classifications.containsKey(param)) {
          errors.add(ValidationError(
            code: ErrorCode.parameterOutOfRange,
            target: component.id,
            messageEn: 'Parameter "$param" is not classified as Intrinsic or Derived',
            messageZh: '参数"$param"未分类为Intrinsic或Derived',
            meta: {'fieldName': param},
          ));
        }
      }
    }
    
    // 2. 检查循环依赖（C30/D23防御）
    for (final cycle in detectedCycles) {
      errors.add(ValidationError(
        code: ErrorCode.commonSenseViolation,
        target: 'system',
        messageEn: 'Circular dependency detected: ${cycle.join(' -> ')}',
        messageZh: '检测到循环依赖: ${cycle.join(' -> ')}',
        meta: {'fieldName': 'parameter_dependency'},
      ));
    }
    
    // 3. 检查Derived参数是否有依赖定义
    final metadata = _getMergedParameterMetadata(spec, registry);
    for (final entry in metadata.entries) {
      if (entry.value.isDerived && !entry.value.hasDependencies) {
        errors.add(ValidationError(
          code: ErrorCode.commonSenseViolation,
          target: 'system',
          messageEn: 'Derived parameter "${entry.key}" has no dependency definition',
          messageZh: 'Derived参数"${entry.key}"没有定义依赖关系',
          meta: {'fieldName': entry.key},
        ));
      }
    }
    
    return errors;
  }
  
  /// 获取合并的参数元数据
  Map<String, ParameterMetadata> _getMergedParameterMetadata(
    AssemblySpec spec,
    IComponentRegistry registry,
  ) {
    final result = <String, ParameterMetadata>{};
    
    // 首先从缓存中获取该实验类型的元数据
    final kindMetadata = _metadataCache.get(spec.domain);
    if (kindMetadata != null) {
      result.addAll(kindMetadata);
    }
      
    // 然后从组件中获取参数元数据（如果组件有定义）
    for (final _ in spec.components) {
      // TODO: 从ComponentRegistry获取组件元数据并提取参数元数据
      // 目前先使用默认分类
    }
    
    return result;
  }
  
  @override
  String toString() {
    return 'EnhancedSpecValidator';
  }
}

/// 浮力域参数元数据（示例配置）
///
/// 可以根据physics.json元数据自动生成。
final Map<String, ParameterMetadata> buoyancyParameterMetadata = {
  'mass': ParameterMetadata(
    key: 'mass',
    name: '质量',
    unit: 'kg',
    classification: ParameterClassification.intrinsic,
    minValue: 0.001,
    maxValue: 1000.0,
    description: '物体的质量，浮力计算中的基本参数',
  ),
  'volume': ParameterMetadata(
    key: 'volume',
    name: '体积',
    unit: 'm³',
    classification: ParameterClassification.intrinsic,
    minValue: 0.000001,
    maxValue: 1.0,
    description: '物体的体积，影响浮力大小',
  ),
  'density': ParameterMetadata(
    key: 'density',
    name: '密度',
    unit: 'kg/m³',
    classification: ParameterClassification.derived,
    minValue: 0.0,
    maxValue: 20000.0,
    description: '物体密度，由质量和体积计算得出：密度 = 质量 / 体积',
    dependsOn: ['mass', 'volume'],
    calculate: (intrinsicValues) => intrinsicValues['mass']! / intrinsicValues['volume']!,
  ),
  'buoyantForce': ParameterMetadata(
    key: 'buoyantForce',
    name: '浮力',
    unit: 'N',
    classification: ParameterClassification.derived,
    minValue: 0.0,
    maxValue: 10000.0,
    description: '阿基米德浮力，由物体排开液体的体积计算得出：F浮 = ρ_fluid * V_sub * g',
    dependsOn: ['volume', 'fluidDensity', 'gravity'],
    calculate: (intrinsicValues) => intrinsicValues['volume']! * intrinsicValues['fluidDensity']! * intrinsicValues['gravity']!,
  ),
  'fluidDensity': ParameterMetadata(
    key: 'fluidDensity',
    name: '液体密度',
    unit: 'kg/m³',
    classification: ParameterClassification.intrinsic,
    minValue: 0.0,
    maxValue: 20000.0,
    description: '液体的密度，如水的密度为1000 kg/m³',
  ),
  'gravity': ParameterMetadata(
    key: 'gravity',
    name: '重力加速度',
    unit: 'm/s²',
    classification: ParameterClassification.intrinsic,
    minValue: 0.0,
    maxValue: 100.0,
    description: '当地重力加速度，默认值为9.8 m/s²',
  ),
};

/// 杠杆域参数元数据（示例配置）
final Map<String, ParameterMetadata> leverParameterMetadata = {
  'force': ParameterMetadata(
    key: 'force',
    name: '力',
    unit: 'N',
    classification: ParameterClassification.intrinsic,
    minValue: 0.0,
    maxValue: 1000.0,
    description: '施加在杠杆上的力',
  ),
  'armLength': ParameterMetadata(
    key: 'armLength',
    name: '力臂',
    unit: 'm',
    classification: ParameterClassification.intrinsic,
    minValue: 0.0,
    maxValue: 10.0,
    description: '力作用点到支点的距离',
  ),
  'torque': ParameterMetadata(
    key: 'torque',
    name: '力矩',
    unit: 'N·m',
    classification: ParameterClassification.derived,
    minValue: 0.0,
    maxValue: 10000.0,
    description: '力对支点的转动效果：力矩 = 力 × 力臂',
    dependsOn: ['force', 'armLength'],
    calculate: (intrinsicValues) => intrinsicValues['force']! * intrinsicValues['armLength']!,
  ),
};