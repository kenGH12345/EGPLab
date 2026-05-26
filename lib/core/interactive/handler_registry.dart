import 'handler_key.dart';
import 'interaction_event.dart';
import 'interactive_element.dart';

import '../ecs/ecs_index.dart';

/// Signature for a single interaction handler.
/// Receives the ECS world (for state mutation) and the structured event.
/// Event metadata already carries element metadata; no separate element param needed.
/// Returns true if the event was consumed (stop propagation).
typedef InteractionHandler = bool Function(EcsWorld world, InteractionEvent event);

/// Registry of interaction handlers keyed by role × gesture.
/// Owned by ExperimentProvider; populated by each domain's registration callback.
class HandlerRegistry {
  final Map<HandlerKey, List<InteractionHandler>> _handlers = {};

  /// Register a handler for a specific role/gesture combination.
  void register(HandlerKey key, InteractionHandler handler) {
    _handlers.putIfAbsent(key, () => []).add(handler);
  }

  /// Dispatch an event to the first matching handler.
  ///
  /// Lookup order:
  /// 1. Specific handlers: (exact role, exact gesture)
  /// 2. Generic fallback: (null role, exact gesture)
  ///
  /// Returns true if any handler consumed the event.
  bool dispatch(EcsWorld world, InteractionEvent event, InteractiveElement element) {
    final specificKey = HandlerKey(role: element.role, gesture: event.gesture);
    final genericKey = HandlerKey(role: null, gesture: event.gesture);

    final specific = _handlers[specificKey] ?? const [];
    final generic = _handlers[genericKey] ?? const [];

    for (final handler in [...specific, ...generic]) {
      if (handler(world, event)) return true;
    }
    return false;
  }

  /// Returns true if any handler is registered for the given key.
  bool hasHandler(HandlerKey key) => _handlers.containsKey(key);

  /// Total number of registered handlers across all keys.
  int get handlerCount =>
      _handlers.values.fold<int>(0, (sum, list) => sum + list.length);
}
