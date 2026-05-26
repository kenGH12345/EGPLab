import 'package:egplab/core/ecs/ecs_index.dart';
import 'package:egplab/core/interactive/interactive.dart';
import 'package:egplab/domains/circuit/canvas/circuit_render_snapshot.dart';
import 'package:egplab/domains/circuit/circuit_domain.dart';
import 'package:egplab/domains/circuit/ecs/circuit_ecs_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CircuitRenderSnapshot InteractiveElementProtocol', () {
    test('discovers switch as controlHandle with tap gesture', () {
      final snapshot = CircuitRenderSnapshot(
        components: [
          ComponentSnapshot(
            id: 1,
            position: const Offset(100, 200),
            kind: ComponentKind.switch_,
          ),
        ],
        wires: const [],
      );

      final elements = snapshot.discoverInteractiveElements();

      expect(elements, hasLength(1));
      expect(elements.first.role, ElementRole.controlHandle);
      expect(elements.first.supportedGestures, contains(GestureKind.tap));
      expect(elements.first.metadata['entityId'], 1);
    });

    test('discovers battery and bulb as physicalBody', () {
      final snapshot = CircuitRenderSnapshot(
        components: [
          ComponentSnapshot(
            id: 2,
            position: const Offset(50, 50),
            kind: ComponentKind.battery,
            voltage: 9.0,
          ),
          ComponentSnapshot(
            id: 3,
            position: const Offset(150, 150),
            kind: ComponentKind.bulb,
            resistance: 10.0,
            brightness: 1.0,
          ),
        ],
        wires: const [],
      );

      final elements = snapshot.discoverInteractiveElements();

      expect(elements, hasLength(2));
      expect(elements.every((e) => e.role == ElementRole.physicalBody), isTrue);
    });
  });

  group('CircuitDomain InteractionHandlerCapable', () {
    test('toggle handler flips SwitchComponent.isOpen', () {
      final domain = CircuitDomain();
      final world = EcsResourceWorld();
      final entity = world.spawn([
        SwitchComponent(isOpen: true),
      ]);

      final registry = HandlerRegistry();
      domain.registerInteractionHandlers(registry);

      final tapEvent = TapEvent(
        target: ElementId(domain: 'circuit', localId: 'switch_${entity.id}'),
        screenPosition: const Offset(100, 200),
        metadata: {'entityId': entity.id},
      );

      final element = InteractiveElement(
        id: ElementId(domain: 'circuit', localId: 'switch_${entity.id}'),
        hitBox: Rect.fromCenter(center: const Offset(100, 200), width: 40, height: 40),
        supportedGestures: {GestureKind.tap},
        role: ElementRole.controlHandle,
        metadata: {'entityId': entity.id},
      );

      final handled = registry.dispatch(world, tapEvent, element);

      expect(handled, isTrue);
      expect(entity.get<SwitchComponent>()!.isOpen, isFalse);
    });

    test('toggle handler returns false when entityId is missing', () {
      final domain = CircuitDomain();
      final world = EcsResourceWorld();
      final registry = HandlerRegistry();
      domain.registerInteractionHandlers(registry);

      final tapEvent = TapEvent(
        target: ElementId(domain: 'circuit', localId: 'switch_999'),
        screenPosition: const Offset(100, 200),
        metadata: {}, // no entityId
      );

      final element = InteractiveElement(
        id: ElementId(domain: 'circuit', localId: 'switch_999'),
        hitBox: Rect.fromCenter(center: const Offset(100, 200), width: 40, height: 40),
        supportedGestures: {GestureKind.tap},
        role: ElementRole.controlHandle,
        metadata: {},
      );

      final handled = registry.dispatch(world, tapEvent, element);

      expect(handled, isFalse);
    });
  });
}