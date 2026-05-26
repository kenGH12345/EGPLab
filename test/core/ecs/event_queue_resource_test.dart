import 'package:flutter_test/flutter_test.dart';
import 'package:egplab/core/contracts/events.dart';
import 'package:egplab/core/ecs/ecs_index.dart';

void main() {
  group('EventQueueResource', () {
    test('enqueue and drain preserve order and clear the queue', () {
      final queue = EventQueueResource();
      final first = MutateEvent(
        sourceRuleId: 'test/one',
        targetId: '1',
        mutation: const {'destroyed': true},
      );
      final second = AnnotateEvent(
        sourceRuleId: 'test/two',
        targetId: '2',
        annotation: const {'note': 'queued'},
      );

      queue.enqueue(first);
      queue.enqueueAll([second]);

      expect(queue.isEmpty, isFalse);
      expect(queue.length, 2);

      final drained = queue.drain();

      expect(drained, [first, second]);
      expect(queue.isEmpty, isTrue);
      expect(queue.length, 0);
      expect(queue.drain(), isEmpty);
    });

    test('clear discards queued events', () {
      final queue = EventQueueResource()
        ..enqueue(
          MutateEvent(
            sourceRuleId: 'test',
            targetId: '1',
            mutation: const {'x': true},
          ),
        );

      queue.clear();

      expect(queue.isEmpty, isTrue);
      expect(queue.drain(), isEmpty);
    });
  });
}
