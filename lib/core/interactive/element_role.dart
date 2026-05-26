/// Semantic role of an interactive element.
/// Determines default behavior, highlight cascade rules, and tooltip templates.
/// Domains can extend via metadata['customRole'] for domain-specific types.
enum ElementRole {
  /// Physical entity (e.g. submerged body, weight, mirror surface).
  /// Default gestures: drag + tap.
  physicalBody,

  /// Force or vector (e.g. gravity arrow, buoyancy arrow, refracted ray).
  /// Default gestures: tap + hover.
  forceVector,

  /// Control handle (e.g. switch, slider grip).
  /// Default gestures: tap + drag.
  controlHandle,

  /// Reference line or auxiliary marker (e.g. water line, normal line, pivot mark).
  /// Default gestures: tap + hover.
  referenceLine,

  /// Decorative element — doesn't respond to gestures, only passively highlighted.
  decorative,
}
