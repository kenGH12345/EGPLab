/// T-2 preTick equivalence test — CircuitDomain.preTick must behave exactly
/// like the legacy ExperimentProvider.tick() line:
/// `dom.overloadSystem.clearManualPowers()`.
///
/// Guards against R-1 (Assumption A: preTick == clearManualPowers).
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:egplab/core/ecs/ecs_index.dart';
import 'package:egplab/domains/circuit/circuit_domain.dart';
import 'package:egplab/providers/experiment_provider.dart';

void main() {
  group('T-2: CircuitDomain IDomain v2', () {
    test('preTick clears previously injected manual powers', () {
      final world = EcsResourceWorld();
      final domain = CircuitDomain();
      domain.setupSystems(world);

      domain.overloadSystem.setPowerResults({1: 12.5, 2: 30.0});
      expect(domain.overloadSystem.perEntityPower, isNotEmpty);

      domain.preTick(world);

      expect(
        domain.overloadSystem.perEntityPower,
        isEmpty,
        reason: 'preTick must call clearManualPowers under the hood',
      );
    });

    test('postTick default is a no-op and does not touch world state', () {
      final world = EcsResourceWorld();
      final domain = CircuitDomain();
      domain.setupSystems(world);

      domain.overloadSystem.setPowerResults({1: 7.0});
      final before = Map<int, double>.from(
        domain.overloadSystem.perEntityPower,
      );

      domain.postTick(world);

      expect(
        domain.overloadSystem.perEntityPower,
        before,
        reason: 'postTick must not mutate overload power map',
      );
    });

    test('driver is available after setupSystems', () {
      final world = EcsResourceWorld();
      final domain = CircuitDomain();
      domain.setupSystems(world);

      expect(domain.driver, isNotNull);
    });

    testWidgets('buildCanvas returns a non-null widget', (tester) async {
      final world = EcsResourceWorld();
      final domain = CircuitDomain();
      domain.setupSystems(world);
      final provider = ExperimentProvider();

      final widget = Builder(
        builder: (context) => domain.buildCanvas(context, world),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider<ExperimentProvider>.value(
            value: provider,
            child: widget,
          ),
        ),
      );

      // Canvas mounts an InteractiveViewer once Consumer rebuilds.
      expect(find.byType(InteractiveViewer), findsOneWidget);
    });
  });
}
