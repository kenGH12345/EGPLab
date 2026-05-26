// Optics canvas structured widget test.
//
// Acceptance criteria (AC-T4-O):
// AC-T4-O1: OpticsCanvas renders an InteractiveViewer
// AC-T4-O2: Light source entity is present after assembly
// AC-T4-O3: Mirror entity is present after assembly

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:egplab/core/services/domain_router.dart';
import 'package:egplab/core/services/experiment_library_loader.dart';
import 'package:egplab/domains/optics/canvas/optics_canvas.dart';
import 'package:egplab/domains/optics/ecs/optics_components.dart';
import 'package:egplab/domains/optics/optics_domain.dart';
import 'package:egplab/providers/experiment_provider.dart';
import '../support/test_yaml_warmup.dart';

void main() {
  setUpAll(ensureFactoryWarmed);

  setUp(() {
    DomainRouter.instance.clear();
    DomainRouter.instance.register(OpticsDomain());
  });

  group('OpticsCanvas widget tests', () {
    testWidgets('AC-T4-O1: renders InteractiveViewer', (tester) async {
      final provider = ExperimentProvider();
      await tester.pumpWidget(
        ChangeNotifierProvider<ExperimentProvider>.value(
          value: provider,
          child: MaterialApp(
            home: Scaffold(
              body: OpticsCanvas(world: provider.world),
            ),
          ),
        ),
      );
      expect(find.byType(InteractiveViewer), findsOneWidget);
    });

    testWidgets('AC-T4-O2: light source entity renders after assembly',
        (tester) async {
      final provider = ExperimentProvider();
      final spec = ExperimentLibraryLoader.parseFromJsonString(jsonEncode({
        'domain': 'optics',
        'components': [
          {
            'id': 'ls1',
            'kind': 'light_source',
            'props': {'directionDeg': 30.0, 'maxDistance': 800.0},
            'anchor': {'x': 100.0, 'y': 300.0},
          },
        ],
        'connections': [],
      }));
      provider.loadAssembly(spec);

      await tester.pumpWidget(
        ChangeNotifierProvider<ExperimentProvider>.value(
          value: provider,
          child: MaterialApp(
            home: Scaffold(
              body: OpticsCanvas(world: provider.world),
            ),
          ),
        ),
      );

      final lights = provider.world.query1<LightSourceComponent>();
      expect(lights.length, 1, reason: 'Should have 1 light source entity');
    });

    testWidgets('AC-T4-O3: mirror entity renders after assembly',
        (tester) async {
      final provider = ExperimentProvider();
      final spec = ExperimentLibraryLoader.parseFromJsonString(jsonEncode({
        'domain': 'optics',
        'components': [
          {
            'id': 'ls1',
            'kind': 'light_source',
            'props': {'directionDeg': 45.0, 'maxDistance': 800.0},
            'anchor': {'x': 100.0, 'y': 300.0},
          },
          {
            'id': 'm1',
            'kind': 'mirror',
            'props': {'x1': 400.0, 'y1': 100.0, 'x2': 400.0, 'y2': 500.0},
            'anchor': {'x': 400.0, 'y': 300.0},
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
              body: OpticsCanvas(world: provider.world),
            ),
          ),
        ),
      );

      final mirrors = provider.world.query1<MirrorComponent>();
      expect(mirrors.length, 1, reason: 'Should have 1 mirror entity');
    });
  });
}
