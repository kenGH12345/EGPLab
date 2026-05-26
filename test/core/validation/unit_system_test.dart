import 'package:flutter_test/flutter_test.dart';
import 'package:egplab/core/validation/unit_system.dart';
import 'package:flutter_test/flutter_test.dart';

/// Unit tests for [UnitSystem]
///
/// Covers all public methods:
/// - areCompatible
/// - convert
/// - checkDimensionalConsistency
/// - getSIUnit
/// - getRecommendedUnit
/// - formatUnit
/// - validateFormulaUnits
void main() {
  group('UnitSystem - areCompatible', () {
    test('should return true for same dimension - length units', () {
      // m and cm are both length (L)
      final result = UnitSystem.areCompatible('m', 'cm');

      expect(result, isTrue);
    });

    test('should return true for same dimension - mass units', () {
      // kg and g are both mass (M)
      final result = UnitSystem.areCompatible('kg', 'g');

      expect(result, isTrue);
    });

    test('should return true for same dimension - time units', () {
      // s and min are both time (T)
      final result = UnitSystem.areCompatible('s', 'min');

      expect(result, isTrue);
    });

    test('should return false for different dimensions - length vs mass', () {
      // m (L) and kg (M) are different dimensions
      final result = UnitSystem.areCompatible('m', 'kg');

      expect(result, isFalse);
    });

    test('should return false for different dimensions - length vs time', () {
      // m (L) and s (T) are different dimensions
      final result = UnitSystem.areCompatible('m', 's');

      expect(result, isFalse);
    });

    test('should return true for derived units with same dimension - force', () {
      // N and dyn are both force (ML/T²)
      final result = UnitSystem.areCompatible('N', 'dyn');

      expect(result, isTrue);
    });

    test('should return true for derived units with same dimension - energy', () {
      // J and cal are both energy (ML²/T²)
      final result = UnitSystem.areCompatible('J', 'cal');

      expect(result, isTrue);
    });
  });

  group('UnitSystem - convert', () {
    test('should convert length: cm to m', () {
      // 100 cm = 1 m
      final result = UnitSystem.convert(100, 'cm', 'm');

      expect(result, isNotNull);
      expect(result!, closeTo(1.0, 0.001));
    });

    test('should convert length: m to cm', () {
      // 1 m = 100 cm
      final result = UnitSystem.convert(1, 'm', 'cm');

      expect(result, isNotNull);
      expect(result!, closeTo(100.0, 0.001));
    });

    test('should convert mass: kg to g', () {
      // 1 kg = 1000 g
      final result = UnitSystem.convert(1, 'kg', 'g');

      expect(result, isNotNull);
      expect(result!, closeTo(1000.0, 0.001));
    });

    test('should convert mass: g to kg', () {
      // 1000 g = 1 kg
      final result = UnitSystem.convert(1000, 'g', 'kg');

      expect(result, isNotNull);
      expect(result!, closeTo(1.0, 0.001));
    });

    test('should convert time: min to s', () {
      // 1 min = 60 s
      final result = UnitSystem.convert(1, 'min', 's');

      expect(result, isNotNull);
      expect(result!, closeTo(60.0, 0.001));
    });

    test('should return null for incompatible units', () {
      // m (length) and kg (mass) are incompatible
      final result = UnitSystem.convert(1, 'm', 'kg');

      expect(result, isNull);
    });

    test('should return null for unknown unit', () {
      // xyz is not a known unit
      final result = UnitSystem.convert(1, 'xyz', 'm');

      expect(result, isNull);
    });

    test('should convert force: N to dyn', () {
      // 1 N = 100,000 dyn
      final result = UnitSystem.convert(1, 'N', 'dyn');

      expect(result, isNotNull);
      expect(result!, closeTo(100000.0, 1.0));
    });
  });

  group('UnitSystem - checkDimensionalConsistency', () {
    test('should return true for consistent length terms', () {
      // m, cm, km are all length (L)
      final result = UnitSystem.checkDimensionalConsistency(['m', 'cm', 'km']);

      expect(result, isTrue);
    });

    test('should return true for consistent mass terms', () {
      // kg, g, mg are all mass (M)
      final result = UnitSystem.checkDimensionalConsistency(['kg', 'g', 'mg']);

      expect(result, isTrue);
    });

    test('should return false for inconsistent terms - length and mass', () {
      // m (L) and kg (M) are inconsistent
      final result = UnitSystem.checkDimensionalConsistency(['m', 'kg']);

      expect(result, isFalse);
    });

    test('should return false for inconsistent terms - multiple terms', () {
      // m (L), kg (M), s (T) are all inconsistent
      final result = UnitSystem.checkDimensionalConsistency(['m', 'kg', 's']);

      expect(result, isFalse);
    });

    test('should return true for empty list', () {
      final result = UnitSystem.checkDimensionalConsistency([]);

      expect(result, isTrue);
    });

    test('should return false for unknown unit', () {
      // xyz is unknown, so dimension is null
      final result = UnitSystem.checkDimensionalConsistency(['m', 'xyz']);

      expect(result, isFalse);
    });
  });

  group('UnitSystem - getSIUnit', () {
    test('should return m for length', () {
      final result = UnitSystem.getSIUnit('length');

      expect(result, 'm');
    });

    test('should return kg for mass', () {
      final result = UnitSystem.getSIUnit('mass');

      expect(result, 'kg');
    });

    test('should return s for time', () {
      final result = UnitSystem.getSIUnit('time');

      expect(result, 's');
    });

    test('should return N for force', () {
      final result = UnitSystem.getSIUnit('force');

      expect(result, 'N');
    });

    test('should return J for energy', () {
      final result = UnitSystem.getSIUnit('energy');

      expect(result, 'J');
    });

    test('should return W for power', () {
      final result = UnitSystem.getSIUnit('power');

      expect(result, 'W');
    });

    test('should return Pa for pressure', () {
      final result = UnitSystem.getSIUnit('pressure');

      expect(result, 'Pa');
    });

    test('should return V for voltage', () {
      final result = UnitSystem.getSIUnit('voltage');

      expect(result, 'V');
    });

    test('should return null for unknown quantity', () {
      final result = UnitSystem.getSIUnit('unknown');

      expect(result, isNull);
    });
  });

  group('UnitSystem - getRecommendedUnit', () {
    test('should return cm for length (school experiments)', () {
      final result = UnitSystem.getRecommendedUnit('length');

      expect(result, 'cm');
    });

    test('should return g for mass (school experiments)', () {
      final result = UnitSystem.getRecommendedUnit('mass');

      expect(result, 'g');
    });

    test('should return s for time', () {
      final result = UnitSystem.getRecommendedUnit('time');

      expect(result, 's');
    });

    test('should return N for force', () {
      final result = UnitSystem.getRecommendedUnit('force');

      expect(result, 'N');
    });

    test('should return J for energy', () {
      final result = UnitSystem.getRecommendedUnit('energy');

      expect(result, 'J');
    });

    test('should return °C for temperature (school experiments)', () {
      final result = UnitSystem.getRecommendedUnit('temperature');

      expect(result, '°C');
    });

    test('should fallback to SI unit for unknown quantity', () {
      // Unknown quantity should fallback to getSIUnit
      final result = UnitSystem.getRecommendedUnit('unknown');

      expect(result, '');
    });
  });

  group('UnitSystem - formatUnit', () {
    test('should replace * with ·', () {
      final result = UnitSystem.formatUnit('kg*m/s²');

      expect(result, 'kg·m/s²');
    });

    test('should keep / in compound units', () {
      final result = UnitSystem.formatUnit('kg·m/s²');

      expect(result, 'kg·m/s²');
    });

    test('should handle simple units', () {
      final result = UnitSystem.formatUnit('N');

      expect(result, 'N');
    });

    test('should handle compound units with /', () {
      final result = UnitSystem.formatUnit('N/m²');

      expect(result, 'N/m²');
    });
  });

  group('UnitSystem - validateFormulaUnits', () {
    test('should return true for SI units', () {
      // m and s are SI units
      final result = UnitSystem.validateFormulaUnits('v = m/s', []);

      expect(result, isTrue);
    });

    test('should return true for convertible units', () {
      // cm and s are convertible to SI
      final result = UnitSystem.validateFormulaUnits('v = cm/s', []);

      expect(result, isTrue);
    });

    test('should return false for non-convertible units', () {
      // Xyz is not a known unit (starts with uppercase, so it will be extracted)
      final result = UnitSystem.validateFormulaUnits('v = Xyz/s', []);

      expect(result, isFalse);
    });

    test('should return true for allowed non-SI units', () {
      // min is not SI but is in allowedUnits
      final result = UnitSystem.validateFormulaUnits('t = min', ['min']);

      expect(result, isTrue);
    });
  });
}