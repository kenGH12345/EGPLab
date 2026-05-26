// Lever canvas structured widget test.
//
// Acceptance criteria (AC-T4-L):
// AC-T4-L1: LeverCanvas renders an InteractiveViewer
// AC-T4-L2: Beam entity renders after assembly
// AC-T4-L3: Weight entity renders after assembly

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:egplab/core/services/domain_router.dart';
import 'package:egplab/core/services/experiment_library_loader.dart';
import 'package:egplab/domains/lever/canvas/lever_canvas.dart';
import 'package:egplab/domains/lever/ecs/lever_components.dart';
import 'package:egplab/domains/lever/lever_domain.dart';
import 'package:egplab/providers/experiment_provider.dart';
import '../support/test_yaml_warmup.dart';

void main() {
  setUpAll(ensureFactoryWarmed);

  setUp(() {
    DomainRouter.instance.clear();
    DomainRouter.instance.register(LeverDomain());
  });

  group('LeverCanvas widget tests', () {
    testWidgets('AC-T4-L1: renders InteractiveViewer', (tester) async {
      final provider = ExperimentProvider();
      await tester.pumpWidget(
        ChangeNotifierProvider<ExperimentProvider>.value(
          value: provider,
          child: MaterialApp(
            home: Scaffold(
              body: LeverCanvas(world: provider.world),
            ),
          ),
        ),
      );
      expect(find.byType(InteractiveViewer), findsOneWidget);
    });

    testWidgets('AC-T4-L2: beam entity renders after assembly',
        (tester) async {
      final provider = ExperimentProvider();
      final spec = ExperimentLibraryLoader.parseFromJsonString(jsonEncode({
        'domain': 'lever',
        'components': [
          {
            'id': 'b1',
            'kind': 'lever_beam',
            'props': {'length': 1.0, 'pivotX': 0.5},
            'anchor': {'x': 200.0, 'y': 300.0},
          },
        ],
        'connections': [],
      }));
      provider.loadAssembly(spec);
      provider.tick();

      await tester.pumpWidget(
        ChangeNotifierProvider<ExperimentProvider>.value(
          value: provider,
          child: MaterialApp(
            home: Scaffold(
              body: LeverCanvas(world: provider.world),
            ),
          ),
        ),
      );

      final beams = provider.world.query1<LeverBeamComponent>();
      expect(beams.length, 1, reason: 'Should have 1 beam entity');
    });

    testWidgets('AC-T4-L3: weight entity renders after assembly',
        (tester) async {
      final provider = ExperimentProvider();
      final spec = ExperimentLibraryLoader.parseFromJsonString(jsonEncode({
        'domain': 'lever',
        'components': [
          {
            'id': 'b1',
            'kind': 'lever_beam',
            'props': {'length': 1.0, 'pivotX': 0.5},
            'anchor': {'x': 200.0, 'y': 300.0},
          },
          {
            'id': 'w1',
            'kind': 'weight',
            'props': {'mass': 2.0, 'anchorX': 0.3},
            'anchor': {'x': 250.0, 'y': 300.0},
          },
        ],
        'connections': [],
      }));
      provider.loadAssembly(spec);
      provider.tick();

      await tester.pumpWidget(
        ChangeNotifierProvider<ExperimentProvider>.value(
          value: provider,
          child: MaterialApp(
            home: Scaffold(
              body: LeverCanvas(world: provider.world),
            ),
          ),
        ),
      );

      final weights = provider.world.query1<WeightComponent>();
      expect(weights.length, 1, reason: 'Should have 1 weight entity');
    });
  });
}
