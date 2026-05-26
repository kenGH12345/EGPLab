import 'dart:async';
import 'package:flutter/foundation.dart';
import 'element_id.dart';
import 'hover_policy.dart';
import 'interactive_element_protocol.dart';

/// Manages highlight state purely in UI layer — no ECS writes, no tick() calls.
///
/// When hovered element changes, recomputes highlight set by:
/// 1. Including hovered element itself (if highlightSelf)
/// 2. Including elements whose role is in cascadeRoles[hovered.role]
/// 3. Applying optional cascadeCondition filter
class HighlightManager extends ChangeNotifier {
  final HoverPolicy policy;
  final InteractiveElementProtocol elementSource;
  Timer? _debounceTimer;

  ElementId? _hoveredId;
  Set<ElementId> _highlighted = const {};

  HighlightManager({required this.policy, required this.elementSource});

  Set<ElementId> get highlighted => _highlighted;

  /// Called when hover enters/exits an element.
  /// Debounced to prevent flicker on rapid movement.
  void onHover(ElementId? id) {
    _debounceTimer?.cancel();
    if (policy.debounce == Duration.zero) {
      _applyHover(id);
    } else {
      _debounceTimer = Timer(policy.debounce, () => _applyHover(id));
    }
  }

  void _applyHover(ElementId? id) {
    if (id == _hoveredId) return;
    _hoveredId = id;
    _highlighted = _computeHighlights(id);
    notifyListeners();
  }

  Set<ElementId> _computeHighlights(ElementId? hoveredId) {
    if (hoveredId == null) return const {};

    final elements = elementSource.discoverInteractiveElements();
    final hovered = elements.where((e) => e.id == hoveredId).firstOrNull;
    if (hovered == null) return const {};

    final result = <ElementId>{};
    if (policy.highlightSelf) result.add(hovered.id);

    final cascades = policy.cascadeRoles[hovered.role] ?? const {};
    if (cascades.isEmpty) return result;

    for (final candidate in elements) {
      if (candidate.id == hovered.id) continue;
      if (!cascades.contains(candidate.role)) continue;
      if (policy.cascadeCondition != null &&
          !policy.cascadeCondition!(hovered, candidate)) {
        continue;
      }
      result.add(candidate.id);
    }
    return result;
  }

  /// Force clear all highlights (e.g. when app goes to background).
  void clear() {
    _debounceTimer?.cancel();
    if (_highlighted.isEmpty) return;
    _hoveredId = null;
    _highlighted = const {};
    notifyListeners();
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    super.dispose();
  }
}
