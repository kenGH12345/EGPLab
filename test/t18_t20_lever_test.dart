/// T-18 / T-19 / T-20 lever domain skeleton + solver + result-write tests.
///
/// Coverage:
/// - LeverEquilibriumSystem: balanced / left-heavy / right-heavy / weight on
///   pivot / out-of-range anchor clamp / unequal-arm lever (mechanical
///   advantage demonstration).
/// - LeverResultWriteSystem: resource population from transient component;
///   empty fallback when no beam exists.
/// - LeverDomain: IDomain v2 contract end-to-end (setupSystems / driver /
///   preTick / postTick / buildCanvas).
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:egplab/core/ecs/ecs_index.dart';
import 'package:egplab/domains/lever/lever_domain.dart';
import 'package:egplab/domains/lever/ecs/lever_components.dart';
import 'package:egplab/domains/lever/ecs/lever_systems.dart';
import 'package:egplab/providers/experiment_provider.dart';

void main() {
  group('T-19 LeverEquilibriumSystem physics', () {
    test('symmetric beam with equal weights → balanced', () {
      final world = EcsResourceWorld();
      final beam = world.spawn([
        const LeverBeamComponent(length: 1.0, pivotX: 0.5),
      ]);
      world.spawn([const WeightComponent(mass: 1.0, anchorX: 0.2)]);
      world.spawn([const WeightComponent(mass: 1.0, anchorX: 0.8)]);

      LeverEquilibriumSystem().update(world);

      final r = world.getEntity(beam.id)!.get<LeverResultComponent>();
      expect(r, isNotNull);
      expect(r!.balanceState, 'balanced');
      expect(r.netMoment.abs(), lessThan(1e-9));
      // Each side: 1 kg * 9.8 * 0.3 m = 2.94 N·m.
      expect(r.leftMoment, closeTo(2.94, 1e-9));
      expect(r.rightMoment, closeTo(2.94, 1e-9));
    });

    test('heavier left weight → left_heavy with positive netMoment', () {
      final world = EcsResourceWorld();
      final beam = world.spawn([
        const LeverBeamComponent(length: 1.0, pivotX: 0.5),
      ]);
      world.spawn([const WeightComponent(mass: 2.0, anchorX: 0.2)]);
      world.spawn([const WeightComponent(mass: 1.0, anchorX: 0.8)]);

      LeverEquilibriumSystem().update(world);

      final r = world.getEntity(beam.id)!.get<LeverResultComponent>()!;
      expect(r.balanceState, 'left_heavy');
      expect(r.netMoment, greaterThan(0));
      expect(r.leftMoment, closeTo(2.0 * 9.8 * 0.3, 1e-9));
      expect(r.rightMoment, closeTo(1.0 * 9.8 * 0.3, 1e-9));
    });

    test('heavier right weight → right_heavy with negative netMoment', () {
      final world = EcsResourceWorld();
      final beam = world.spawn([
        const LeverBeamComponent(length: 1.0, pivotX: 0.5),
      ]);
      world.spawn([const WeightComponent(mass: 1.0, anchorX: 0.2)]);
      world.spawn([const WeightComponent(mass: 2.0, anchorX: 0.8)]);

      LeverEquilibriumSystem().update(world);

      final r = world.getEntity(beam.id)!.get<LeverResultComponent>()!;
      expect(r.balanceState, 'right_heavy');
      expect(r.netMoment, lessThan(0));
    });

    test('weight on pivot contributes zero torque', () {
      final world = EcsResourceWorld();
      final beam = world.spawn([
        const LeverBeamComponent(length: 1.0, pivotX: 0.5),
      ]);
      // Only weight is at pivot — no other torque source.
      world.spawn([const WeightComponent(mass: 5.0, anchorX: 0.5)]);

      LeverEquilibriumSystem().update(world);

      final r = world.getEntity(beam.id)!.get<LeverResultComponent>()!;
      expect(r.balanceState, 'balanced');
      expect(r.leftMoment, 0);
      expect(r.rightMoment, 0);
    });

    test('out-of-range anchor is clamped to beam ends', () {
      final world = EcsResourceWorld();
      final beam = world.spawn([
        const LeverBeamComponent(length: 1.0, pivotX: 0.5),
      ]);
      // anchorX = 2.0 falls outside [0, 1] → clamp to 1.0; arm = 0.5.
      world.spawn([const WeightComponent(mass: 1.0, anchorX: 2.0)]);

      LeverEquilibriumSystem().update(world);

      final r = world.getEntity(beam.id)!.get<LeverResultComponent>()!;
      expect(r.rightMoment, closeTo(1.0 * 9.8 * 0.5, 1e-9));
      expect(r.leftMoment, 0);
    });

    test('unequal-arm lever demonstrates mechanical advantage', () {
      // Pivot at 0.2 m: left arm 0.16 (anchor 0.04), right arm 0.64 (anchor
      // 0.84). Lever law m_left · L_left = m_right · L_right balances when
      // mass ratio equals inverse arm ratio: 4 kg × 0.16 = 1 kg × 0.64 →
      // both sides 6.272 N·m. This is the textbook 4× mechanical advantage:
      // 1 kg of effort balances 4 kg of load when the effort sits 4× farther
      // from the pivot.
      final world = EcsResourceWorld();
      final beam = world.spawn([
        const LeverBeamComponent(length: 1.0, pivotX: 0.2),
      ]);
      world.spawn([const WeightComponent(mass: 4.0, anchorX: 0.04)]);
      world.spawn([const WeightComponent(mass: 1.0, anchorX: 0.84)]);

      LeverEquilibriumSystem().update(world);

      final r = world.getEntity(beam.id)!.get<LeverResultComponent>()!;
      expect(
        r.balanceState,
        'balanced',
        reason: '4× lever arm = 4× mass advantage (textbook lever law)',
      );
      expect(r.leftMoment, closeTo(r.rightMoment, 1e-9));
    });

    test('no beam in world → silent no-op', () {
      final world = EcsResourceWorld();
      world.spawn([const WeightComponent(mass: 1.0, anchorX: 0.5)]);

      // Should not throw and should not write any result component.
      LeverEquilibriumSystem().update(world);

      final iter = world.query1<LeverResultComponent>().iterator;
      expect(iter.moveNext(), isFalse);
    });
  });

  group('T-20 LeverResultWriteSystem', () {
    test(
      'packs LeverResultComponent into public LeverSolveResult resource',
      () {
        final world = EcsResourceWorld();
        final beam = world.spawn([
          const LeverBeamComponent(length: 1.0, pivotX: 0.5),
        ]);
        world.spawn([const WeightComponent(mass: 2.0, anchorX: 0.2)]);
        world.spawn([const WeightComponent(mass: 1.0, anchorX: 0.8)]);

        LeverEquilibriumSystem().update(world);
        LeverResultWriteSystem().update(world);

        final result = world.getResource<LeverSolveResult>();
        expect(result, isNotNull);
        expect(result!.balanceState, 'left_heavy');
        expect(result.netMoment, greaterThan(0));
        // tiltDegrees should reflect left-down tilt: netMoment > 0 means left
        // heavy, but canvas.rotate(positive) is clockwise (right side down),
        // so tiltDegrees is NEGATED → negative = left side down.
        expect(result.tiltDegrees, lessThan(0));
        expect(result.tiltDegrees, greaterThanOrEqualTo(-15));
        // Defensive: the resource must include both side torques.
        final transient = world
            .getEntity(beam.id)!
            .get<LeverResultComponent>()!;
        expect(result.leftMoment, transient.leftMoment);
        expect(result.rightMoment, transient.rightMoment);
      },
    );

    test('returns LeverSolveResult.empty() when no beam exists', () {
      final world = EcsResourceWorld();
      world.spawn([const WeightComponent(mass: 1.0, anchorX: 0.5)]);

      LeverResultWriteSystem().update(world);

      final result = world.getResource<LeverSolveResult>();
      expect(result, isNotNull);
      expect(result!.balanceState, 'balanced');
      expect(result.netMoment, 0);
      expect(result.tiltDegrees, 0);
    });

    test('tiltDegrees is clamped to [-45, +45] for extreme imbalance', () {
      // Direct construction with absurd torque → clamp must hold.
      const huge = LeverSolveResult(
        leftMoment: 99999,
        rightMoment: 0,
        netMoment: 99999,
        balanceState: 'left_heavy',
      );
      const huger = LeverSolveResult(
        leftMoment: 0,
        rightMoment: 99999,
        netMoment: -99999,
        balanceState: 'right_heavy',
      );
      // After sign fix: left_heavy → negative tilt, right_heavy → positive
      expect(huge.tiltDegrees, -45.0);
      expect(huger.tiltDegrees, 45.0);
    });
  });

  group('T-18 LeverDomain IDomain v2 contract', () {
    testWidgets('implements IDomain v2 contract end-to-end', (tester) async {
      final world = EcsResourceWorld();
      final domain = LeverDomain();
      expect(domain.name, 'lever');
      expect(domain.componentRegistry, isNotNull);
      expect(domain.analyzer, isNull);

      // setupSystems + driver are wired only after explicit setup.
      domain.setupSystems(world);
      expect(domain.driver, isNotNull);

      // preTick / postTick are no-ops by design (lever has no
      // ConnectionConsumer mixin) — must not throw.
      domain.preTick(world);
      domain.postTick(world);

      // buildCanvas must return a non-null Widget so the IDomain contract
      // is honored even at the placeholder stage.
      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider<ExperimentProvider>(
            create: (_) => ExperimentProvider(),
            child: Builder(builder: (ctx) => domain.buildCanvas(ctx, world)),
          ),
        ),
      );
      expect(find.byType(InteractiveViewer), findsOneWidget);
    });

    test('throws StateError if driver is accessed before setupSystems', () {
      final domain = LeverDomain();
      expect(() => domain.driver, throwsStateError);
    });
  });
}
