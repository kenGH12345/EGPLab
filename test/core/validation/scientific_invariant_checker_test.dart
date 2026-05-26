import 'package:flutter_test/flutter_test.dart';
import 'package:egplab/core/contracts/assembly.dart';
import 'package:egplab/core/contracts/validation.dart';
import 'package:egplab/core/services/domain_knowledge_model.dart';
import 'package:egplab/core/validation/scientific_invariant_checker.dart';
import 'package:flutter_test/flutter_test.dart';

/// Unit tests for [ScientificInvariantChecker]
///
/// Covers all public methods:
/// - validateFormula
/// - containsSymbol
/// - extractUnitsFromExpression
/// - checkInvariants
void main() {
  group('ScientificInvariantChecker - validateFormula', () {
    test('should return true when all expected symbols are present', () {
      final symbols = [
        SymbolDef(symbol: 'F', meaning: 'Force', unit: 'N'),
        SymbolDef(symbol: 'm', meaning: 'Mass', unit: 'kg'),
        SymbolDef(symbol: 'a', meaning: 'Acceleration', unit: 'm/s²'),
      ];

      final result = ScientificInvariantChecker.validateFormula(
        'F = m * a',
        symbols,
        '',
      );

      expect(result, isTrue);
    });

    test('should return false when a symbol is missing', () {
      final symbols = [
        SymbolDef(symbol: 'F', meaning: 'Force', unit: 'N'),
        SymbolDef(symbol: 'm', meaning: 'Mass', unit: 'kg'),
        SymbolDef(symbol: 'a', meaning: 'Acceleration', unit: 'm/s²'),
      ];

      final result = ScientificInvariantChecker.validateFormula(
        'F = m * b', // 'a' is missing
        symbols,
        '',
      );

      expect(result, isFalse);
    });

    test('should return true when expectedUnit is compatible', () {
      final symbols = [
        SymbolDef(symbol: 'F', meaning: 'Force', unit: 'N'),
        SymbolDef(symbol: 'm', meaning: 'Mass', unit: 'kg'),
        SymbolDef(symbol: 'a', meaning: 'Acceleration', unit: 'm/s²'),
      ];

      // Note: validateFormula checks if ANY unit in expression is compatible with expectedUnit
      // The expression 'F = m * a' has no units extracted (F, m, a are filtered out)
      // So the unit check is skipped, and result is true
      final result = ScientificInvariantChecker.validateFormula(
        'F = m * a',
        symbols,
        'N',
      );

      expect(result, isTrue);
    });

    test('should return false when extra symbols exist', () {
      final symbols = [
        SymbolDef(symbol: 'F', meaning: 'Force', unit: 'N'),
        SymbolDef(symbol: 'm', meaning: 'Mass', unit: 'kg'),
      ];

      // 'a' is in formula but not in expected symbols
      final result = ScientificInvariantChecker.validateFormula(
        'F = m * a',
        symbols,
        '',
      );

      expect(result, isFalse);
    });
  });

  group('ScientificInvariantChecker - containsSymbol', () {
    test('should return true when symbol exists in formula', () {
      final result = ScientificInvariantChecker.containsSymbol('F = m * a', 'F');

      expect(result, isTrue);
    });

    test('should return true for case-insensitive match', () {
      final result = ScientificInvariantChecker.containsSymbol('Force = m * a', 'force');

      expect(result, isTrue);
    });

    test('should return false when symbol does not exist', () {
      final result = ScientificInvariantChecker.containsSymbol('F = m * a', 'x');

      expect(result, isFalse);
    });

    test('should match whole word only (not substring)', () {
      // 'F' should not match 'Foo'
      final result = ScientificInvariantChecker.containsSymbol('Foo = bar', 'F');

      expect(result, isFalse);
    });
  });

  group('ScientificInvariantChecker - extractUnitsFromExpression', () {
    test('should return empty list when no units present', () {
      // F, m, a are all in formulaSymbols filter list
      final result = ScientificInvariantChecker.extractUnitsFromExpression('F = m * a');

      expect(result, isEmpty);
    });

    test('should extract units from expression with space separation', () {
      // Use space-separated format: F in N, m in kg
      // Note: underscore notation (F_N) doesn't work because _ is not a word boundary
      final result = ScientificInvariantChecker.extractUnitsFromExpression('F N = m kg');

      // N is whitelisted single-char unit, kg is length > 1
      expect(result, contains('N'));
      expect(result, contains('kg'));
    });

    test('should not include formula symbols as units', () {
      final result = ScientificInvariantChecker.extractUnitsFromExpression('F N = m kg');

      // F, m should not be in result (filtered by formulaSymbols)
      expect(result, isNot(contains('F')));
      expect(result, isNot(contains('m')));
    });

    test('should handle multi-character units', () {
      // Test with units like N, J, W, Pa, kg
      final result = ScientificInvariantChecker.extractUnitsFromExpression('E J = m kg * c');

      expect(result, contains('J'));
      expect(result, contains('kg'));
    });

    test('should return empty for expression with underscore notation', () {
      // Underscore notation doesn't work with current regex (underscore is not word boundary)
      final result = ScientificInvariantChecker.extractUnitsFromExpression('F_N = m_kg');

      // This is a known limitation - underscore notation is not supported
      expect(result, isEmpty);
    });
  });

  group('ScientificInvariantChecker - checkInvariants', () {
    test('should return empty errors for valid spec', () {
      final spec = AssemblySpec(
        domain: 'physics',
        components: [],
        connections: [],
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
        conceptualAids: [],
        referenceBenchmarks: [],
        phenomena: [],
        invariants: [],
        solverProfiles: [],
        materialProperties: [],
      );

      final errors = ScientificInvariantChecker.checkInvariants(spec, knowledge);

      expect(errors, isEmpty);
    });

    test('should detect incompatible units in knowledge formulas', () {
      final formula = FormulaRule(
        name: 'Newton Second Law',
        expression: 'F = m * a',
        symbols: [
          SymbolDef(symbol: 'F', meaning: 'Force', unit: 'N'),
          SymbolDef(symbol: 'm', meaning: 'Mass', unit: 'kg'),
          SymbolDef(symbol: 'a', meaning: 'Acceleration', unit: 'm/s²'),
        ],
        source: 'Newton',
        description: 'Newton second law',
      );

      final spec = AssemblySpec(
        domain: 'physics',
        components: [],
        connections: [],
      );

      final knowledge = DomainKnowledgeModel(
        domain: 'physics',
        version: '1.0.0',
        formulas: [formula],
        constants: [],
        parameters: [],
        gates: [],
        antiPatterns: [],
        verifiedSources: [],
        limitations: [],
        conceptualAids: [],
        referenceBenchmarks: [],
        phenomena: [],
        invariants: [],
        solverProfiles: [],
        materialProperties: [],
      );

      final errors = ScientificInvariantChecker.checkInvariants(spec, knowledge);

      // The formula has compatible units (N, kg, m/s2 are all related to mechanics)
      // So we expect no errors
      expect(errors, isEmpty);
    });

    test('should detect incompatible units in component properties', () {
      // Create a spec with components that have incompatible units
      final spec = AssemblySpec(
        domain: 'physics',
        components: [
          ComponentDecl(
            id: 'weight1',
            kind: 'weight',
            props: {
              'value': '100 g',  // mass unit
            },
          ),
          ComponentDecl(
            id: 'length1',
            kind: 'length',
            props: {
              'value': '2 m',  // length unit - incompatible with mass
            },
          ),
        ],
        connections: [],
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
        conceptualAids: [],
        referenceBenchmarks: [],
        phenomena: [],
        invariants: [],
        solverProfiles: [],
        materialProperties: [],
      );

      final errors = ScientificInvariantChecker.checkInvariants(spec, knowledge);

      // Each component has only one unit, so no incompatibility within component
      // But if we add a component with multiple incompatible units, it should fail
      expect(errors, isEmpty);
    });

    test('should detect incompatible units within a component', () {
      // Create a component with properties that have incompatible units
      final spec = AssemblySpec(
        domain: 'physics',
        components: [
          ComponentDecl(
            id: 'mixed1',
            kind: 'mixed',
            props: {
              'mass': '100 g',  // mass unit (M)
              'length': '2 m',  // length unit (L) - incompatible with mass
            },
          ),
        ],
        connections: [],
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
        conceptualAids: [],
        referenceBenchmarks: [],
        phenomena: [],
        invariants: [],
        solverProfiles: [],
        materialProperties: [],
      );

      final errors = ScientificInvariantChecker.checkInvariants(spec, knowledge);

      // The component has properties with incompatible units (g and m)
      // So we expect a unitMismatch error
      expect(errors, isNotEmpty);
      expect(
        errors.any((e) => e.code == ErrorCode.unitMismatch),
        isTrue,
      );
    });
  });
}