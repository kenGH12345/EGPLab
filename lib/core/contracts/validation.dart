/// Validation value types — domain-agnostic envelope for spec validation.
///
/// A [ValidationResult] is what [SpecValidator] returns from `loadAssembly`
/// time validation. Errors are AI-feedback-friendly: stable codes + bilingual
/// messages + structured meta.
library;

/// Stable identifiers for validation failure categories.
enum ErrorCode {
  /// `kind` field references an unknown component type.
  unknownKind,

  /// Connection references a port name not declared on the kind.
  portNotFound,

  /// Two components share the same id within one spec.
  duplicateComponentId,

  /// Connection references a component id that is not in the components list.
  componentNotFound,

  /// Connection structure malformed (e.g. less than two endpoints).
  malformedConnection,

  /// Spec has zero components.
  emptyComponents,

  /// Domain name is not registered in DomainRouter.
  unknownDomain,

  // ── Common-Sense / Physics Semantic Errors ──────────────────────────
  /// Formula uses wrong symbol (e.g., rho_object instead of rho_fluid).
  incorrectFormulaSymbol,

  /// Parameter value outside physically plausible range.
  parameterOutOfRange,

  /// Missing required physical unit annotation.
  missingPhysicalUnit,

  /// Common-sense gate failure (e.g., wood sinks, iron floats).
  commonSenseViolation,

  /// Edge case not handled (e.g., neutral buoyancy, zero density).
  unhandledEdgeCase,

  // ── Phase 3: Cross-datasource Reference/Phenomenon Validation ──────
  /// Experiment references a phenomenon ID not found in <domain>.json `phenomena[]`.
  phenomenonNotFound,

  /// Experiment references a benchmark project not found in <domain>.json `referenceBenchmarks[]`.
  benchmarkNotFound,

  /// Experiment references a solver profile not compatible with the domain.
  solverCapabilityMismatch,

  /// Unit mismatch — component properties have incompatible units.
  unitMismatch,

  /// Visual mismatch — canvas state does not match physical state.
  visualMismatch,
}

/// One validation failure.
///
/// `target` points at the offending entity (component id, connection index,
/// or domain name); `meta` carries machine-readable context (e.g. the
/// available kinds list when [code] is unknownKind).
class ValidationError {
  final ErrorCode code;
  final String target;
  final String messageEn;
  final String messageZh;
  final Map<String, dynamic> meta;

  const ValidationError({
    required this.code,
    required this.target,
    required this.messageEn,
    required this.messageZh,
    this.meta = const {},
  });

  Map<String, dynamic> toJson() => {
    'code': code.name,
    'target': target,
    'messageEn': messageEn,
    'messageZh': messageZh,
    if (meta.isNotEmpty) 'meta': meta,
  };

  @override
  String toString() => 'ValidationError(${code.name} @ $target: $messageEn)';
}

/// Aggregate result of [SpecValidator.validate].
///
/// `valid()` is a const success sentinel; `invalid()` collects all failures
/// (validator does NOT short-circuit on first error — see DEC-2026-05-G).
class ValidationResult {
  final bool isValid;
  final List<ValidationError> errors;

  const ValidationResult._(this.isValid, this.errors);

  /// Const success sentinel — zero errors.
  static const ValidationResult validResult = ValidationResult._(
    true,
    <ValidationError>[],
  );

  /// Public success constructor (alias for [validResult]).
  factory ValidationResult.valid() => validResult;

  /// Failure constructor; [errors] must be non-empty (asserted in debug).
  factory ValidationResult.invalid(List<ValidationError> errors) {
    assert(errors.isNotEmpty, 'invalid() called with empty errors list');
    return ValidationResult._(false, List.unmodifiable(errors));
  }

  Map<String, dynamic> toJson() => {
    'isValid': isValid,
    'errors': errors.map((e) => e.toJson()).toList(),
  };

  @override
  String toString() => isValid
      ? 'ValidationResult(valid)'
      : 'ValidationResult(invalid, ${errors.length} error(s))';
}
