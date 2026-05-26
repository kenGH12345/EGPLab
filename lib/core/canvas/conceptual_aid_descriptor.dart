/// Descriptor and filter for conceptual aid visibility.
///
/// [ConceptualAidDescriptor] wraps a renderable aid with its domain key,
/// enabling [ConceptualAidFilter] to decide visibility based on
/// [ExperimentViewRuntimeState].
library;

import 'experiment_view_runtime_state.dart';

/// Describes a single conceptual aid item with its domain-unique key.
///
/// Generic [T] is the payload type (e.g. BuoyancyConceptualAidSnapshot,
/// LeverConceptualAidSnapshot). The [aidKey] follows the convention
/// `<domain>/<aidKind>` (e.g. `"buoyancy/gravity_arrow"`,
/// `"lever/force_arrow_F1"`).
class ConceptualAidDescriptor<T> {
  final String aidKey;
  final T payload;

  const ConceptualAidDescriptor({
    required this.aidKey,
    required this.payload,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ConceptualAidDescriptor<T> &&
          other.aidKey == aidKey &&
          other.payload == payload;

  @override
  int get hashCode => Object.hash(aidKey, payload);
}

/// Pure-function filter that decides which aid descriptors are visible
/// according to [ExperimentViewRuntimeState].
///
/// Stateless and Flutter-context-free — safe for unit testing.
class ConceptualAidFilter {
  /// Returns the subset of [descriptors] whose [aidKey] is marked visible
  /// in [state]. Unknown keys default to `true` (visible).
  static List<ConceptualAidDescriptor<T>> visible<T>(
    List<ConceptualAidDescriptor<T>> descriptors,
    ExperimentViewRuntimeState? state,
  ) {
    if (state == null) return descriptors;
    return descriptors
        .where((d) => state.isAidVisible(d.aidKey))
        .toList();
  }

  /// Returns `true` if [aidKey] is visible in [state].
  /// Null state means "no preference" → default visible.
  static bool isVisible(String aidKey, ExperimentViewRuntimeState? state) {
    return state?.isAidVisible(aidKey) ?? true;
  }
}
