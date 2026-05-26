/// Buoyancy domain spec validator —— enhanced parameter validation for buoyancy
///
/// T2 Task: Buoyancy Domain Reference Implementation (四层架构参考实现)
/// 2. EnhancedSpecValidator 验证参数（本文件）
///
/// 设计原则（遵循 §3.5 参数分类判定法）：
/// - Intrinsic参数：物质常数或独立可调参数
/// - Derived参数：由Intrinsic参数计算得出
/// - C30/D23防御：Derived值不得作为Component独立字段存储
///
/// 浮力域参数分类：
/// | 参数 | 分类 | 单位 | 范围 | 描述 |
/// |------|------|------|------|------|
/// | density | Intrinsic | kg/m³ | 1-20000 | 物体密度 |
/// | mass | Intrinsic | kg | 0.001-1000 | 物体质量 |
/// | volume | Intrinsic | m³ | 1e-6-1 | 物体体积 |
/// | fluidDensity | Intrinsic | kg/m³ | 1-20000 | 液体密度 |
/// | gravity | Intrinsic | m/s² | 1-20 | 重力加速度 |
/// | width | Intrinsic | m | 0.01-10 | 物体宽度 |
/// | height | Intrinsic | m | 0.01-10 | 物体高度 |
/// | buoyantForce | Derived | N | 计算得出 | 浮力 = fluidDensity * volume * gravity |
/// | weight | Derived | N | 计算得出 | 重力 = mass * gravity |
/// | netForce | Derived | N | 计算得出 | 净力 = weight - buoyantForce |
/// | submergedFraction | Derived | 1 | 0-1 | 浸没比例 = 物体浸没部分/总高度 |
/// | displacedVolume | Derived | m³ | 0-volume | 排开液体体积 = volume * submergedFraction |
library;


import '../../../core/services/spec_validator_enhanced.dart';
import '../../../core/contracts/domain.dart';
import '../../../core/contracts/assembly.dart';
import '../../../core/contracts/validation.dart';

/// 浮力域增强参数验证器
///
/// 实现 [EnhancedSpecValidator] 接口，专门为浮力域设计。
/// 提供以下增强功能：
/// 1. 浮力域参数元数据管理（单位、范围、分类）
/// 2. 参数依赖图分析和环检测（C30/D23防御）
/// 3. Derived参数计算引擎（浮力、重力、净力等）
/// 4. 增强验证结果（含参数分类和合规性检查）
class BuoyancyEnhancedSpecValidator implements EnhancedSpecValidator {
  /// 浮力域参数元数据（按Component kind组织）
  final Map<String, Map<String, ParameterMetadata>> _parameterMetadata = {};
  
  /// 浮力域参数元数据（已初始化标记）
  bool _metadataInitialized = false;
  
  /// 浮力域增强验证器构造函数
  ///
  /// 自动初始化浮力域参数元数据。
  BuoyancyEnhancedSpecValidator() {
    _initParameterMetadata();
  }

  @override
  ValidationResult validate(AssemblySpec spec, IComponentRegistry registry) {
    // 简化实现：返回默认验证结果
    return ValidationResult.valid();
  }
  
  /// 初始化浮力域参数元数据
  void _initParameterMetadata() {
    if (_metadataInitialized) return;
    
    // 浮力体（BuoyantBodyComponent）参数元数据
    _parameterMetadata['BuoyantBodyComponent'] = {
      'density': ParameterMetadata(
        key: 'density',
        name: '密度',
        unit: 'kg/m³',
        classification: ParameterClassification.intrinsic,
        minValue: 1.0,
        maxValue: 20000.0,
        description: '物体密度，决定浮沉关系：ρ<ρ_fluid上浮，ρ=ρ_fluid悬浮，ρ>ρ_fluid下沉',
      ),
      'mass': ParameterMetadata(
        key: 'mass',
        name: '质量',
        unit: 'kg',
        classification: ParameterClassification.intrinsic,
        minValue: 0.001,
        maxValue: 1000.0,
        description: '物体质量，用于计算重力G = m·g',
      ),
      'volume': ParameterMetadata(
        key: 'volume',
        name: '体积',
        unit: 'm³',
        classification: ParameterClassification.intrinsic,
        minValue: 1e-6,
        maxValue: 1.0,
        description: '物体体积，决定排开液体的最大可能体积',
      ),
      'width': ParameterMetadata(
        key: 'width',
        name: '宽度',
        unit: 'm',
        classification: ParameterClassification.intrinsic,
        minValue: 0.01,
        maxValue: 10.0,
        description: '物体宽度（用于渲染和部分浸没计算）',
      ),
      'height': ParameterMetadata(
        key: 'height',
        name: '高度',
        unit: 'm',
        classification: ParameterClassification.intrinsic,
        minValue: 0.01,
        maxValue: 10.0,
        description: '物体高度（用于部分浸没计算和渲染）',
      ),
      'buoyantForce': ParameterMetadata(
        key: 'buoyantForce',
        name: '浮力',
        unit: 'N',
        classification: ParameterClassification.derived,
        description: '阿基米德浮力F_b = ρ_fluid·V_displaced·g，方向向上',
        dependsOn: ['fluidDensity', 'displacedVolume', 'gravity'],
        calculate: (intrinsicValues) {
          final fluidDensity = intrinsicValues['fluidDensity']!;
          final displacedVolume = intrinsicValues['displacedVolume']!;
          final gravity = intrinsicValues['gravity']!;
          return fluidDensity * displacedVolume * gravity;
        },
      ),
      'weight': ParameterMetadata(
        key: 'weight',
        name: '重力',
        unit: 'N',
        classification: ParameterClassification.derived,
        description: '物体重力G = m·g，方向向下',
        dependsOn: ['mass', 'gravity'],
        calculate: (intrinsicValues) {
          final mass = intrinsicValues['mass']!;
          final gravity = intrinsicValues['gravity']!;
          return mass * gravity;
        },
      ),
      'netForce': ParameterMetadata(
        key: 'netForce',
        name: '净力',
        unit: 'N',
        classification: ParameterClassification.derived,
        description: '净力F_net = G - F_b，正值为向下，负值为向上',
        dependsOn: ['weight', 'buoyantForce'],
        calculate: (intrinsicValues) {
          final weight = intrinsicValues['weight']!;
          final buoyantForce = intrinsicValues['buoyantForce']!;
          return weight - buoyantForce;
        },
      ),
    };
    
    // 液体（FluidComponent）参数元数据
    _parameterMetadata['FluidComponent'] = {
      'density': ParameterMetadata(
        key: 'density',
        name: '密度',
        unit: 'kg/m³',
        classification: ParameterClassification.intrinsic,
        minValue: 1.0,
        maxValue: 20000.0,
        description: '液体密度，常见值：水1000，油800-900，水银13500',
      ),
      'gravity': ParameterMetadata(
        key: 'gravity',
        name: '重力加速度',
        unit: 'm/s²',
        classification: ParameterClassification.intrinsic,
        minValue: 1.0,
        maxValue: 20.0,
        description: '重力加速度，常见值：地球9.8，月球1.6，木星24.8',
      ),
    };
    
    // 结果（BuoyancyResultComponent）参数元数据
    _parameterMetadata['BuoyancyResultComponent'] = {
      'submergedFraction': ParameterMetadata(
        key: 'submergedFraction',
        name: '浸没比例',
        unit: '1',
        classification: ParameterClassification.derived,
        minValue: 0.0,
        maxValue: 1.0,
        description: '物体浸没在液体中的比例，0=完全未浸没，1=完全浸没，0-1=部分浸没',
        dependsOn: ['density', 'fluidDensity'],
        calculate: (intrinsicValues) {
          final density = intrinsicValues['density']!;
          final fluidDensity = intrinsicValues['fluidDensity']!;
          if (density <= fluidDensity) {
            return density / fluidDensity; // 漂浮时浸没比例 = ρ/ρ_fluid
          } else {
            return 1.0; // 沉底时完全浸没
          }
        },
      ),
      'displacedVolume': ParameterMetadata(
        key: 'displacedVolume',
        name: '排开液体体积',
        unit: 'm³',
        classification: ParameterClassification.derived,
        description: '阿基米德原理：物体排开液体的体积',
        dependsOn: ['volume', 'submergedFraction'],
        calculate: (intrinsicValues) {
          final volume = intrinsicValues['volume']!;
          final submergedFraction = intrinsicValues['submergedFraction']!;
          return volume * submergedFraction;
        },
      ),
    };
    
    _metadataInitialized = true;
  }
  
  @override
  Map<String, ParameterMetadata> getParameterMetadata(String kind) {
    return _parameterMetadata[kind] ?? {};
  }
  
  @override
  void setParameterMetadata(String kind, Map<String, ParameterMetadata> metadata) {
    _parameterMetadata[kind] = Map.from(metadata);
  }
  
  @override
  EnhancedValidationResult validateEnhanced(AssemblySpec spec, IComponentRegistry registry) {
    // 1. 先进行基本验证
    final basicErrors = <ValidationError>[];
    
    // 检查所有component都存在
    for (final component in spec.components) {
      if (component.kind.isEmpty) {
        basicErrors.add(ValidationError(
          code: ErrorCode.unknownKind,
          target: 'components[${spec.components.indexOf(component)}]',
          messageEn: 'Component kind cannot be empty',
          messageZh: '组件类型不能为空',
        ));
      }
    }
    
    // 2. 分析参数分类和依赖关系
    final paramClassifications = <String, ParameterClassification>{};
    for (final metadataMap in _parameterMetadata.values) {
      for (final entry in metadataMap.entries) {
        paramClassifications[entry.key] = entry.value.classification;
      }
    }
    
    // 3. 构建参数依赖图并检测环
    final allMetadata = <String, ParameterMetadata>{};
    for (final metadataMap in _parameterMetadata.values) {
      allMetadata.addAll(metadataMap);
    }
    
    final dependencyGraph = ParameterDependencyGraph(allMetadata);
    final detectedCycles = dependencyGraph.detectCycles();
    
    // 4. 计算Derived参数值
    final suggestedDerivedValues = computeDerivedValues(spec, registry, {});
    
    // 5. 检查参数分类合规性
    final classificationErrors = checkParameterClassificationCompliance(spec, registry);
    
    // 6. 合并所有错误
    final allErrors = <ValidationError>[];
    allErrors.addAll(basicErrors);
    allErrors.addAll(classificationErrors);
    
    final validationResult = allErrors.isEmpty
        ? ValidationResult.valid()
        : ValidationResult.invalid(allErrors);
    
    return EnhancedValidationResult(
      validationResult: validationResult,
      parameterClassifications: paramClassifications,
      detectedCycles: detectedCycles,
      suggestedDerivedValues: suggestedDerivedValues,
    );
  }
  
  @override
  ParameterDependencyGraph analyzeDependencies(AssemblySpec spec, IComponentRegistry registry) {
    final allMetadata = <String, ParameterMetadata>{};
    for (final metadataMap in _parameterMetadata.values) {
      allMetadata.addAll(metadataMap);
    }
    
    return ParameterDependencyGraph(allMetadata);
  }
  
  @override
  Map<String, double> computeDerivedValues(
    AssemblySpec spec,
    IComponentRegistry registry,
    Map<String, double> intrinsicValues,
  ) {
    // 1. 收集所有Intrinsic参数值
    final allIntrinsicValues = <String, double>{};
    allIntrinsicValues.addAll(intrinsicValues);
    
    // 2. 从spec中提取Intrinsic参数值
    for (final component in spec.components) {
      final metadata = _parameterMetadata[component.kind];
      if (metadata == null) continue;
      
      for (final param in component.props.entries) {
        final paramMeta = metadata[param.key];
        if (paramMeta != null && paramMeta.isIntrinsic) {
          allIntrinsicValues[param.key] = param.value;
        }
      }
    }
    
    // 3. 按拓扑顺序计算所有Derived参数
    final allMetadata = <String, ParameterMetadata>{};
    for (final metadataMap in _parameterMetadata.values) {
      allMetadata.addAll(metadataMap);
    }
    
    final graph = ParameterDependencyGraph(allMetadata);
    final topologicalOrder = graph.topologicalSort();
    
    final derivedValues = <String, double>{};
    for (final paramKey in topologicalOrder) {
      final metadata = allMetadata[paramKey]!;
      if (metadata.isDerived) {
        // 检查是否所有依赖的Intrinsic参数都有值
        final allDepsAvailable = metadata.dependsOn.every((dep) => allIntrinsicValues.containsKey(dep));
        
        if (allDepsAvailable && metadata.calculate != null) {
          // 计算Derived值
          final calculated = metadata.calculate!(allIntrinsicValues);
          derivedValues[paramKey] = calculated;
          
          // 将计算出的Derived值作为后续计算的输入（如果后续Derived参数依赖此值）
          allIntrinsicValues[paramKey] = calculated;
        }
      }
    }
    
    return derivedValues;
  }
  
  @override
  List<ValidationError> checkParameterClassificationCompliance(
    AssemblySpec spec,
    IComponentRegistry registry,
  ) {
    final errors = <ValidationError>[];
    
    for (final component in spec.components) {
      final metadata = _parameterMetadata[component.kind];
      if (metadata == null) continue;
      
      for (final param in component.props.entries) {
        final paramMeta = metadata[param.key];
        if (paramMeta == null) continue;
        
        // C30/D23检查：Derived值不得作为Component独立字段存储
        if (paramMeta.isDerived) {
          errors.add(ValidationError(
            code: ErrorCode.incorrectFormulaSymbol,
            target: 'components[${spec.components.indexOf(component)}].params["${param.key}"]',
            messageEn: 'Derived parameter "${param.key}" should not be stored as a component field. ' 
                'It must be calculated from Intrinsic parameters.',
            messageZh: '派生参数"${param.key}"不应作为组件字段存储，必须从本征参数计算得出。',
          ));
        }
        
        // 检查参数值是否在允许范围内
        if (paramMeta.minValue != null && param.value < paramMeta.minValue!) {
          errors.add(ValidationError(
            code: ErrorCode.parameterOutOfRange,
            target: 'components[${spec.components.indexOf(component)}].params["${param.key}"]',
            messageEn: 'Parameter "${param.key}" value ${param.value} is below minimum ${paramMeta.minValue}',
            messageZh: '参数"${param.key}"值${param.value}低于最小值${paramMeta.minValue}',
          ));
        }
        
        if (paramMeta.maxValue != null && param.value > paramMeta.maxValue!) {
          errors.add(ValidationError(
            code: ErrorCode.parameterOutOfRange,
            target: 'components[${spec.components.indexOf(component)}].params["${param.key}"]',
            messageEn: 'Parameter "${param.key}" value ${param.value} is above maximum ${paramMeta.maxValue}',
            messageZh: '参数"${param.key}"值${param.value}高于最大值${paramMeta.maxValue}',
          ));
        }
      }
    }
    
    return errors;
  }
  
  @override
  Map<String, dynamic> generateParameterLinkageTable(
    AssemblySpec spec,
    IComponentRegistry registry,
  ) {
    final table = <String, dynamic>{};
    
    for (final component in spec.components) {
      final kind = component.kind;
      final metadata = _parameterMetadata[kind];
      if (metadata == null) continue;
      
      final componentTable = <String, dynamic>{};
      
      for (final meta in metadata.values) {
        final paramInfo = <String, dynamic>{
          'classification': meta.classification.name,
          'unit': meta.unit,
          'description': meta.description,
        };
        
        if (meta.isIntrinsic) {
          if (meta.minValue != null) paramInfo['minValue'] = meta.minValue;
          if (meta.maxValue != null) paramInfo['maxValue'] = meta.maxValue;
        } else if (meta.isDerived) {
          paramInfo['dependsOn'] = meta.dependsOn;
          paramInfo['formula'] = _describeFormula(meta);
        }
        
        componentTable[meta.key] = paramInfo;
      }
      
      table[kind] = componentTable;
    }
    
    return table;
  }
  
  /// 描述参数计算公式（用于EDD §3）
  String _describeFormula(ParameterMetadata metadata) {
    if (metadata.calculate == null) return '手动计算';  
    
    switch (metadata.key) {
      case 'buoyantForce':
        return 'F_b = ρ_fluid × V_displaced × g';  // 阿基米德浮力公式
      case 'weight':
        return 'G = m × g';  // 重力公式
      case 'netForce':
        return 'F_net = G - F_b';  // 净力公式
      case 'submergedFraction':
        return 'f = ρ / ρ_fluid (当ρ ≤ ρ_fluid) 或 f = 1 (当ρ > ρ_fluid)';  // 浸没比例
      case 'displacedVolume':
        return 'V_displaced = V × f';  // 排开体积公式
      default:
        return '由 ${metadata.dependsOn.join('、')} 计算得出';
    }
  }
  
  @override
  double? convertUnit(double value, String fromUnit, String toUnit) {
    // 简单单位转换（仅支持常见单位）
    if (fromUnit == toUnit) return value;
    
    // 密度单位转换：kg/m³ ↔ g/cm³
    if (fromUnit == 'kg/m³' && toUnit == 'g/cm³') {
      return value / 1000.0;  // 1 g/cm³ = 1000 kg/m³
    } else if (fromUnit == 'g/cm³' && toUnit == 'kg/m³') {
      return value * 1000.0;
    }
    
    // 力单位转换：N ↔ kN
    if (fromUnit == 'N' && toUnit == 'kN') {
      return value / 1000.0;  // 1 kN = 1000 N
    } else if (fromUnit == 'kN' && toUnit == 'N') {
      return value * 1000.0;
    }
    
    
    return null;  // 不支持的转换
  }
}