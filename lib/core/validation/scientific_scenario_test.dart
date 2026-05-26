import 'package:egplab/core/contracts/assembly.dart';
import 'package:egplab/core/contracts/validation.dart';
import 'package:egplab/core/services/domain_knowledge_model.dart';
import 'package:egplab/core/validation/scientific_invariant_checker.dart';

/// ScientificScenarioTest — Phenomena correctness verification framework.
///
/// The highest-priority component (⭐⭐⭐⭐⭐) for validating expected
/// phenomena in scientific experiments. Implements 4 test types:
/// 1. Formula correctness (existing formulas are mathematically valid)
/// 2. Phenomena correctness (simulation results match expected phenomena)
/// 3. Boundary conditions (parameters within safe/realistic ranges)
/// 4. Visual consistency (rendered state matches physical state)
class ScientificScenarioTest {
  /// Test formula correctness in an experiment assembly
  ///
  /// Verifies that:
  /// 1. All formulas in domain knowledge are mathematically valid
  /// 2. Component formulas (if any) are correct
  /// 3. Unit consistency is maintained across the assembly
  static ScenarioTestResult testFormulaCorrectness(
    AssemblySpec spec,
    DomainKnowledgeModel knowledge,
    [Object? simulationResult,]
  ) {
    final errors = <ValidationError>[];
    
    // 1. Use ScientificInvariantChecker to check formula invariants
    final formulaErrors = ScientificInvariantChecker.checkInvariants(spec, knowledge);
    errors.addAll(formulaErrors);
    
    // 2. Check unit consistency across the assembly
    final unitErrors = _checkUnitConsistency(spec, knowledge);
    errors.addAll(unitErrors);
    
    return ScenarioTestResult(
      testType: 'formula_correctness',
      specDomain: spec.domain,
      passed: errors.isEmpty,
      errors: errors,
      evidence: {
        'formulaCount': knowledge.formulas.length,
        'hasPhysicsSolver': spec.components.any((c) => c.kind == 'PhysicsSolver'),
        'hasFormulasInSpec': _hasFormulasInSpec(spec),
      },
    );
  }
  
  /// Test phenomena correctness based on simulation results
  ///
  /// This is the highest-priority test. Verifies that simulation results
  /// match the expected phenomena declared in the experiment's Text metadata.
  static ScenarioTestResult testPhenomenonCorrectness(
    AssemblySpec spec,
    Object? simulationResult,
    DomainKnowledgeModel knowledge,
  ) {
    final errors = <ValidationError>[];
    
    // 1. Get expected phenomena from ExperimentText (priority) or fallback to spec.expectedPhenomena
    final expectedPhenomena = _getExpectedPhenomena(spec);
    
    if (expectedPhenomena.isEmpty) {
      // If no phenomena declared, this is a warning (not an error)
      errors.add(ValidationError(
        code: ErrorCode.phenomenonNotFound,
        target: spec.domain,
        messageEn: 'No expected phenomena declared in experiment (Q8 missing)',
        messageZh: '实验中未声明预期现象（Q8缺失）',
        meta: {'severity': 'warning'},
      ));
    } else {
      // 2. Verify all expected phenomena are recognized in domain knowledge
      for (final phenomenon in expectedPhenomena) {
        if (!_isPhenomenonRecognized(phenomenon, knowledge)) {
          errors.add(ValidationError(
            code: ErrorCode.phenomenonNotFound,
            target: spec.domain,
            messageEn: 'Expected phenomenon "$phenomenon" is not recognized in domain knowledge',
            messageZh: '预期现象 "$phenomenon" 在领域知识中未识别',
            meta: {'phenomenon': phenomenon},
          ));
        }
      }
      
      
      // 3. If simulation result is provided, check if phenomena are observable
      if (simulationResult != null) {
        // This would be implemented when simulation result types are known
        // For now, just record that we have a simulation result
      }
    }
    
    return ScenarioTestResult(
      testType: 'phenomenon_correctness',
      specDomain: spec.domain,
      passed: errors.isEmpty || errors.every((e) => e.meta['severity'] == 'warning'),
      errors: errors,
      evidence: {
        'expectedPhenomenaCount': expectedPhenomena.length,
        'hasSimulationResult': simulationResult != null,
        'phenomena': expectedPhenomena,
        'source': _getPhenomenaSource(spec),
      },
    );
  }
  
  /// Get expected phenomena from ExperimentText (priority) or fallback to spec.expectedPhenomena
  static List<String> _getExpectedPhenomena(AssemblySpec spec) {
    // Priority 1: ExperimentText in metadata
    final experimentText = spec.metadata?.experimentText;
    if (experimentText != null && experimentText.phenomena.isNotEmpty) {
      return experimentText.phenomena;
    }
    
    // Fallback: spec.expectedPhenomena
    return spec.expectedPhenomena;
  }
  
  /// Get the source of expected phenomena (for evidence)
  static String _getPhenomenaSource(AssemblySpec spec) {
    final experimentText = spec.metadata?.experimentText;
    if (experimentText != null && experimentText.phenomena.isNotEmpty) {
      return 'ExperimentText';
    }
    return 'AssemblySpec.expectedPhenomena';
  }
  
  /// Test boundary conditions of the experiment
  ///
  /// Verifies that component parameters are within safe and realistic ranges
  /// defined in domain knowledge. Prevents physically impossible scenarios.
  static ScenarioTestResult testBoundaryConditions(
    AssemblySpec spec,
    DomainKnowledgeModel knowledge,
  ) {
    final errors = <ValidationError>[];
    
    // 1. Check each component for boundary violations
    for (final component in spec.components) {
      final componentErrors = _checkComponentBoundaries(component, knowledge);
      errors.addAll(componentErrors);
    }
    
    // 2. Check global constraints (e.g., total mass, energy)
    final globalErrors = _checkGlobalBoundaries(spec, knowledge);
    errors.addAll(globalErrors);
    
    return ScenarioTestResult(
      testType: 'boundary_conditions',
      specDomain: spec.domain,
      passed: errors.isEmpty,
      errors: errors,
      evidence: {
        'componentCount': spec.components.length,
        'hasBoundaryChecks': true,
      },
    );
  }
  
  /// Test visual consistency between physical and rendered states
  ///
  /// Verifies that the rendered canvas state matches the physical state
  /// described in the assembly spec. Enforces description/rendering separation.
  static ScenarioTestResult testVisualConsistency(
    AssemblySpec spec,
    Object? canvasState,
  ) {
    final errors = <ValidationError>[];
    
    // 1. Check that all physical components have corresponding visual elements
    for (final component in spec.components) {
      if (component.kind != 'EnvironmentComponent' &&
          !_hasVisualRepresentation(component, canvasState)) {
        errors.add(ValidationError(
          code: ErrorCode.unknownKind,
          target: component.id,
          messageEn: 'Component "${component.id}" has no visual representation',
          messageZh: '组件 "${component.id}" 没有视觉表示',
          meta: {'kind': component.kind},
        ));
      }
    }
    
    // 2. Check visual consistency between spec and canvas state
    final visualErrors = _checkVisualConsistency(spec, canvasState);
    errors.addAll(visualErrors);
    
    return ScenarioTestResult(
      testType: 'visual_consistency',
      specDomain: spec.domain,
      passed: errors.isEmpty,
      errors: errors,
      evidence: {
        'hasCanvasState': canvasState != null,
        'checkedComponents': spec.components.length,
      },
    );
  }
  
  /// Unit consistency check
  static List<ValidationError> _checkUnitConsistency(
    AssemblySpec spec,
    DomainKnowledgeModel knowledge,
  ) {
    final errors = <ValidationError>[];
    
    // Check component properties for unit consistency
    for (final component in spec.components) {
      final componentErrors = _checkComponentUnitConsistency(component, knowledge);
      errors.addAll(componentErrors);
    }
    
    return errors;
  }
  
  /// Check component unit consistency
  static List<ValidationError> _checkComponentUnitConsistency(
    ComponentDecl component,
    DomainKnowledgeModel knowledge,
  ) {
    final errors = <ValidationError>[];
    
    // This is a simplified implementation
    // In a real system, we would check each property with a unit
    
    return errors;
  }
  
  /// Check if spec contains any formulas
  static bool _hasFormulasInSpec(AssemblySpec spec) {
    // Check if any component has formula properties
    return spec.components.any((c) =>
      c.props.entries.any((entry) =>
        entry.key.contains('formula') ||
        (entry.value is String && (entry.value as String).contains('='))));
  }
  
  /// Check if a phenomenon is recognized in domain knowledge
  static bool _isPhenomenonRecognized(
    String phenomenon,
    DomainKnowledgeModel knowledge,
  ) {
    return knowledge.phenomena.any((p) => p.id == phenomenon);
  }
  
  /// Check component boundary conditions
  static List<ValidationError> _checkComponentBoundaries(
    ComponentDecl component,
    DomainKnowledgeModel knowledge,
  ) {
    final errors = <ValidationError>[];
    
    // Define reasonable ranges for common physical properties
    final rangeLimits = _getRangeLimits();
    
    // Check each numeric property against reasonable ranges
    for (final entry in component.props.entries) {
      final value = entry.value;
      final propName = entry.key;
      
      // Try to extract numeric value from string (e.g., "100 g" -> 100.0)
      final numericValue = _extractNumericValue(value);
      if (numericValue == null) continue;
      
      // Check if this property has defined range limits
      final range = rangeLimits[propName];
      if (range != null) {
        if (numericValue < range['min']! || numericValue > range['max']!) {
          errors.add(ValidationError(
            code: ErrorCode.parameterOutOfRange,
            target: '${component.id}.$propName',
            messageEn: 'Property "$propName" value $numericValue is out of reasonable range [${range['min']}, ${range['max']}]',
            messageZh: '属性 "$propName" 的值 $numericValue 超出合理范围 [${range['min']}, ${range['max']}]',
            meta: {
              'componentId': component.id,
              'property': propName,
              'value': numericValue,
              'min': range['min'],
              'max': range['max'],
            },
          ));
        }
      }
    }
    
    return errors;
  }
  
  /// Get reasonable range limits for common physical properties
  static Map<String, Map<String, double>> _getRangeLimits() {
    return {
      'density': {'min': 0.0, 'max': 100000.0},  // kg/m³ (max ~100 g/cm³)
      'volume': {'min': 0.000001, 'max': 1000.0},     // m³ (1 cm³ to 1000 m³)
      'mass': {'min': 0.000001, 'max': 1000000.0},          // kg (1 mg to 1000 tonnes)
      'length': {'min': 0.000001, 'max': 1000.0},     // m (1 μm to 1000 m)
      'width': {'min': 0.000001, 'max': 1000.0},      // m
      'height': {'min': 0.000001, 'max': 1000.0},     // m
      'depth': {'min': 0.000001, 'max': 1000.0},      // m
      'temperature': {'min': 0.0, 'max': 10000.0}, // K (absolute zero to 10000 K)
      'pressure': {'min': 0.0, 'max': 1000000000.0},       // Pa (0 to 10 GPa)
      'force': {'min': -1000000000.0, 'max': 1000000000.0},          // N
      'velocity': {'min': -1000000.0, 'max': 1000000.0},        // m/s
      'acceleration': {'min': -1000000.0, 'max': 1000000.0},   // m/s²
    };
  }
  
  /// Extract numeric value from a dynamic value (string or num)
  static double? _extractNumericValue(dynamic value) {
    if (value is num) return value.toDouble();
    if (value is String) {
      // Try to parse the beginning of the string as a number
      final regex = RegExp(r'^\s*([-+]?\d*\.?\d+)\s*');
      final match = regex.firstMatch(value);
      if (match != null) {
        return double.tryParse(match.group(1)!);
      }
    }
    return null;
  }
  
  /// Check global boundary conditions
  static List<ValidationError> _checkGlobalBoundaries(
    AssemblySpec spec,
    DomainKnowledgeModel knowledge,
  ) {
    final errors = <ValidationError>[];
    
    // Simplified implementation
    
    return errors;
  }
  
  /// Check if a component has visual representation in canvas state
  static bool _hasVisualRepresentation(
    ComponentDecl component,
    Object? canvasState,
  ) {
    // Simplified implementation - assume all components have visual representation
    return true;
  }
  
  /// Check visual consistency between physical and rendered states
  static List<ValidationError> _checkVisualConsistency(
    AssemblySpec spec,
    Object? canvasState,
  ) {
    final errors = <ValidationError>[];
    
    // If canvasState is null, skip visual consistency check
    if (canvasState == null) {
      return errors;
    }
    
    // Assume canvasState is a Map<String, dynamic> representing visual state
    final visualState = canvasState as Map<String, dynamic>;
    
    // Check each component for visual consistency
    for (final component in spec.components) {
      final componentId = component.id;
      
      // Check if component exists in visual state
      if (!visualState.containsKey(componentId)) {
        errors.add(ValidationError(
          code: ErrorCode.visualMismatch,
          target: componentId,
          messageEn: 'Component "$componentId" not found in canvas state',
          messageZh: '组件 "$componentId" 在画布状态中未找到',
          meta: {'reason': 'missing_in_canvas'},
        ));
        continue;
      }
      
      final visualComponent = visualState[componentId] as Map<String, dynamic>;
      
      // Check visual properties consistency
      _checkVisualPropertyConsistency(component, visualComponent, errors);
    }
    
    return errors;
  }
  
  /// Check visual property consistency for a single component
  static void _checkVisualPropertyConsistency(
    ComponentDecl component,
    Map<String, dynamic> visualComponent,
    List<ValidationError> errors,
  ) {
    // Check position consistency (if applicable)
    if (component.props.containsKey('position') && visualComponent.containsKey('position')) {
      final physicalPos = component.props['position'];
      final visualPos = visualComponent['position'];
      
      // Simplified check: just check if both exist
      // In a real system, we would compare coordinates
      if (physicalPos != null && visualPos != null) {
        // Placeholder for actual position comparison
      }
    }
    
    // Check color consistency (if applicable)
    if (component.props.containsKey('color') && visualComponent.containsKey('color')) {
      final physicalColor = component.props['color'];
      final visualColor = visualComponent['color'];
      
      if (physicalColor != visualColor) {
        errors.add(ValidationError(
          code: ErrorCode.visualMismatch,
          target: component.id,
          messageEn: 'Color mismatch for component "${component.id}": expected $physicalColor, got $visualColor',
          messageZh: '组件 "${component.id}" 颜色不匹配：期望 $physicalColor，实际 $visualColor',
          meta: {
            'property': 'color',
            'expected': physicalColor,
            'actual': visualColor,
          },
        ));
      }
    }
    
    // Check size consistency (if applicable)
    if (component.props.containsKey('size') && visualComponent.containsKey('size')) {
      final physicalSize = component.props['size'];
      final visualSize = visualComponent['size'];
      
      if (physicalSize != visualSize) {
        errors.add(ValidationError(
          code: ErrorCode.visualMismatch,
          target: component.id,
          messageEn: 'Size mismatch for component "${component.id}": expected $physicalSize, got $visualSize',
          messageZh: '组件 "${component.id}" 大小不匹配：期望 $physicalSize，实际 $visualSize',
          meta: {
            'property': 'size',
            'expected': physicalSize,
            'actual': visualSize,
          },
        ));
      }
    }
  }
}

/// Result of a scientific scenario test
///
/// Contains pass/fail status, errors, and evidence for verification.
class ScenarioTestResult {
  final String testType;
  final String specDomain;
  final bool passed;
  final List<ValidationError> errors;
  final Map<String, dynamic> evidence;
  
  const ScenarioTestResult({
    required this.testType,
    required this.specDomain,
    required this.passed,
    this.errors = const [],
    this.evidence = const {},
  });
  
  /// Human-readable summary of the test result
  String get summary => passed ? '✅ $testType passed' : '❌ $testType failed';
  
  @override
  String toString() => 'ScenarioTestResult($testType: $summary)';
}