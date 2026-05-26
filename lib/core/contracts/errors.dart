/// Base exception for assembly-related errors.
class AssemblyError implements Exception {
  final String message;
  final String? domain;
  final String? componentId;

  const AssemblyError(this.message, {this.domain, this.componentId});

  @override
  String toString() => 'AssemblyError[$domain]: $message';
}

/// Exception thrown when assembly build fails with multiple errors.
class AssemblyBuildError implements Exception {
  final List<AssemblyError> errors;
  final List<String> warnings;
  final dynamic partialSpec;

  const AssemblyBuildError({
    required this.errors,
    this.warnings = const [],
    this.partialSpec,
  });

  @override
  String toString() =>
      'AssemblyBuildError: ${errors.length} error(s)'
      '${warnings.isNotEmpty ? ', ${warnings.length} warning(s)' : ''}';
}

/// Exception thrown when solver pre-checks fail.
class SolverError implements Exception {
  final String message;
  final String? hint;

  const SolverError(this.message, {this.hint});

  @override
  String toString() =>
      'SolverError: $message${hint != null ? " (hint: $hint)" : ""}';
}
