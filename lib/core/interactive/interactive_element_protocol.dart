import 'interactive_element.dart';

/// Discovery protocol for interactive elements.
/// Each domain's RenderSnapshot should implement (or mixin) this interface
/// so the Canvas layer can discover all interactable elements for the current frame.
abstract interface class InteractiveElementProtocol {
  /// Returns the list of all interactive elements declared for the current frame.
  /// Called by GestureRouter on every gesture to perform hit testing.
  List<InteractiveElement> discoverInteractiveElements();
}
