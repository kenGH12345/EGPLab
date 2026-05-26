library text_dart;

import 'package:egplab/core/services/domain_knowledge_model.dart';
import 'package:egplab/core/validation/material_property_registry.dart';

/// Text — Structured experiment description for scientific correctness verification.
///
/// Provides Q8 (expected phenomena) and structured Q6 (objectives), Q7 (operations)
/// data for scientific scenario testing. Designed as a field of SpecMetadata.

/// Structured experiment description for scientific verification.
///
/// Implements Q8 phenomena tracking and Q6 objectives in a structured format,
/// serving as the foundation for ScientificScenarioTest and Text-based validation.
class ExperimentText {
  /// Experiment title (e.g., "Buoyancy Principle Verification").
  final String title;

  /// Experiment objective — what students should understand (Q6).
  final String objective;

  /// Scientific principles (formula references) involved in the experiment.
  /// Each entry can be a formula name from physics.json or a short description.
  final List<String> principles;

  /// Expected phenomena (Q8) that should be observable during the experiment.
  /// Each entry is a phenomenon ID from physics.json.phenomena[].
  final List<String> phenomena;

  /// Operational steps (Q7) students will perform.
  /// Each entry describes a single operation students can do.
  final List<String> operations;

  /// Additional notes for teachers or special instructions.
  final String? notes;

  /// Source of this description (e.g., curriculum reference).
  final String? source;

  const ExperimentText({
    required this.title,
    required this.objective,
    this.principles = const [],
    this.phenomena = const [],
    this.operations = const [],
    this.notes,
    this.source,
  });

  /// Creates an ExperimentText from a JSON map (from experiment metadata).
  ///
  /// Expected JSON format:
  /// ```json
  /// {
  ///   "title": "...",
  ///   "objective": "...",
  ///   "principles": ["..."],
  ///   "phenomena": ["PH-B1", "PH-B2"],
  ///   "operations": ["..."],
  ///   "notes": "...",
  ///   "source": "..."
  /// }
  /// ```
  factory ExperimentText.fromJson(Map<String, dynamic> json) => ExperimentText(
        title: json['title'] as String,
        objective: json['objective'] as String,
        principles: (json['principles'] as List?)?.cast<String>() ?? const [],
        phenomena: (json['phenomena'] as List?)?.cast<String>() ?? const [],
        operations: (json['operations'] as List?)?.cast<String>() ?? const [],
        notes: json['notes'] as String?,
        source: json['source'] as String?,
      );

  /// Converts this ExperimentText to a JSON map.
  ///
  /// Follows compact toJson pattern: omit null/empty fields.
  Map<String, dynamic> toJson() => {
        'title': title,
        'objective': objective,
        if (principles.isNotEmpty) 'principles': principles,
        if (phenomena.isNotEmpty) 'phenomena': phenomena,
        if (operations.isNotEmpty) 'operations': operations,
        if (notes != null) 'notes': notes,
        if (source != null) 'source': source,
      };

  /// Returns true if this experiment includes at least one expected phenomenon.
  bool hasExpectedPhenomena() => phenomena.isNotEmpty;

  /// Returns a human-readable summary of the experiment description.
  String get summary => '$title: $objective';

  /// Validates that all phenomena IDs are recognized in the given knowledge model.
  ///
  /// Returns a list of unrecognized phenomenon IDs.
  List<String> validatePhenomenaIds(List<String> recognizedPhenomena) =>
      phenomena.where((id) => !recognizedPhenomena.contains(id)).toList();

  @override
  String toString() => 'ExperimentText(title: $title, phenomena: $phenomena)';
}