/// Typed domain event bus.
/// Uses Dart's type system to ensure only subscribers of
/// the exact event type receive it.
class EventBus<T> {
  final List<void Function(T)> _listeners = [];

  void subscribe(void Function(T) listener) => _listeners.add(listener);
  void unsubscribe(void Function(T) listener) => _listeners.remove(listener);

  void emit(T event) {
    for (final listener in List.of(_listeners)) {
      listener(event);
    }
  }

  void clear() => _listeners.clear();
}

/// Message sent between components on the [ComponentMessageBus].
///
/// [type] categorises the intent (e.g. `'stateChange'`, `'signal'`).
/// [payload] carries domain-specific data.
/// [timestamp] is auto-populated at construction time.
///
/// This class is intentionally **not generic** — the bus itself is typed,
/// but the message payload stays a `Map<String,dynamic>` so that
/// heterogeneous component types can communicate without a shared
/// compile-time protocol.
class ComponentMessage {
  final String type;
  final Map<String, dynamic> payload;
  final DateTime timestamp;

  ComponentMessage({required this.type, this.payload = const {}})
    : timestamp = DateTime.now();

  Map<String, dynamic> toJson() => {
    'type': type,
    'payload': payload,
    'timestamp': timestamp.toIso8601String(),
  };

  factory ComponentMessage.fromJson(Map<String, dynamic> json) =>
      ComponentMessage(
        type: json['type'] as String,
        payload: (json['payload'] as Map<dynamic, dynamic>? ?? const {})
            .cast<String, dynamic>(),
      );

  @override
  String toString() => 'ComponentMessage($type, $payload)';
}

/// Component-to-component message bus.
///
/// Unlike [EventBus] (publish-subscribe by event type), this bus routes
/// messages **by component identity** — a sender targets a specific
/// recipient component ID or broadcasts to all components.
///
/// Delivery is synchronous (Dart single-threaded) but re-entrant safe:
/// if a handler calls [send] while a delivery is in progress, the new
/// message is queued and delivered after the current delivery completes.
class ComponentMessageBus {
  final Map<String, List<void Function(ComponentMessage)>> _handlers = {};
  final List<_PendingMessage> _pending = [];
  bool _isDelivering = false;

  /// Register a message handler for a specific component.
  void on(String componentId, void Function(ComponentMessage) handler) {
    _handlers.putIfAbsent(componentId, () => []).add(handler);
  }

  /// Remove a specific handler for a component.
  void off(String componentId, void Function(ComponentMessage) handler) {
    _handlers[componentId]?.remove(handler);
    if (_handlers[componentId]?.isEmpty ?? false) {
      _handlers.remove(componentId);
    }
  }

  /// Send a message to a recipient (specific ID or `'all'` for broadcast).
  void send({
    required String sender,
    required String recipient,
    required ComponentMessage message,
  }) {
    final pending = _PendingMessage(sender, recipient, message);
    if (_isDelivering) {
      _pending.add(pending);
    } else {
      _deliver(pending);
    }
  }

  void _deliver(_PendingMessage msg) {
    _isDelivering = true;
    try {
      if (msg.recipient == 'all') {
        for (final handlers in _handlers.values) {
          for (final h in handlers) {
            h(msg.message);
          }
        }
      } else {
        final handlers = _handlers[msg.recipient];
        if (handlers != null) {
          for (final h in List.of(handlers)) {
            h(msg.message);
          }
        }
      }
    } finally {
      _isDelivering = false;
      while (_pending.isNotEmpty) {
        final next = _pending.removeAt(0);
        _deliver(next);
      }
    }
  }

  /// Remove all handlers and pending messages (call when experiment unloads).
  void clear() {
    _handlers.clear();
    _pending.clear();
  }

  /// Number of registered handlers for a component.
  int handlerCount(String componentId) => _handlers[componentId]?.length ?? 0;

  /// Total number of registered components.
  int get componentCount => _handlers.length;
}

class _PendingMessage {
  final String sender;
  final String recipient;
  final ComponentMessage message;

  _PendingMessage(this.sender, this.recipient, this.message);
}

/// Event names used by the interaction engine.
class EngineEventNames {
  static const String tickStart = 'tick:start';
  static const String tickEnd = 'tick:end';
  static const String solverStarted = 'solver:started';
  static const String solverCompleted = 'solver:completed';
  static const String reactionApplied = 'reaction:applied';
  static const String graphMutated = 'graph:mutated';
}
