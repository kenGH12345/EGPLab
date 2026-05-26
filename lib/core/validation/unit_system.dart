/// Unit system model for dimensional analysis and unit conversions.
class UnitSystem {
  /// Base SI units mapping
  static const Map<String, Map<String, dynamic>> baseUnits = {
    'length': {'name': 'meter', 'symbol': 'm', 'dimension': 'L'},
    'mass': {'name': 'kilogram', 'symbol': 'kg', 'dimension': 'M'},
    'time': {'name': 'second', 'symbol': 's', 'dimension': 'T'},
    'current': {'name': 'ampere', 'symbol': 'A', 'dimension': 'I'},
    'temperature': {'name': 'kelvin', 'symbol': 'K', 'dimension': 'Θ'},
    'amount': {'name': 'mole', 'symbol': 'mol', 'dimension': 'N'},
    'luminous': {'name': 'candela', 'symbol': 'cd', 'dimension': 'J'},
  };

  /// Derived units mapping
  static const Map<String, Map<String, dynamic>> derivedUnits = {
    'force': {'name': 'newton', 'symbol': 'N', 'dimension': 'ML/T²', 'base': 'kg·m/s²'},
    'energy': {'name': 'joule', 'symbol': 'J', 'dimension': 'ML²/T²', 'base': 'N·m'},
    'power': {'name': 'watt', 'symbol': 'W', 'dimension': 'ML²/T³', 'base': 'J/s'},
    'pressure': {'name': 'pascal', 'symbol': 'Pa', 'dimension': 'M/LT²', 'base': 'N/m²'},
    'frequency': {'name': 'hertz', 'symbol': 'Hz', 'dimension': '1/T', 'base': '1/s'},
    'electric_potential': {'name': 'volt', 'symbol': 'V', 'dimension': 'ML²/T³I', 'base': 'W/A'},
    'resistance': {'name': 'ohm', 'symbol': 'Ω', 'dimension': 'ML²/T³I²', 'base': 'V/A'},
    'capacitance': {'name': 'farad', 'symbol': 'F', 'dimension': 'T⁴I²/ML²', 'base': 'C/V'},
  };

  /// Unit conversion factors (to SI units)
  static const Map<String, double> conversionFactors = {
    // Length
    'cm': 0.01, 'mm': 0.001, 'km': 1000.0,
    'inch': 0.0254, 'ft': 0.3048, 'mi': 1609.34,
    // Mass
    'g': 0.001, 'mg': 0.000001, 't': 1000.0,
    'lb': 0.453592, 'oz': 0.0283495,
    // Time
    'min': 60.0, 'hr': 3600.0, 'day': 86400.0,
    'ms': 0.001, 'μs': 0.000001, 'ns': 0.000000001,
    // Force
    'dyn': 1e-5, 'lbf': 4.44822,
    // Pressure
    'bar': 100000.0, 'atm': 101325.0, 'psi': 6894.76,
    'torr': 133.322, 'mmHg': 133.322,
    // Energy
    'cal': 4.184, 'kcal': 4184.0, 'eV': 1.60218e-19,
    'BTU': 1055.06,
    // Power
    'hp': 745.7,
  };

  /// Check if two units are compatible (same dimension)
  static bool areCompatible(String unit1, String unit2) {
    final dim1 = _getDimension(unit1);
    final dim2 = _getDimension(unit2);
    return dim1 == dim2;
  }

  /// Get dimension of a unit
  static String? _getDimension(String unit) {
    // Check base units
    for (final entry in baseUnits.entries) {
      if (unit == entry.value['symbol']) {
        return entry.value['dimension'] as String;
      }
    }

    // Check derived units
    for (final entry in derivedUnits.entries) {
      if (unit == entry.value['symbol']) {
        return entry.value['dimension'] as String;
      }
    }

    // Check if it's a common unit with conversion factor
    // For common prefixes, we can infer dimension from the base unit
    final commonUnitDimensions = {
      // Length
      'cm': 'L', 'mm': 'L', 'km': 'L', 'inch': 'L', 'ft': 'L', 'mi': 'L',
      // Mass
      'g': 'M', 'mg': 'M', 't': 'M', 'lb': 'M', 'oz': 'M',
      // Time
      'min': 'T', 'hr': 'T', 'day': 'T', 'ms': 'T', 'μs': 'T', 'ns': 'T',
      // Force
      'dyn': 'ML/T²', 'lbf': 'ML/T²',
      // Pressure
      'bar': 'M/LT²', 'atm': 'M/LT²', 'psi': 'M/LT²', 'torr': 'M/LT²', 'mmHg': 'M/LT²',
      // Energy
      'cal': 'ML²/T²', 'kcal': 'ML²/T²', 'eV': 'ML²/T²', 'BTU': 'ML²/T²',
      // Power
      'hp': 'ML²/T³',
    };
    
    if (commonUnitDimensions.containsKey(unit)) {
      return commonUnitDimensions[unit];
    }

    // Try to parse compound units
    return _parseCompoundDimension(unit);
  }

  /// Parse dimension of compound units (e.g., kg/m³, N·m, m/s²)
  static String? _parseCompoundDimension(String unit) {
    // Simple implementation - for complex units need more parsing
    if (unit.contains('/')) {
      final parts = unit.split('/');
      final numerator = parts[0];
      final denominator = parts[1];
      // Simplified - in real implementation would need proper parsing
      return 'compound';
    }
    if (unit.contains('·') || unit.contains('*')) {
      return 'compound';
    }
    
    return null;
  }

  /// Convert value from source unit to target unit
  static double? convert(double value, String fromUnit, String toUnit) {
    if (!areCompatible(fromUnit, toUnit)) return null;
    
    // Convert to SI first
    final valueInSI = value * (conversionFactors[fromUnit] ?? 1.0);
    
    // Convert from SI to target unit
    final targetFactor = conversionFactors[toUnit] ?? 1.0;
    if (targetFactor == 0) return null;
    
    return valueInSI / targetFactor;
  }

  /// Check dimensional consistency of formula terms
  static bool checkDimensionalConsistency(List<String> terms) {
    if (terms.isEmpty) return true;
    
    final firstDim = _getDimension(terms[0]);
    if (firstDim == null) return false;
    
    for (int i = 1; i < terms.length; i++) {
      final dim = _getDimension(terms[i]);
      if (dim != firstDim) return false;
    }
    
    return true;
  }

  /// Get SI unit for a given physical quantity
  static String? getSIUnit(String quantity) {
    const siUnits = {
      'length': 'm',
      'mass': 'kg',
      'time': 's',
      'force': 'N',
      'energy': 'J',
      'power': 'W',
      'pressure': 'Pa',
      'frequency': 'Hz',
      'voltage': 'V',
      'current': 'A',
      'resistance': 'Ω',
      'capacitance': 'F',
      'temperature': 'K',
      'amount': 'mol',
      'luminosity': 'cd',
    };
    
    return siUnits[quantity.toLowerCase()];
  }

  /// Validate that all units in a formula are SI or convertible to SI
  static bool validateFormulaUnits(String formula, List<String> allowedUnits) {
    // Extract units from formula (simple implementation)
    // In real implementation would need proper parsing
    final units = _extractUnitsFromFormula(formula);
    
    for (final unit in units) {
      // Check if unit is SI or convertible
      if (!_isSIUnit(unit) && !conversionFactors.containsKey(unit)) {
        // Check if it's in allowed units
        if (!allowedUnits.contains(unit)) {
          return false;
        }
      }
    }
    
    return true;
  }

  /// Extract units from formula string
  static List<String> _extractUnitsFromFormula(String formula) {
    // Simple regex to find units (capital letters followed by lowercase letters)
    final regex = RegExp(r'\b[A-Z][a-z]*\b');
    final matches = regex.allMatches(formula);
    return matches.map((m) => m.group(0)!).toList();
  }

  /// Check if unit is SI base or derived unit
  static bool _isSIUnit(String unit) {
    // Check base units
    for (final entry in baseUnits.entries) {
      if (unit == entry.value['symbol']) return true;
    }
    
    // Check derived units
    for (final entry in derivedUnits.entries) {
      if (unit == entry.value['symbol']) return true;
    }
    
    return false;
  }

  /// Get recommended unit for school experiments
  static String getRecommendedUnit(String quantity) {
    const recommendations = {
      'length': 'cm',     // Centimeters for school experiments
      'mass': 'g',       // Grams for school experiments
      'time': 's',       // Seconds
      'force': 'N',      // Newtons
      'energy': 'J',     // Joules
      'power': 'W',      // Watts
      'pressure': 'Pa',  // Pascals
      'voltage': 'V',    // Volts
      'current': 'A',    // Amperes
      'resistance': 'Ω', // Ohms
      'temperature': '°C', // Celsius for school experiments
    };
    
    return recommendations[quantity.toLowerCase()] ?? getSIUnit(quantity) ?? '';
  }

  /// Format unit with proper spacing and multiplication symbol
  static String formatUnit(String unit) {
    // First replace * with ·
    String formatted = unit.replaceAll('*', '·');
    
    // If it contains /, split and rejoin (but keep the /)
    if (formatted.contains('/')) {
      // For units like 'kg·m/s²', we just return as is
      return formatted;
    }
    
    return formatted;
  }
}