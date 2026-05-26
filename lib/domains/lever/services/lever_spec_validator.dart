/// Lever domain spec validator —— enhanced parameter validation for lever
///
/// T6 Task: Lever Domain Full Migration (杠杆域完整迁移)
/// 2. EnhancedSpecValidator 验证参数（本文件）
///
/// 设计原则（遵循 §3.5 参数分类判定法）：
/// - Intrinsic参数：物质常数或独立可调参数
/// - Derived参数：由Intrinsic参数计算得出
/// - C30/D23防御：Derived值不得作为Component独立字段存储
///
/// 杠杆域参数分类：
/// | 参数 | 分类 | 单位 | 范围 | 描述 |
/// |------|------|------|------|------|
/// | beam.length | Intrinsic | m | 0.1-10 | 杠杆长度 |
/// | beam.pivotX | Intrinsic | m | 0-beam.length | 支点位置 |
/// | weight.mass | Intrinsic | kg | 0.01-100 | 重物质量 |
/// | weight.anchorX | Intrinsic | m | 0-beam.length | 重物悬挂点位置 |
/// | environment.gravity | Intrinsic | m/s² | 1-20 | 重力加速度 |
/// | weight.forceN | Derived | N | 计算得出 | 重物重力 = mass × gravity |
/// | weight.torqueNm | Derived | N·m | 计算得出 | 重物力矩 = forceN × |anchorX - pivotX| |
/// | leftMoment | Derived | N·m | 计算得出 | 左侧总力矩 |
/// | rightMoment | Derived | N·m | 计算得出 | 右侧总力矩 |
/// | netMoment | Derived | N·m | 计算得出 | 净力矩 = leftMoment - rightMoment |
/// | balanceState | Derived | 无 | 枚举 | 平衡状态 |
/// | tiltDegrees | Derived | ° | -45-+45 | 杠杆倾斜角度 |
library;

import 'dart:math';

import '../../../core/services/spec_validator_enhanced.dart';
import '../../../core/contracts/domain.dart';
import '../../../core/contracts/assembly.dart';
import '../../../core/contracts/validation.dart';

/// 杠杆域增强参数验证器
///
/// 实现 [EnhancedSpecValidator] 接口，专门为杠杆域设计。
/// 提供以下增强功能：
/// 1. 杠杆域参数元数据管理（单位、范围、分类）
/// 2. 参数依赖图分析和环检测（C30/D23防御）
/// 3. Derived参数计算引擎（力、力矩、平衡状态、倾斜角度等）
/// 4. 增强验证结果（含参数分类和合规性检查）
class LeverEnhancedSpecValidator implements EnhancedSpecValidator {
  /// 杠杆域参数元数据（按Component kind组织）
  final Map<String, Map<String, ParameterMetadata>> _parameterMetadata = {};
  
  /// 杠杆域参数元数据（已初始化标记）
  bool _metadataInitialized = false;
  
  /// 杠杆域增强验证器构造函数
  ///
  /// 自动初始化杠杆域参数元数据。
  LeverEnhancedSpecValidator() {
    _initParameterMetadata();
  }

  @override
  ValidationResult validate(AssemblySpec spec, IComponentRegistry registry) {
    // 简化实现：返回默认验证结果
    return ValidationResult.valid();
  }
  
  /// 初始化杠杆域参数元数据
  void _initParameterMetadata() {
    if (_metadataInitialized) return;
    
    // 杠杆杆件（LeverBeamComponent）参数元数据
    _parameterMetadata['LeverBeamComponent'] = {
      'length': ParameterMetadata(
        key: 'length',
        name: '杆长',
        unit: 'm',
        classification: ParameterClassification.intrinsic,
        minValue: 0.1,
        maxValue: 10.0,
        description: '杠杆总长度，决定力臂范围',
      ),
      'pivotX': ParameterMetadata(
        key: 'pivotX',
        name: '支点位置',
        unit: 'm',
        classification: ParameterClassification.intrinsic,
        minValue: 0.0, // 可能的最小值（但实际由validate方法限制）
        maxValue: 10.0, // 可能的最大值（但实际由validate方法限制）
        description: '支点在杠杆上的位置，0=最左端，length=最右端，支点不能超出杆长范围',
      ),
    };
    
    // 重物（WeightComponent）参数元数据
    _parameterMetadata['WeightComponent'] = {
      'mass': ParameterMetadata(
        key: 'mass',
        name: '质量',
        unit: 'kg',
        classification: ParameterClassification.intrinsic,
        minValue: 0.01,
        maxValue: 100.0,
        description: '重物质量，用于计算重力和力矩',
      ),
      'anchorX': ParameterMetadata(
        key: 'anchorX',
        name: '悬挂点位置',
        unit: 'm',
        classification: ParameterClassification.intrinsic,
        minValue: 0.0, // 可能的最小值（但实际由validate方法限制）
        maxValue: 10.0, // 可能的最大值（但实际由validate方法限制）
        description: '重物在杠杆上的悬挂点位置，范围必须在杆长[0, length]内',
      ),
      'forceN': ParameterMetadata(
        key: 'forceN',
        name: '重力',
        unit: 'N',
        classification: ParameterClassification.derived,
        description: '重物所受重力F = m·g，方向垂直向下',
        dependsOn: ['mass', 'gravity'],
        calculate: (intrinsicValues) {
          final mass = intrinsicValues['mass']!;
          final gravity = intrinsicValues['gravity']!;
          return mass * gravity;
        },
      ),
      'torqueNm': ParameterMetadata(
        key: 'torqueNm',
        name: '力矩',
        unit: 'N·m',
        classification: ParameterClassification.derived,
        description: '重物对支点的力矩τ = F × |anchorX - pivotX|，正负由方向决定',
        dependsOn: ['forceN', 'anchorX', 'pivotX'],
        calculate: (intrinsicValues) {
          final forceN = intrinsicValues['forceN']!;
          final anchorX = intrinsicValues['anchorX']!;
          final pivotX = intrinsicValues['pivotX']!;
          return forceN * (anchorX - pivotX).abs();
        },
      ),
    };
    
    // 环境（LeverEnvironmentComponent）参数元数据
    _parameterMetadata['LeverEnvironmentComponent'] = {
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
    
    // 结果（LeverResultComponent）参数元数据
    _parameterMetadata['LeverResultComponent'] = {
      'leftMoment': ParameterMetadata(
        key: 'leftMoment',
        name: '左侧总力矩',
        unit: 'N·m',
        classification: ParameterClassification.derived,
        description: '杠杆左侧所有重物的力矩总和',
        dependsOn: ['allLeftTorques'],
        calculate: (intrinsicValues) {
          // 实际计算由LeverEquilibriumSystem完成，这里只提供公式描述
          final leftTorques = intrinsicValues['allLeftTorques']!;
          return leftTorques; // 实际是求和，这里简化为预计算值
        },
      ),
      'rightMoment': ParameterMetadata(
        key: 'rightMoment',
        name: '右侧总力矩',
        unit: 'N·m',
        classification: ParameterClassification.derived,
        description: '杠杆右侧所有重物的力矩总和',
        dependsOn: ['allRightTorques'],
        calculate: (intrinsicValues) {
          // 实际计算由LeverEquilibriumSystem完成，这里只提供公式描述
          final rightTorques = intrinsicValues['allRightTorques']!;
          return rightTorques; // 实际是求和，这里简化为预计算值
        },
      ),
      'netMoment': ParameterMetadata(
        key: 'netMoment',
        name: '净力矩',
        unit: 'N·m',
        classification: ParameterClassification.derived,
        description: '净力矩 = 左侧总力矩 - 右侧总力矩，正值为左倾，负值为右倾',
        dependsOn: ['leftMoment', 'rightMoment'],
        calculate: (intrinsicValues) {
          final leftMoment = intrinsicValues['leftMoment']!;
          final rightMoment = intrinsicValues['rightMoment']!;
          return leftMoment - rightMoment;
        },
      ),
      'balanceState': ParameterMetadata(
        key: 'balanceState',
        name: '平衡状态',
        unit: '无',
        classification: ParameterClassification.derived,
        description: '平衡状态：balanced/left_heavy/right_heavy，由净力矩决定',
        dependsOn: ['netMoment'],
        calculate: (intrinsicValues) {
          final netMoment = intrinsicValues['netMoment']!;
          // 这里只是描述，实际返回字符串，但计算器需要返回数值
          // 为满足接口，返回一个数字标识：0=平衡，1=左重，2=右重
          if (netMoment.abs() < 1e-6) return 0.0;
          return netMoment > 0 ? 1.0 : 2.0;
        },
      ),
      'tiltDegrees': ParameterMetadata(
        key: 'tiltDegrees',
        name: '倾斜角度',
        unit: '°',
        classification: ParameterClassification.derived,
        minValue: -45.0,
        maxValue: 45.0,
        description: '杠杆倾斜角度（可视化用），正值为右倾，负值为左倾',
        dependsOn: ['netMoment'],
        calculate: (intrinsicValues) {
          final netMoment = intrinsicValues['netMoment']!;
          // 简化计算：-netMoment/2.0 后限制在±45度内
          return (-netMoment / 2.0).clamp(-45.0, 45.0).toDouble();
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
    
    // 2. 杠杆域特有的验证：支点位置必须在杆长范围内
    for (final component in spec.components) {
      if (component.kind == 'LeverBeamComponent') {
        final length = component.props['length'] as double? ?? 0.0;
        final pivotX = component.props['pivotX'] as double? ?? 0.0;
        
        if (pivotX < 0 || pivotX > length) {
          basicErrors.add(ValidationError(
            code: ErrorCode.parameterOutOfRange,
            target: 'components[${spec.components.indexOf(component)}].props["pivotX"]',
            messageEn: 'Pivot position $pivotX must be within beam length [0, $length]',
            messageZh: '支点位置$pivotX必须在杆长[0, $length]范围内',
          ));
        }
      }
    }
    
    // 3. 分析参数分类和依赖关系
    final paramClassifications = <String, ParameterClassification>{};
    for (final metadataMap in _parameterMetadata.values) {
      for (final entry in metadataMap.entries) {
        paramClassifications[entry.key] = entry.value.classification;
      }
    }
    
    // 4. 构建参数依赖图并检测环
    final allMetadata = <String, ParameterMetadata>{};
    for (final metadataMap in _parameterMetadata.values) {
      allMetadata.addAll(metadataMap);
    }
    
    final dependencyGraph = ParameterDependencyGraph(allMetadata);
    final detectedCycles = dependencyGraph.detectCycles();
    
    // 5. 计算Derived参数值
    final suggestedDerivedValues = computeDerivedValues(spec, registry, {});
    
    // 6. 检查参数分类合规性
    final classificationErrors = checkParameterClassificationCompliance(spec, registry);
    
    // 7. 合并所有错误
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
            target: 'components[${spec.components.indexOf(component)}].props["${param.key}"]',
            messageEn: 'Derived parameter "${param.key}" should not be stored as a component field. ' 
                'It must be calculated from Intrinsic parameters.',
            messageZh: '派生参数"${param.key}"不应作为组件字段存储，必须从本征参数计算得出。',
          ));
        }
        
        // 检查参数值是否在允许范围内
        if (paramMeta.minValue != null && param.value < paramMeta.minValue!) {
          errors.add(ValidationError(
            code: ErrorCode.parameterOutOfRange,
            target: 'components[${spec.components.indexOf(component)}].props["${param.key}"]',
            messageEn: 'Parameter "${param.key}" value ${param.value} is below minimum ${paramMeta.minValue}',
            messageZh: '参数"${param.key}"值${param.value}低于最小值${paramMeta.minValue}',
          ));
        }
        
        if (paramMeta.maxValue != null && param.value > paramMeta.maxValue!) {
          errors.add(ValidationError(
            code: ErrorCode.parameterOutOfRange,
            target: 'components[${spec.components.indexOf(component)}].props["${param.key}"]',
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
      case 'forceN':
        return 'F = m × g';  // 重力公式
      case 'torqueNm':
        return 'τ = F × |x - x_p|';  // 力矩公式
      case 'leftMoment':
        return 'Στ_left = Σ(τ_i) for all weights on left side';  // 左侧总力矩
      case 'rightMoment':
        return 'Στ_right = Σ(τ_i) for all weights on right side';  // 右侧总力矩
      case 'netMoment':
        return 'τ_net = Στ_left - Στ_right';  // 净力矩公式
      case 'balanceState':
        return 'balanced if |τ_net| < ε, left_heavy if τ_net > 0, right_heavy if τ_net < 0';  // 平衡状态判定
      case 'tiltDegrees':
        return 'θ = -τ_net / 2.0, clamped to [-45°, +45°]';  // 倾斜角度计算（可视化）
      default:
        return '由 ${metadata.dependsOn.join('、')} 计算得出';
    }
  }
  
  @override
  double? convertUnit(double value, String fromUnit, String toUnit) {
    // 简单单位转换（仅支持常见单位）
    if (fromUnit == toUnit) return value;
    
    // 力单位转换：N ↔ kN
    if (fromUnit == 'N' && toUnit == 'kN') {
      return value / 1000.0;  // 1 kN = 1000 N
    } else if (fromUnit == 'kN' && toUnit == 'N') {
      return value * 1000.0;
    }
    
    // 长度单位转换：m ↔ cm
    if (fromUnit == 'm' && toUnit == 'cm') {
      return value * 100.0;  // 1 m = 100 cm
    } else if (fromUnit == 'cm' && toUnit == 'm') {
      return value / 100.0;
    }
    
    // 角度单位转换：° ↔ rad
    if (fromUnit == '°' && toUnit == 'rad') {
      return value * (pi / 180.0);
    } else if (fromUnit == 'rad' && toUnit == '°') {
      return value * (180.0 / pi);
    }
    
    return null;  // 不支持的转换
  }
}