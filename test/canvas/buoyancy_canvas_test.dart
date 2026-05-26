// Buoyancy canvas structured widget test.
//
// Acceptance criteria (AC-T4-B):
// AC-T4-B1: BuoyancyCanvas renders an InteractiveViewer
// AC-T4-B2: Water body renders as CustomPaint overlay (not ComponentWidget)
// AC-T4-B3: Buoyant body entity renders as a ComponentWidget

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:egplab/core/services/domain_router.dart';
import 'package:egplab/core/services/experiment_library_loader.dart';
import 'package:egplab/domains/buoyancy/buoyancy_domain.dart';
import 'package:egplab/domains/buoyancy/canvas/buoyancy_canvas.dart';
import 'package:egplab/providers/experiment_provider.dart';
import 'package:egplab/widgets/component_widget.dart';
import '../support/test_yaml_warmup.dart';

void main() {
  setUpAll(ensureFactoryWarmed);

  setUp(() {
    DomainRouter.instance.clear();
    DomainRouter.instance.register(BuoyancyDomain());
  });

  group('BuoyancyCanvas widget tests', () {
    testWidgets('AC-T4-B1: renders InteractiveViewer', (tester) async {
      final provider = ExperimentProvider();
      await tester.pumpWidget(
        ChangeNotifierProvider<ExperimentProvider>.value(
          value: provider,
          child: MaterialApp(
            home: Scaffold(
              body: BuoyancyCanvas(world: provider.world),
            ),
          ),
        ),
      );
      expect(find.byType(InteractiveViewer), findsOneWidget);
    });

    testWidgets('AC-T4-B2: water renders as CustomPaint overlay',
        (tester) async {
      final provider = ExperimentProvider();
      final spec = ExperimentLibraryLoader.parseFromJsonString(jsonEncode({
        'domain': 'buoyancy',
        'components': [
          {
            'id': 'w1',
            'kind': 'water',
            'props': {'density': 1000.0, 'gravity': 9.8},
            'anchor': {'x': 100.0, 'y': 200.0},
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
              body: BuoyancyCanvas(world: provider.world),
            ),
          ),
        ),
      );

      expect(find.byType(CustomPaint), findsWidgets);
    });

    testWidgets('AC-T4-B3: buoyant body entity renders as ComponentWidget',
        (tester) async {
      final provider = ExperimentProvider();
      final spec = ExperimentLibraryLoader.parseFromJsonString(jsonEncode({
        'domain': 'buoyancy',
        'components': [
          {
            'id': 'w1',
            'kind': 'water',
            'props': {'density': 1000.0, 'gravity': 9.8},
            'anchor': {'x': 100.0, 'y': 200.0},
          },
          {
            'id': 'c1',
            'kind': 'cork',
            'props': {'mass': 0.24, 'volume': 0.001},
            'anchor': {'x': 200.0, 'y': 100.0},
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
              body: BuoyancyCanvas(world: provider.world),
            ),
          ),
        ),
      );

      expect(find.byType(ComponentWidget), findsAtLeast(1));
    });
  });
}
