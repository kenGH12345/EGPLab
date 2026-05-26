import 'element_role.dart';
import 'interactive_element.dart';

/// Declarative rules for hover highlight cascading.
///
/// Domains declare their own policy; Canvas executes it without knowing domain specifics.
/// Example (lever domain):
///   HoverPolicy(
///     cascadeRoles: {
///       ElementRole.physicalBody: {ElementRole.forceVector},
///       ElementRole.referenceLine: {ElementRole.forceVector},
///     },
///   )
class HoverPolicy {
  /// Whether the directly hovered element itself should be highlighted.
  final bool highlightSelf;

  /// When an element of role A is hovered, also highlight elements of roles B.
  /// Keys = hovered role; Values = set of roles to additionally highlight.
  final Map<ElementRole, Set<ElementRole>> cascadeRoles;

  /// Optional custom filter beyond role matching.
  /// E.g. only highlight force vectors belonging to the same mirrorId.
  final bool Function(InteractiveElement hovered, InteractiveElement candidate)?
      cascadeCondition;

  /// Debounce duration to prevent rapid enter/exit flicker.
  final Duration debounce;

  const HoverPolicy({
    this.highlightSelf = true,
    this.cascadeRoles = const {},
    this.cascadeCondition,
    this.debounce = const Duration(milliseconds: 80),
  });
}
