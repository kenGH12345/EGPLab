import 'handler_registry.dart';

/// Mixin for domains that support the new structured interaction event protocol.
///
/// Domains use this alongside their existing [IInteractiveDomain] implementation:
/// ```dart
/// class LeverDomain extends BaseDomain
///     with InteractionHandlerCapable
///     implements IInteractiveDomain {
///   @override
///   void registerInteractionHandlers(HandlerRegistry registry) {
///     registry.register(HandlerKey(...), myHandler);
///   }
/// }
/// ```
mixin InteractionHandlerCapable {
  /// Register structured interaction handlers.
  /// Called once during domain initialization.
  void registerInteractionHandlers(HandlerRegistry registry);
}
