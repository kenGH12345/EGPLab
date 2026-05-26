import 'package:egplab/core/interactive/interactive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('GestureRouter lifecycle', () {
    final first = InteractiveElement(
      id: const ElementId(domain: 'test', localId: 'first'),
      hitBox: Rect.fromCenter(
        center: const Offset(10, 10),
        width: 20,
        height: 20,
      ),
      supportedGestures: const {
        GestureKind.hoverEnter,
        GestureKind.hoverExit,
      },
      role: ElementRole.physicalBody,
    );

    final second = InteractiveElement(
      id: const ElementId(domain: 'test', localId: 'second'),
      hitBox: Rect.fromCenter(
        center: const Offset(40, 10),
        width: 20,
        height: 20,
      ),
      supportedGestures: const {
        GestureKind.hoverEnter,
        GestureKind.hoverExit,
      },
      role: ElementRole.physicalBody,
    );

    test('emits hoverExit when hover target changes', () {
      final events = <InteractionEvent>[];
      final elements = [first, second];
      final router = GestureRouter(
        onEvent: (event, _) => events.add(event),
      );

      router.routeFromElements(
        elements: elements,
        gesture: GestureKind.hoverEnter,
        screenPosition: const Offset(10, 10),
      );
      router.routeFromElements(
        elements: elements,
        gesture: GestureKind.hoverEnter,
        screenPosition: const Offset(40, 10),
      );

      expect(events, hasLength(3));
      expect(events[0], isA<HoverEvent>());
      expect((events[0] as HoverEvent).isEnter, isTrue);
      expect(events[0].target, first.id);
      expect(events[1], isA<HoverEvent>());
      expect((events[1] as HoverEvent).isEnter, isFalse);
      expect(events[1].target, first.id);
      expect(events[2], isA<HoverEvent>());
      expect((events[2] as HoverEvent).isEnter, isTrue);
      expect(events[2].target, second.id);
    });

    test('clearHover emits hoverExit for current target', () {
      final events = <InteractionEvent>[];
      final router = GestureRouter(
        onEvent: (event, _) => events.add(event),
      );

      router.routeFromElements(
        elements: [first],
        gesture: GestureKind.hoverEnter,
        screenPosition: const Offset(10, 10),
      );
      router.clearHover(screenPosition: const Offset(100, 100));

      expect(events, hasLength(2));
      expect((events[0] as HoverEvent).isEnter, isTrue);
      expect((events[1] as HoverEvent).isEnter, isFalse);
      expect(events[1].target, first.id);
    });

    test('routeToElement emits drag update with delta', () {
      final events = <InteractionEvent>[];
      final dragElement = InteractiveElement(
        id: const ElementId(domain: 'test', localId: 'draggable'),
        hitBox: Rect.fromCenter(
          center: const Offset(10, 10),
          width: 20,
          height: 20,
        ),
        supportedGestures: const {
          GestureKind.dragStart,
          GestureKind.dragUpdate,
          GestureKind.dragEnd,
        },
        role: ElementRole.physicalBody,
      );
      final router = GestureRouter(
        onEvent: (event, _) => events.add(event),
      );

      router.routeToElement(
        element: dragElement,
        gesture: GestureKind.dragUpdate,
        screenPosition: const Offset(15, 12),
        delta: const Offset(5, 2),
      );

      expect(events.single, isA<DragUpdateEvent>());
      final update = events.single as DragUpdateEvent;
      expect(update.target, dragElement.id);
      expect(update.delta, const Offset(5, 2));
      expect(update.localPosition, const Offset(15, 12));
    });
  });
}
