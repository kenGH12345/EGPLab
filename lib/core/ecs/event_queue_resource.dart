import '../contracts/events.dart';

final class EventQueueResource {
  final List<ReactionEvent> _events = <ReactionEvent>[];

  bool get isEmpty => _events.isEmpty;

  int get length => _events.length;

  void enqueue(ReactionEvent event) {
    _events.add(event);
  }

  void enqueueAll(Iterable<ReactionEvent> events) {
    _events.addAll(events);
  }

  List<ReactionEvent> drain() {
    if (_events.isEmpty) return const [];
    final drained = List<ReactionEvent>.unmodifiable(_events);
    _events.clear();
    return drained;
  }

  void clear() {
    _events.clear();
  }
}
