import 'package:egplab/core/contracts/assembly.dart';
import 'package:egplab/core/contracts/validation.dart';
import 'package:egplab/core/services/domain_knowledge_model.dart';
import 'package:egplab/core/validation/unit_system.dart';

/// ScientificInvariantChecker — Formula invariant verification framework.
///
/// Validates formula symbols, dimensional consistency, and scientific correctness
/// against domain knowledge. Built as a composable validator (not a replacement
/// for KnowledgeBackedValidator).
class ScientificInvariantChecker {
  /// Check invariants for an assembly spec against domain knowledge
  static List<ValidationError> checkInvariants(
    AssemblySpec spec,
    DomainKnowledgeModel knowledge,
  ) {
    final errors = <ValidationError>[];
    
    // 1. Check formula correctness
    errors.addAll(_checkFormulaCorrectness(spec, knowledge));
    
    // 2. Check unit compatibility
    errors.addAll(_checkUnitCompatibility(spec, knowledge));
    
    return errors;
  }
  
  /// Validate a formula string against expected symbols and unit
  ///
  /// Returns true if:
  /// 1. All expected symbols appear in the formula
  /// 2. Formula has a valid unit (if expectedUnit is not empty)
  /// 3. Formula units are dimensionally consistent (if multiple units present)
  /// 4. Formula contains only expected symbols (no extra symbols)
  static bool validateFormula(
    String formula,
    List<SymbolDef> expectedSymbols,
    String expectedUnit,
  ) {
    // 1. Check all expected symbols are present
    for (final symbol in expectedSymbols) {
      if (!_containsSymbol(formula, symbol.symbol)) {
        return false;
      }
    }
    
    // 2. Check if formula contains only expected symbols (no extra symbols)
    final extractedSymbols = _extractSymbolsFromExpression(formula);
    final expectedSymbolNames = expectedSymbols.map((s) => s.symbol).toList();
    
    for (final symbol in extractedSymbols) {
      if (!expectedSymbolNames.contains(symbol)) {
        return false;
      }
    }
    
    // 3. Check unit if expectedUnit is provided
    if (expectedUnit.isNotEmpty) {
      final units = extractUnitsFromExpression(formula);
      if (units.isNotEmpty) {
        // Check if any unit matches the expected unit
        final hasMatchingUnit = units.any((unit) => 
          UnitSystem.areCompatible(unit, expectedUnit));
        if (!hasMatchingUnit) {
          return false;
        }
        
        // Check dimensional consistency among all units
        for (int i = 1; i < units.length; i++) {
          if (!UnitSystem.areCompatible(units[0], units[i])) {
            return false;
          }
        }
      }
    }
    
    return true;
  }
  
  /// Public wrapper for _containsSymbol
  static bool containsSymbol(String formula, String symbol) {
    return _containsSymbol(formula, symbol);
  }
  
  /// Check if formula string contains a symbol (case-insensitive)
  static bool _containsSymbol(String formula, String symbol) {
    final pattern = RegExp(r'\b' + RegExp.escape(symbol) + r'\b', caseSensitive: false);
    return pattern.hasMatch(formula);
  }
  
  /// Public wrapper for _extractUnitsFromExpression
  static List<String> extractUnitsFromExpression(String expression) {
    return _extractUnitsFromExpression(expression);
  }
  
  /// Extract units from a mathematical expression
  static List<String> _extractUnitsFromExpression(String expression) {
    // Simple implementation - look for common unit patterns
    final unitPattern = RegExp(r'\b([A-Za-z°µ][A-Za-z0-9/²³]*)\b');
    final matches = unitPattern.allMatches(expression);
    
    // Filter out known formula symbols (F, m, a, v, etc.)
    const formulaSymbols = ['F', 'm', 'a', 'v', 't', 's', 'p', 'ρ', 'V', 'A', 'r', 'd', 'h', 'g', 'T'];
    
    return matches
      .map((match) => match.group(1)!)
      .where((unit) => !formulaSymbols.contains(unit))
      .where((unit) => unit.length > 1 || unit == 'N' || unit == 'J' || unit == 'W' || unit == 'Pa')
      .toList();
  }
  
  /// Extract symbols from a mathematical expression
  static List<String> _extractSymbolsFromExpression(String expression) {
    // Simple implementation - look for single-letter or simple multi-letter symbols
    final symbolPattern = RegExp(r'\b([A-Za-zα-ωΑ-Ωρσ][A-Za-z0-9]*)\b');
    final matches = symbolPattern.allMatches(expression);
    
    return matches
      .map((match) => match.group(1)!)
      .toList();
  }
  
  /// Check formula correctness
  static List<ValidationError> _checkFormulaCorrectness(
    AssemblySpec spec,
    DomainKnowledgeModel knowledge,
  ) {
    final errors = <ValidationError>[];
    
    // Get formulas from spec (if any)
    // In practice, formulas would be extracted from spec components or connections
    // For now, we only check against knowledge formulas
    for (final formula in knowledge.formulas) {
      // Check if all formula symbols are present in the formula expression
      final units = _extractUnitsFromExpression(formula.expression);
      
      if (units.length > 1) {
        // Check if all units are compatible with each other
        for (int i = 1; i < units.length; i++) {
          if (!UnitSystem.areCompatible(units[0], units[i])) {
            errors.add(ValidationError(
              code: ErrorCode.missingPhysicalUnit,
              target: formula.name,
              messageEn: 'Formula "${formula.expression}" has incompatible units "${units[0]}" and "${units[i]}"',
              messageZh: '公式 "${formula.expression}" 中单位 "${units[0]}" 和 "${units[i]}" 不兼容',
              meta: {'units': units},
            ));
          }
        }
      }
    }
    
    return errors;
  }
  
  /// Check unit compatibility
  static List<ValidationError> _checkUnitCompatibility(
    AssemblySpec spec,
    DomainKnowledgeModel knowledge,
  ) {
    final errors = <ValidationError>[];
    
    // Check each component's properties for unit consistency
    for (final component in spec.components) {
      final props = component.props;
      
      // Extract units from component properties
      final unitsInComponent = <String>[];
      
      for (final entry in props.entries) {
        final value = entry.value;
        if (value is String) {
          // Try to extract unit from string value (e.g., "100 g", "1.5 m/s")
          final unit = _extractUnitFromString(value);
          if (unit != null && unit.isNotEmpty) {
            unitsInComponent.add(unit);
          }
        }
      }
      
      // Check if all units in this component are compatible
      if (unitsInComponent.length > 1) {
        for (int i = 1; i < unitsInComponent.length; i++) {
          if (!UnitSystem.areCompatible(unitsInComponent[0], unitsInComponent[i])) {
            errors.add(ValidationError(
              code: ErrorCode.unitMismatch,
              target: '${component.id}.${props.keys.elementAt(i - 1)}',
              messageEn: 'Component "${component.id}" has incompatible units: "${unitsInComponent[0]}" and "${unitsInComponent[i]}"',
              messageZh: '组件 "${component.id}" 中单位 "${unitsInComponent[0]}" 和 "${unitsInComponent[i]}" 不兼容',
              meta: {
                'componentId': component.id,
                'units': unitsInComponent,
              },
            ));
          }
        }
      }
    }
    
    return errors;
  }
  
  /// Extract unit from a string value (e.g., "100 g" -> "g")
  static String? _extractUnitFromString(String value) {
    // Match pattern: number followed by unit (e.g., "100 g", "1.5 m/s")
    final regex = RegExp(r'^\s*[-+]?\d*\.?\d+\s*([A-Za-z°µ][A-Za-z0-9/²³·]*)\s*$');
    final match = regex.firstMatch(value);
    if (match != null) {
      return match.group(1);
    }
    return null;
  }
}