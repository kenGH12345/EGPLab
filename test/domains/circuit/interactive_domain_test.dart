import 'package:egplab/core/contracts/interactive_domain.dart';
import 'package:egplab/core/ecs/ecs_index.dart';
import 'package:egplab/domains/circuit/circuit_domain.dart';
import 'package:egplab/domains/circuit/ecs/circuit_ecs_index.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CircuitDomain interactive capability', () {
    test('rejects unknown action and missing switch targets', () {
      final domain = CircuitDomain();
      final world = EcsResourceWorld();
      final interactive = domain as IInteractiveDomain;

      expect(interactive.dispatchInteraction(world, 'unknown'), isFalse);
      expect(interactive.dispatchInteraction(world, 'toggle'), isFalse);
    });

    test('toggles SwitchComponent for a valid target', () {
      final domain = CircuitDomain();
      final world = EcsResourceWorld();
      final entity = world.spawn([SwitchComponent(isOpen: true)]);
      final interactive = domain as IInteractiveDomain;

      final handled = interactive.dispatchInteraction(
        world,
        'toggle',
        target: entity.id,
      );

      expect(handled, isTrue);
      expect(entity.get<SwitchComponent>()!.isOpen, isFalse);
    });

    test('returns empty snapshot when no solve result exists', () {
      final domain = CircuitDomain();
      final world = EcsResourceWorld();
      final interactive = domain as IInteractiveDomain;

      expect(interactive.snapshotResult(world), isEmpty);
    });

    test('returns node voltages and per-component values from solve result', () {
      final domain = CircuitDomain();
      final world = EcsResourceWorld();
      world.setResource(
        SolveResultResource(
          voltages: const [5.0],
          nodeVoltages: const {'0': 0.0, 'n1': 5.0},
          perComponent: const {
            7: (voltage: 5.0, current: 0.5, power: 2.5),
          },
        ),
      );
      final interactive = domain as IInteractiveDomain;

      final snapshot = interactive.snapshotResult(world);

      expect(snapshot['voltages'], [5.0]);
      expect(snapshot['nodeVoltages'], {'0': 0.0, 'n1': 5.0});
      expect(snapshot['perComponentVoltage'], {7: 5.0});
      expect(snapshot['perComponentCurrent'], {7: 0.5});
      expect(snapshot['perComponentPower'], {7: 2.5});
    });
  });
}
