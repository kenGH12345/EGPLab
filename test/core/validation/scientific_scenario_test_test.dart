import 'package:egplab/core/contracts/assembly.dart';
import 'package:egplab/core/contracts/validation.dart';
import 'package:egplab/core/services/domain_knowledge_model.dart';
import 'package:egplab/core/services/spec_metadata.dart';
import 'package:egplab/core/validation/scientific_scenario_test.dart';
import 'package:egplab/core/validation/text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ScientificScenarioTest', () {
    test('testFormulaCorrectness returns valid result for empty spec', () {
      final spec = AssemblySpec(
        domain: 'physics',
        components: [],
        connections: [],
        expectedPhenomena: [],
      );
      
      final knowledge = DomainKnowledgeModel(
        domain: 'physics',
        version: '1.0.0',
        formulas: [],
        constants: [],
        parameters: [],
        gates: [],
        antiPatterns: [],
        verifiedSources: [],
        limitations: [],
        phenomena: [],
        invariants: [],
        solverProfiles: [],
        materialProperties: [],
      );
      
      final result = ScientificScenarioTest.testFormulaCorrectness(spec, knowledge);
      
      expect(result.testType, equals('formula_correctness'));
      expect(result.passed, isTrue);
      expect(result.errors, isEmpty);
      expect(result.evidence['formulaCount'], equals(0));
    });
    
    test('testPhenomenonCorrectness returns warning for missing phenomena', () {
      final spec = AssemblySpec(
        domain: 'physics',
        components: [],
        connections: [],
        expectedPhenomena: [],
      );
      
      final knowledge = DomainKnowledgeModel(
        domain: 'physics',
        version: '1.0.0',
        formulas: [],
        constants: [],
        parameters: [],
        gates: [],
        antiPatterns: [],
        verifiedSources: [],
        limitations: [],
        phenomena: [
          Phenomenon(
            id: 'PH-B1',
            when: 'When buoyancy > weight',
            expectBehavior: 'Object floats on the surface',
            expectBehaviorZh: '物体漂浮在水面',
            expectVisual: 'Object appears above water surface',
            expectVisualZh: '物体出现在水面以上',
            expectTiming: 'Immediate',
            expectException: '',
            severity: 'normal',
            sourceRef: 'physics.json',
          ),
        ],
        invariants: [],
        solverProfiles: [],
        materialProperties: [],
      );
      
      final result = ScientificScenarioTest.testPhenomenonCorrectness(spec, null, knowledge);
      
      expect(result.testType, equals('phenomenon_correctness'));
      expect(result.passed, isTrue); // Warning only, not error
      expect(result.errors, hasLength(1));
      expect(result.errors[0].code, equals(ErrorCode.phenomenonNotFound));
      expect(result.evidence['expectedPhenomenaCount'], equals(0));
    });
    
    test('testPhenomenonCorrectness validates recognized phenomena', () {
      final spec = AssemblySpec(
        domain: 'physics',
        components: [],
        connections: [],
        expectedPhenomena: ['PH-B1', 'PH-B2'],
      );
      
      final knowledge = DomainKnowledgeModel(
        domain: 'physics',
        version: '1.0.0',
        formulas: [],
        constants: [],
        parameters: [],
        gates: [],
        antiPatterns: [],
        verifiedSources: [],
        limitations: [],
        phenomena: [
          Phenomenon(
            id: 'PH-B1',
            when: 'When buoyancy > weight',
            expectBehavior: 'Object floats on the surface',
            expectBehaviorZh: '物体漂浮在水面',
            expectVisual: 'Object appears above water surface',
            expectVisualZh: '物体出现在水面以上',
            expectTiming: 'Immediate',
            expectException: '',
            severity: 'normal',
            sourceRef: 'physics.json',
          ),
          Phenomenon(
            id: 'PH-B2',
            when: 'When weight > buoyancy',
            expectBehavior: 'Object sinks to the bottom',
            expectBehaviorZh: '物体沉到底部',
            expectVisual: 'Object appears below water surface',
            expectVisualZh: '物体出现在水面以下',
            expectTiming: 'Immediate',
            expectException: '',
            severity: 'normal',
            sourceRef: 'physics.json',
          ),
        ],
        invariants: [],
        solverProfiles: [],
        materialProperties: [],
      );
      
      final result = ScientificScenarioTest.testPhenomenonCorrectness(spec, null, knowledge);
      
      expect(result.testType, equals('phenomenon_correctness'));
      expect(result.passed, isTrue);
      expect(result.errors, isEmpty);
      expect(result.evidence['expectedPhenomenaCount'], equals(2));
    });
    
    test('testPhenomenonCorrectness detects unknown phenomena', () {
      final spec = AssemblySpec(
        domain: 'physics',
        components: [],
        connections: [],
        expectedPhenomena: ['PH-B1', 'UNKNOWN-PH'],
      );
      
      final knowledge = DomainKnowledgeModel(
        domain: 'physics',
        version: '1.0.0',
        formulas: [],
        constants: [],
        parameters: [],
        gates: [],
        antiPatterns: [],
        verifiedSources: [],
        limitations: [],
        phenomena: [
          Phenomenon(
            id: 'PH-B1',
            when: 'When buoyancy > weight',
            expectBehavior: 'Object floats on the surface',
            expectBehaviorZh: '物体漂浮在水面',
            expectVisual: 'Object appears above water surface',
            expectVisualZh: '物体出现在水面以上',
            expectTiming: 'Immediate',
            expectException: '',
            severity: 'normal',
            sourceRef: 'physics.json',
          ),
        ],
        invariants: [],
        solverProfiles: [],
        materialProperties: [],
      );
      
      final result = ScientificScenarioTest.testPhenomenonCorrectness(spec, null, knowledge);
      
      expect(result.testType, equals('phenomenon_correctness'));
      expect(result.passed, isFalse);
      expect(result.errors, hasLength(1));
      expect(result.errors[0].code, equals(ErrorCode.phenomenonNotFound));
      expect(result.evidence['expectedPhenomenaCount'], equals(2));
    });
    
    test('testBoundaryConditions returns valid result for empty spec', () {
      final spec = AssemblySpec(
        domain: 'physics',
        components: [],
        connections: [],
        expectedPhenomena: [],
      );
      
      final knowledge = DomainKnowledgeModel(
        domain: 'physics',
        version: '1.0.0',
        formulas: [],
        constants: [],
        parameters: [],
        gates: [],
        antiPatterns: [],
        verifiedSources: [],
        limitations: [],
        phenomena: [],
        invariants: [],
        solverProfiles: [],
        materialProperties: [],
      );
      
      final result = ScientificScenarioTest.testBoundaryConditions(spec, knowledge);
      
      expect(result.testType, equals('boundary_conditions'));
      expect(result.passed, isTrue);
      expect(result.errors, isEmpty);
    });
    
    test('testBoundaryConditions detects out-of-range values', () {
      final spec = AssemblySpec(
        domain: 'physics',
        components: [
          ComponentDecl(
            id: 'obj-1',
            kind: 'SolidSphere',
            props: {
              'density': '-100',  // Negative density - out of range
            },
          ),
        ],
        connections: [],
        expectedPhenomena: [],
      );
      
      final knowledge = DomainKnowledgeModel(
        domain: 'physics',
        version: '1.0.0',
        formulas: [],
        constants: [],
        parameters: [],
        gates: [],
        antiPatterns: [],
        verifiedSources: [],
        limitations: [],
        phenomena: [],
        invariants: [],
        solverProfiles: [],
        materialProperties: [],
      );
      
      final result = ScientificScenarioTest.testBoundaryConditions(spec, knowledge);
      
      expect(result.testType, equals('boundary_conditions'));
      expect(result.passed, isFalse);
      expect(result.errors, isNotEmpty);
      expect(
        result.errors.any((e) => e.code == ErrorCode.parameterOutOfRange),
        isTrue,
      );
    });
    
    test('testVisualConsistency returns valid result for empty spec', () {
      final spec = AssemblySpec(
        domain: 'physics',
        components: [],
        connections: [],
        expectedPhenomena: [],
      );
      
      final result = ScientificScenarioTest.testVisualConsistency(spec, null);
      
      expect(result.testType, equals('visual_consistency'));
      expect(result.passed, isTrue);
      expect(result.errors, isEmpty);
      expect(result.evidence['hasCanvasState'], isFalse);
    });
    
    test('testVisualConsistency detects missing components in canvas', () {
      final spec = AssemblySpec(
        domain: 'physics',
        components: [
          ComponentDecl(
            id: 'obj-1',
            kind: 'SolidSphere',
            props: {},
          ),
        ],
        connections: [],
        expectedPhenomena: [],
      );
      
      // Canvas state is empty - component not found
      final canvasState = <String, dynamic>{};
      
      final result = ScientificScenarioTest.testVisualConsistency(spec, canvasState);
      
      expect(result.testType, equals('visual_consistency'));
      expect(result.passed, isFalse);
      expect(result.errors, isNotEmpty);
      expect(
        result.errors.any((e) => e.code == ErrorCode.visualMismatch),
        isTrue,
      );
    });
    
    test('testVisualConsistency detects color mismatch', () {
      final spec = AssemblySpec(
        domain: 'physics',
        components: [
          ComponentDecl(
            id: 'obj-1',
            kind: 'SolidSphere',
            props: {
              'color': 'red',
            },
          ),
        ],
        connections: [],
        expectedPhenomena: [],
      );
      
      // Canvas state has different color
      final canvasState = {
        'obj-1': {
          'color': 'blue',  // Mismatch!
        },
      };
      
      final result = ScientificScenarioTest.testVisualConsistency(spec, canvasState);
      
      expect(result.testType, equals('visual_consistency'));
      expect(result.passed, isFalse);
      expect(result.errors, isNotEmpty);
      expect(
        result.errors.any((e) => e.code == ErrorCode.visualMismatch),
        isTrue,
      );
    });
  });
}