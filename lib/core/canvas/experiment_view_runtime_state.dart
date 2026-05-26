/// Runtime view preferences for experiment canvas rendering.
///
/// Immutable value object — every toggle produces a new instance via [copyWith].
/// Holds visibility preferences for conceptual aids, force analysis mode,
/// and motion trace mode per experiment domain.
library;

import 'dart:collection';

/// Immutable view-state for experiment canvas rendering preferences.
///
/// Default behavior: all aids visible, force analysis off, motion trace off.
/// Toggle via [copyWith]; compare via [==] (deep equality on the maps).
class ExperimentViewRuntimeState {
  /// Per-aid-key visibility map.
  /// Key format: `<domain>/<aidKind>` e.g. `"buoyancy/gravity_arrow"`.
  /// Missing keys default to `true` (visible).
  final Map<String, bool> conceptualAidVisibilityMap;

  /// Whether force-analysis overlay mode is active.
  final bool forceAnalysisEnabled;

  /// Whether motion-trace overlay mode is active.
  final bool motionTraceEnabled;

  /// Duration for conceptual aid fade transitions.
  final Duration aidTransitionDuration;

  const ExperimentViewRuntimeState._({
    required this.conceptualAidVisibilityMap,
    required this.forceAnalysisEnabled,
    required this.motionTraceEnabled,
    required this.aidTransitionDuration,
  });

  factory ExperimentViewRuntimeState({
    Map<String, bool> conceptualAidVisibilityMap = const {},
    bool forceAnalysisEnabled = false,
    bool motionTraceEnabled = false,
    Duration aidTransitionDuration = const Duration(milliseconds: 180),
  }) {
    return ExperimentViewRuntimeState._(
      conceptualAidVisibilityMap:
          UnmodifiableMapView(Map<String, bool>.from(conceptualAidVisibilityMap)),
      forceAnalysisEnabled: forceAnalysisEnabled,
      motionTraceEnabled: motionTraceEnabled,
      aidTransitionDuration: aidTransitionDuration,
    );
  }

  /// Returns `true` if the aid identified by [aidKey] should be rendered.
  ///
  /// Unknown keys default to `true` so that new aids added after the state
  /// was created are still visible (forward-compat, AC-T1-7).
  bool isAidVisible(String aidKey) {
    return conceptualAidVisibilityMap[aidKey] ?? true;
  }

  /// Returns `true` if any aid in [category] prefix is visible.
  /// E.g. `isCategoryVisible("buoyancy")` checks all keys starting
  /// with `"buoyancy/"`. Returns `true` if no keys match (empty category
  /// is treated as visible — safe default).
  bool isCategoryVisible(String category) {
    final prefix = '$category/';
    final matching = conceptualAidVisibilityMap.keys
        .where((k) => k.startsWith(prefix))
        .toList();
    if (matching.isEmpty) return true;
    return matching.any((k) => conceptualAidVisibilityMap[k] == true);
  }

  ExperimentViewRuntimeState copyWith({
    Map<String, bool>? conceptualAidVisibilityMap,
    bool? forceAnalysisEnabled,
    bool? motionTraceEnabled,
    Duration? aidTransitionDuration,
  }) {
    return ExperimentViewRuntimeState(
      conceptualAidVisibilityMap:
          conceptualAidVisibilityMap ?? this.conceptualAidVisibilityMap,
      forceAnalysisEnabled:
          forceAnalysisEnabled ?? this.forceAnalysisEnabled,
      motionTraceEnabled: motionTraceEnabled ?? this.motionTraceEnabled,
      aidTransitionDuration:
          aidTransitionDuration ?? this.aidTransitionDuration,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ExperimentViewRuntimeState &&
          _mapEquals(other.conceptualAidVisibilityMap,
              conceptualAidVisibilityMap) &&
          other.forceAnalysisEnabled == forceAnalysisEnabled &&
          other.motionTraceEnabled == motionTraceEnabled &&
          other.aidTransitionDuration == aidTransitionDuration;

  static bool _mapEquals(Map<String, bool> a, Map<String, bool> b) {
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (a[key] != b[key]) return false;
    }
    return true;
  }

  @override
  int get hashCode {
    var mapHash = 0;
    for (final entry in conceptualAidVisibilityMap.entries) {
      mapHash ^= Object.hash(entry.key, entry.value);
    }
    return Object.hash(
      mapHash,
      forceAnalysisEnabled,
      motionTraceEnabled,
      aidTransitionDuration,
    );
  }
}
