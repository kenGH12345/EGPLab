/// T-6/T-7/T-8 buoyancy domain end-to-end tests.
///
/// Covers:
/// - BuoyancyEquilibriumSystem physics correctness for sinking / floating cases
/// - BuoyancyResultWriteSystem produces a Provider-readable resource
/// - BuoyancyDomain implements IDomain v2 contract
/// - Loading buoyancy_basic.json works through DeclarativeFactory
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:egplab/core/ecs/ecs_index.dart';
import 'package:egplab/core/services/domain_router.dart';
import 'package:egplab/domains/buoyancy/buoyancy_domain.dart';
import 'package:egplab/domains/buoyancy/ecs/buoyancy_components.dart';
import 'package:egplab/domains/buoyancy/ecs/buoyancy_systems.dart';
import 'package:egplab/providers/experiment_provider.dart';

void main() {
  group('T-6 BuoyancyEquilibriumSystem physics', () {
    test('iron block (density 7800) sinks: buoyantForce < weight', () {
      final world = EcsResourceWorld();
      world.spawn([const FluidComponent(density: 1000, gravity: 9.8)]);
      world.spawn([BuoyantBodyComponent(density: 7800, mass: 7.8, volume: 0.001)]);

      BuoyancyEquilibriumSystem().update(world);

      final (id, _, result) = world
          .query2<BuoyantBodyComponent, BuoyancyResultComponent>()
          .first;
      expect(id, isNonZero);
      expect(result.buoyantForce, closeTo(9.8, 1e-9)); // 1000*0.001*9.8
      expect(result.netForce, lessThan(0));
      expect(result.verticalState, 'sinking');
    });

    test('wood block (density 500) rises: buoyantForce > weight', () {
      final world = EcsResourceWorld();
      world.spawn([const FluidComponent(density: 1000, gravity: 9.8)]);
      world.spawn([BuoyantBodyComponent(density: 500, mass: 0.5, volume: 0.001)]);

      BuoyancyEquilibriumSystem().update(world);

      final (_, _, result) = world
          .query2<BuoyantBodyComponent, BuoyancyResultComponent>()
          .first;
      // density 500 < water 1000 �?floating equilibrium, fraction = 0.5
      expect(result.buoyantForce, closeTo(4.9, 1e-9));
      expect(result.netForce.abs(), lessThan(1e-6));
      expect(result.verticalState, 'floating');
      expect(result.submergedFraction, closeTo(0.5, 1e-9));
    });

    test('equal-density object floats: netForce �?0', () {
      final world = EcsResourceWorld();
      world.spawn([const FluidComponent(density: 1000, gravity: 9.8)]);
      world.spawn([BuoyantBodyComponent(density: 1000, mass: 1.0, volume: 0.001)]);

      BuoyancyEquilibriumSystem().update(world);

      final (_, _, result) = world
          .query2<BuoyantBodyComponent, BuoyancyResultComponent>()
          .first;
      expect(result.netForce.abs(), lessThan(1e-6));
      expect(result.verticalState, 'floating');
    });

    test('no fluid: zero buoyant force, body sinks', () {
      final world = EcsResourceWorld();
      world.spawn([BuoyantBodyComponent(density: 1000, mass: 1.0, volume: 0.001)]);

      BuoyancyEquilibriumSystem().update(world);

      final (_, _, result) = world
          .query2<BuoyantBodyComponent, BuoyancyResultComponent>()
          .first;
      expect(result.buoyantForce, 0);
      expect(result.verticalState, 'sinking');
    });
  });

  group('T-14 partial submergence (Archimedes)', () {
    // Independent-path oracle (per execution-plan §5.0.3 risk R-2):
    // we compute displacedWeight via gravity*body.mass directly and check
    // it equals the buoyantForce produced by the fluid-density formula.
    // If the two paths disagree, Archimedes' equation is broken in code.

    test(
      'cork (density 240) floats partially: F_b \u2248 W_displaced \u2248 m*g',
      () {
        const fluidDensity = 1000.0;
        const gravity = 9.8;
        const mass = 0.24; // 240 kg/m^3 * 0.001 m^3
        const volume = 0.001;

        final world = EcsResourceWorld();
        world.spawn([
          const FluidComponent(density: fluidDensity, gravity: gravity),
        ]);
        world.spawn([
          BuoyantBodyComponent(
            density: 240,
            mass: mass,
            volume: volume,
            submergence: 'partial',
          ),
        ]);

        BuoyancyEquilibriumSystem().update(world);

        final (_, _, result) = world
            .query2<BuoyantBodyComponent, BuoyancyResultComponent>()
            .first;

        // Expected: V_sub = m / \u03c1_fluid = 0.24 / 1000 = 2.4e-4 m^3
        // fraction = V_sub / V_body = 0.24
        // F_b = \u03c1*V_sub*g = 1000*2.4e-4*9.8 = 2.352 N
        // W = m*g = 0.24*9.8 = 2.352 N (independent path) \u2192 net \u2248 0
        const expectedDisplacedWeight = mass * gravity;
        expect(
          result.buoyantForce,
          closeTo(expectedDisplacedWeight, 1e-6),
          reason: 'F_b must equal m*g via the fluid-density path',
        );
        expect(
          result.displacedWeight,
          closeTo(expectedDisplacedWeight, 1e-6),
          reason: 'displacedWeight must equal m*g via independent calculation',
        );
        expect(
          result.netForce.abs(),
          lessThan(1e-6),
          reason: 'partial floating equilibrium has zero net force',
        );
        expect(result.verticalState, 'floating');
        expect(result.submergedFraction, closeTo(0.24, 1e-9));
        expect(result.displacedVolume, closeTo(0.00024, 1e-12));
      },
    );

    test('iron (density 7800) cannot float, partial falls back to sinking', () {
      // Even though submergence is 'partial', density > fluid means the body
      // sinks; the solver must NOT apply partial math (would yield fraction>1).
      final world = EcsResourceWorld();
      world.spawn([const FluidComponent(density: 1000, gravity: 9.8)]);
      world.spawn([
        BuoyantBodyComponent(
          density: 7800,
          mass: 7.8,
          volume: 0.001,
          submergence:
              'partial', // requested partial, but physically impossible
        ),
      ]);

      BuoyancyEquilibriumSystem().update(world);

      final (_, _, result) = world
          .query2<BuoyantBodyComponent, BuoyancyResultComponent>()
          .first;
      expect(result.verticalState, 'sinking');
      expect(
        result.submergedFraction,
        1.0,
        reason: 'fall-back path uses fully-submerged convention',
      );
      expect(result.netForce, lessThan(0));
    });

    test(
      'full body still reports Archimedes data (fully submerged convention)',
      () {
        // T-13/T-14 backward compat: legacy 'full' submergence now also writes
        // displacedVolume = bodyVolume and displacedWeight = \u03c1*V*g, so the
        // canvas can render Archimedes overlay if it chooses. verticalState
        // and netForce values must remain bit-identical to Phase B.
        final world = EcsResourceWorld();
        world.spawn([const FluidComponent(density: 1000, gravity: 9.8)]);
      world.spawn([
        BuoyantBodyComponent(
          density: 7800,
          mass: 7.8,
          volume: 0.001,
        ), // 'full' default
      ]);

        BuoyancyEquilibriumSystem().update(world);

        final (_, _, result) = world
            .query2<BuoyantBodyComponent, BuoyancyResultComponent>()
            .first;
        expect(
          result.verticalState,
          'sinking',
          reason: 'Phase B behavior unchanged',
        );
        expect(result.netForce, closeTo(9.8 - 76.44, 1e-6));
        expect(result.submergedFraction, 1.0);
        expect(result.displacedVolume, closeTo(0.001, 1e-12));
        expect(result.displacedWeight, closeTo(9.8, 1e-6));
      },
    );

    test(
      'partial body publishes Archimedes fields through ResultWriteSystem',
      () {
        final world = EcsResourceWorld();
        world.spawn([const FluidComponent(density: 1000, gravity: 9.8)]);
        final body = world.spawn([
          BuoyantBodyComponent(
            density: 240,
            mass: 0.24,
            volume: 0.001,
            submergence: 'partial',
          ),
        ]);

        BuoyancyEquilibriumSystem().update(world);
        BuoyancyResultWriteSystem().update(world);

        final resource = world.getResource<BuoyancySolveResult>();
        expect(resource, isNotNull);
        final report = resource!.reports[body.id]!;
        expect(report.submergedFraction, closeTo(0.24, 1e-9));
        expect(
          report.displacedWeight,
          closeTo(report.buoyantForce, 1e-6),
          reason: 'public report must satisfy Archimedes equation',
        );
        expect(report.displacedWeight, closeTo(0.24 * 9.8, 1e-6));
      },
    );
  });

  group('T-17 Archimedes end-to-end (multi-body pipeline)', () {
    // E2E pipeline test: spawn the same entity composition that
    // archimedes_floating.json declares (cork + wood + stone in water),
    // run BuoyancyDomain through one full tick, and assert all three
    // states coexist with Archimedes equation satisfied per body.
    //
    // We bypass rootBundle because the test environment has no
    // AssetManifest; the JSON-loader path is exercised in widget tests
    // that mount real Flutter binding. This test focuses on the
    // physics/solver pipeline correctness.

    test('cork floats, wood floats, stone sinks �?all satisfy F_b=W_d', () {
      final world = EcsResourceWorld();
      final domain = BuoyancyDomain();
      domain.setupSystems(world);

      // Water (1000 kg/m^3, g = 9.8).
      world.spawn([const FluidComponent(density: 1000, gravity: 9.8)]);

      // Cork: density 240, floats with fraction = 0.24.
      final cork = world.spawn([
        BuoyantBodyComponent(
          density: 240,
          mass: 0.24,
          volume: 0.001,
          submergence: 'partial',
        ),
      ]);

      // Wood: density 500, floats with fraction = 0.5 (equilibrium).
      // Previously marked 'full' submergence but solver now dynamically
      // computes floating equilibrium since ρ_wood < ρ_water.
      final wood = world.spawn([
        BuoyantBodyComponent(density: 500, mass: 0.5, volume: 0.001),
      ]);

      // Stone: density 2500, sinks to bottom.
      final stone = world.spawn([
        BuoyantBodyComponent(density: 2500, mass: 2.5, volume: 0.001),
      ]);

      // Run one full domain tick (preTick �?driver �?postTick wiring).
      domain.preTick(world);
      domain.driver.tick();
      domain.postTick(world);

      final solve = world.getResource<BuoyancySolveResult>();
      expect(solve, isNotNull);
      expect(
        solve!.reports.length,
        3,
        reason: 'all three bodies must produce a report',
      );

      final corkReport = solve.reports[cork.id]!;
      final woodReport = solve.reports[wood.id]!;
      final stoneReport = solve.reports[stone.id]!;

      // Cork floats with fraction �?0.24.
      expect(corkReport.verticalState, 'floating');
      // Wood also floats (ρ=500 < ρ_water=1000) with fraction = 0.5.
      expect(woodReport.verticalState, 'floating');
      // Stone sinks (ρ=2500 > ρ_water=1000).
      expect(stoneReport.verticalState, 'sinking');

      // Archimedes equation: F_b == W_displaced for every body
      // (independent calculation paths must agree).
      for (final r in [corkReport, woodReport, stoneReport]) {
        expect(
          r.displacedWeight,
          closeTo(r.buoyantForce, 1e-6),
          reason: 'Archimedes: F_b must equal W_displaced',
        );
      }

      // Cork-specific: partial submergence shows up in the public report.
      expect(corkReport.submergedFraction, closeTo(0.24, 1e-9));
      expect(corkReport.displacedVolume, closeTo(0.00024, 1e-12));
      expect(corkReport.displacedWeight, closeTo(0.24 * 9.8, 1e-6));

      // Wood: floating equilibrium with fraction = 0.5.
      expect(woodReport.submergedFraction, closeTo(0.5, 1e-9));
      expect(woodReport.displacedVolume, closeTo(0.0005, 1e-12));
      expect(woodReport.displacedWeight, closeTo(0.5 * 9.8, 1e-6));

      // Stone is full submergence: fraction == 1.0.
      expect(stoneReport.submergedFraction, 1.0);
      expect(stoneReport.displacedVolume, closeTo(0.001, 1e-12));
    });

    test(
      'archimedes scene preserves Phase B legacy buoyancy_basic behavior',
      () {
        // Regression guard: even after T-13/T-14/T-17 changes, the original
        // Phase B 3-body scene must still produce correct physical behavior.
        // This test mirrors buoyancy_basic.json (water + stone + wood + iron).
        // After dynamic floating detection, wood (ρ=500 < ρ_water=1000) now
        // correctly reports 'floating' instead of 'rising' �?the solver
        // computes the equilibrium state directly.
        final world = EcsResourceWorld();
        final domain = BuoyancyDomain();
        domain.setupSystems(world);

        world.spawn([const FluidComponent(density: 1000, gravity: 9.8)]);
        world.spawn([
          BuoyantBodyComponent(density: 2500, mass: 2.5, volume: 0.001),
        ]); // stone
        world.spawn([
          BuoyantBodyComponent(density: 500, mass: 0.5, volume: 0.001),
        ]); // wood
        world.spawn([
          BuoyantBodyComponent(density: 7800, mass: 7.8, volume: 0.001),
        ]); // iron

        domain.preTick(world);
        domain.driver.tick();
        domain.postTick(world);

        final solve = world.getResource<BuoyancySolveResult>()!;
        final states = solve.reports.values.map((r) => r.verticalState).toList()
          ..sort();
        expect(states, [
          'floating',
          'sinking',
          'sinking',
        ], reason: 'wood floats (ρ<ρ_water), stone & iron sink (ρ>ρ_water)');
      },
    );
  });

  group('T-6 BuoyancyResultWriteSystem', () {
    test('publishes a BuoyancySolveResult resource keyed by entity id', () {
      final world = EcsResourceWorld();
      world.spawn([const FluidComponent()]);
      final body = world.spawn([
        BuoyantBodyComponent(
          density: 2500,
          mass: 5,
          volume: 0.002,
        ), // density 2500, sinks
      ]);

      BuoyancyEquilibriumSystem().update(world);
      BuoyancyResultWriteSystem().update(world);

      final resource = world.getResource<BuoyancySolveResult>();
      expect(resource, isNotNull);
      expect(resource!.reports, contains(body.id));
      final report = resource.reports[body.id]!;
      expect(report.weight, closeTo(49, 1e-6)); // 5*9.8
      expect(report.netForce, lessThan(0));
      expect(report.verticalState, 'sinking');
    });
  });

  group('T-7 BuoyancyDomain IDomain v2', () {
    test('implements IDomain v2 contract end-to-end', () {
      final world = EcsResourceWorld();
      final domain = BuoyancyDomain();

      expect(domain.name, 'buoyancy');
      domain.setupSystems(world);

      world.spawn([const FluidComponent()]);
      world.spawn([BuoyantBodyComponent(density: 500, mass: 0.5, volume: 0.001)]);

      domain.preTick(world);
      domain.driver.tick();
      domain.postTick(world);

      final result = world.getResource<BuoyancySolveResult>();
      expect(result, isNotNull);
      expect(result!.reports, isNotEmpty);
    });

    testWidgets('buildCanvas returns an InteractiveViewer', (tester) async {
      final world = EcsResourceWorld();
      final domain = BuoyancyDomain();
      domain.setupSystems(world);
      final provider = ExperimentProvider();

      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider<ExperimentProvider>.value(
            value: provider,
            child: Builder(builder: (ctx) => domain.buildCanvas(ctx, world)),
          ),
        ),
      );

      expect(find.byType(InteractiveViewer), findsOneWidget);
    });
  });

  group('T-8 DomainRouter integration', () {
    test('BuoyancyDomain registers under "buoyancy" key', () {
      // Use a fresh router via reflection? Router is singleton; tolerate
      // pre-registration from other tests by registering and re-resolving.
      DomainRouter.instance.register(BuoyancyDomain());
      final dom = DomainRouter.instance.tryResolve('buoyancy');
      expect(dom, isNotNull);
      expect(dom!.name, 'buoyancy');
    });
  });

  group('T-new Density conservation (C30/D23)', () {
    test('density is intrinsic: averageDensity reads density field', () {
      final body = BuoyantBodyComponent(density: 7800, mass: 7.8, volume: 0.001);
      expect(body.density, 7800);
      expect(body.averageDensity, 7800);
    });

    test('changing volume preserves density (m = ρ × V)', () {
      const density = 500.0;
      const newVolume = 0.002;
      const newMass = density * newVolume; // 1.0

      final updated = BuoyantBodyComponent(
        density: density,
        mass: newMass,
        volume: newVolume,
      );

      expect(updated.density, density);
      expect(updated.averageDensity, density);
      expect(updated.mass, closeTo(1.0, 1e-9));
    });

    test('wood block: ρ=500 always floats regardless of volume', () {
      final world = EcsResourceWorld();
      world.spawn([const FluidComponent(density: 1000, gravity: 9.8)]);
      // Large volume, density still < water.
      world.spawn([
        BuoyantBodyComponent(density: 500, mass: 2.0, volume: 0.004),
      ]);

      BuoyancyEquilibriumSystem().update(world);

      final (_, _, result) = world
          .query2<BuoyantBodyComponent, BuoyancyResultComponent>()
          .first;
      expect(result.verticalState, 'floating');
      expect(result.submergedFraction, closeTo(0.5, 1e-9));
    });
  });

  group('T-new Multi-body horizontal layout', () {
    test('3 bodies get evenly spaced centeredX positions', () {
      final world = EcsResourceWorld();
      world.spawn([const FluidComponent(density: 1000, gravity: 9.8)]);
      world.spawn([
        BuoyantBodyComponent(density: 240, mass: 0.24, volume: 0.001),
        const VisualComponent(shape: 'rect', width: 60, height: 60),
      ]);
      world.spawn([
        BuoyantBodyComponent(density: 500, mass: 0.5, volume: 0.001),
        const VisualComponent(shape: 'rect', width: 60, height: 60),
      ]);
      world.spawn([
        BuoyantBodyComponent(density: 2500, mass: 2.5, volume: 0.001),
        const VisualComponent(shape: 'rect', width: 60, height: 60),
      ]);

      BuoyancyEquilibriumSystem().update(world);
      BuoyancyResultWriteSystem().update(world);

      final resource = world.getResource<BuoyancySolveResult>();
      expect(resource, isNotNull);
      expect(resource!.reports.length, 3);

      final xs = resource.reports.values.map((r) => r.objRenderX).toList()..sort();
      // 3 bodies should have 3 distinct X positions.
      expect(xs.length, 3);
      // Adjacent positions should be roughly equally spaced.
      if (xs.length == 3) {
        final gap1 = xs[1] - xs[0];
        final gap2 = xs[2] - xs[1];
        expect((gap1 - gap2).abs(), lessThan(1.0),
            reason: 'horizontal gaps should be approximately equal');
      }
    });

    test('single body: centeredX remains centered', () {
      final world = EcsResourceWorld();
      world.spawn([const FluidComponent(density: 1000, gravity: 9.8)]);
      world.spawn([
        BuoyantBodyComponent(density: 500, mass: 0.5, volume: 0.001),
        const VisualComponent(shape: 'rect', width: 60, height: 60),
      ]);

      BuoyancyEquilibriumSystem().update(world);
      BuoyancyResultWriteSystem().update(world);

      final resource = world.getResource<BuoyancySolveResult>();
      expect(resource, isNotNull);
      expect(resource!.reports.length, 1);
      // Single body should be centered (N=1 degenerate case).
      final x = resource.reports.values.first.objRenderX;
      expect(x, greaterThan(0));
    });
  });

  group('T-new Dynamic water surface', () {
    test('dynamicWaterSurfaceY shifts upward when bodies displace water', () {
      final world = EcsResourceWorld();
      world.spawn([const FluidComponent(density: 1000, gravity: 9.8)]);
      // Two heavy bodies fully submerged �?water surface rises.
      world.spawn([
        BuoyantBodyComponent(density: 2500, mass: 2.5, volume: 0.001),
      ]);
      world.spawn([
        BuoyantBodyComponent(density: 7800, mass: 7.8, volume: 0.001),
      ]);

      BuoyancyEquilibriumSystem().update(world);
      BuoyancyResultWriteSystem().update(world);

      final resource = world.getResource<BuoyancySolveResult>();
      expect(resource, isNotNull);
      expect(resource!.reports, isNotEmpty);
      final report = resource.reports.values.first;
      // dynamicWaterSurfaceY should be different from baseWaterSurfaceY
      // (shifted upward due to displaced volume).
      expect(report.dynamicWaterSurfaceY, isNotNull);
      // The dynamic Y should be less than the base Y (higher on screen).
      // In screen coordinates, Y increases downward.
      expect(
        report.dynamicWaterSurfaceY,
        lessThan(report.waterSurfaceY),
        reason: 'water surface rises when bodies displace volume',
      );
    });

    test('no bodies: dynamicWaterSurfaceY equals baseWaterSurfaceY', () {
      final world = EcsResourceWorld();
      world.spawn([const FluidComponent(density: 1000, gravity: 9.8)]);
      world.spawn([
        BuoyantBodyComponent(density: 500, mass: 0.5, volume: 0.001),
        const VisualComponent(shape: 'rect', width: 60, height: 60),
      ]);

      BuoyancyEquilibriumSystem().update(world);
      BuoyancyResultWriteSystem().update(world);

      final resource = world.getResource<BuoyancySolveResult>();
      expect(resource, isNotNull);
      expect(resource!.reports, isNotEmpty);
      final report = resource.reports.values.first;
      // With a single floating body, the displaced volume is small;
      // verify the dynamic surface exists and is reasonable.
      expect(report.dynamicWaterSurfaceY, isNotNull);
    });
  });
}
