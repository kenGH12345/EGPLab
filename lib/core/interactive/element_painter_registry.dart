import 'package:flutter/material.dart';
import 'element_id.dart';
import 'element_role.dart';

/// Describes a single paintable element with its visual properties.
/// Domain Snapshots can produce these for consumption by ElementPainterRegistry.
abstract interface class PaintableElement {
  ElementId get elementId;
  ElementRole get role;
  Rect get paintBounds;
  Map<String, Object?> get paintProperties;
}

/// Factory function: given a PaintableElement and highlight state, returns a CustomPainter.
typedef PainterFactory = CustomPainter Function(
  PaintableElement element, {
  required bool isHighlighted,
});

/// Maps ElementRole → PainterFactory, enabling role-based painter dispatch.
///
/// This is an optional convenience layer. Domains that prefer to build their
/// painter list manually in [BaseExperimentCanvas.buildPainters] do not need
/// to use this registry at all.
class ElementPainterRegistry {
  final Map<ElementRole, PainterFactory> _factories = {};

  void register(ElementRole role, PainterFactory factory) {
    _factories[role] = factory;
  }

  /// Creates a painter for the given element, or null if no factory is registered for its role.
  CustomPainter? createPainter(PaintableElement element,
      {bool isHighlighted = false}) {
    final factory = _factories[element.role];
    if (factory == null) return null;
    return factory(element, isHighlighted: isHighlighted);
  }

  /// Batch-builds CustomPaint widgets for a list of elements.
  /// Elements with no registered factory are skipped (SizedBox.shrink).
  List<Widget> buildPaintWidgets(
    List<PaintableElement> elements,
    Set<ElementId> highlightedIds,
  ) {
    return elements.map((e) {
      final painter = createPainter(e,
          isHighlighted: highlightedIds.contains(e.elementId));
      if (painter == null) return const SizedBox.shrink();
      return CustomPaint(
        size: e.paintBounds.size,
        painter: painter,
      );
    }).toList();
  }

  /// Returns true if a factory is registered for the given role.
  bool hasFactory(ElementRole role) => _factories.containsKey(role);
}
