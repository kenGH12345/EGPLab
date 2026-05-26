import 'dart:math' as math;

import 'package:egplab/core/interactive/interactive.dart';
import 'package:egplab/domains/buoyancy/canvas/buoyancy_render_snapshot.dart';
import 'package:egplab/domains/buoyancy/ecs/buoyancy_components.dart';
import 'package:egplab/domains/lever/canvas/lever_render_snapshot.dart';
import 'package:egplab/domains/lever/ecs/lever_systems.dart';
import 'package:egplab/domains/optics/canvas/optics_render_snapshot.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Interactive render snapshots', () {
    test('buoyancy body hitBox is centered on rendered widget bounds', () {
      const snapshot = BuoyancyRenderSnapshot(
        waterSurfaceY: 200,
        sceneConfig: BuoyancySceneConfig(),
        bodies: [
          BuoyantBodySnapshot(
            id: 7,
            position: Offset(100, 200),
            width: 64,
            height: 40,
            buoyantForce: 12,
            weight: 10,
            verticalState: 'floating',
          ),
        ],
      );

      final element = snapshot.discoverInteractiveElements().single;

      expect(element.hitBox.center, const Offset(132, 220));
      expect(element.hitBox.contains(const Offset(132, 220)), isTrue);
      expect(element.metadata['entityId'], 7);
    });

    test('lever elements use system render reports instead of physical meter coordinates', () {
      const snapshot = LeverRenderSnapshot(
        entities: [
          LeverEntitySnapshot(
            id: 1,
            kind: LeverComponentKind.beam,
            length: 2,
            pivotX: 0.5,
          ),
          LeverEntitySnapshot(
            id: 2,
            kind: LeverComponentKind.weight,
            mass: 3,
            anchorX: 0.75,
          ),
        ],
        tiltDegrees: 0,
        balanceState: 'balanced',
        leftMoment: 0,
        rightMoment: 0,
        netMoment: 0,
        beamReport: BeamReport(
          leftEndOffset: -240,
          rightEndOffset: 720,
          lengthM: 2,
          pivotXM: 0.5,
        ),
        weightReports: [
          WeightReport(
            id: 2,
            clampedAnchorM: 0.75,
            xOnBeam: 120,
            weightSide: 32,
            arrowLength: 20,
            mass: 3,
          ),
        ],
        sceneConfig: LeverSceneConfig(
          pivotScreenX: 400,
          baselineY: 300,
          ropeLength: 30,
        ),
        tiltRadians: 0,
      );

      final elements = snapshot.discoverInteractiveElements();
      final beam = elements.firstWhere((e) => e.id.localId == 'beam_1');
      final weight = elements.firstWhere((e) => e.id.localId == 'weight_2');

      expect(beam.hitBox.center, const Offset(640, 300));
      expect(weight.hitBox.center, const Offset(520, 346));
      expect(weight.hitBox.contains(const Offset(520, 346)), isTrue);
      expect(weight.hitBox.contains(const Offset(0.75, -30)), isFalse);
      expect(weight.supportedGestures, contains(GestureKind.dragStart));
    });

    test('optics exposes refractive surfaces as stable interactive reference lines', () {
      const snapshot = OpticsRenderSnapshot(
        lightSources: [],
        segments: [],
        mirrors: [
          RaySegmentSnapshot(
            entityId: 3,
            x1: 100,
            y1: 200,
            x2: 220,
            y2: 200,
            kind: 'mirror',
          ),
        ],
        refractive: [
          RaySegmentSnapshot(
            entityId: 4,
            x1: 300,
            y1: 250,
            x2: 420,
            y2: 250,
            kind: 'refractive',
          ),
        ],
        totalInternalReflection: false,
      );

      final elements = snapshot.discoverInteractiveElements();
      final mirror = elements.firstWhere((e) => e.id.localId == 'mirror_3');
      final refractive = elements.firstWhere((e) => e.id.localId == 'refractive_4');

      expect(elements, hasLength(2));
      expect(mirror.metadata['entityId'], 3);
      expect(refractive.metadata['entityId'], 4);
      expect(refractive.metadata['kind'], 'refractive');
      expect(refractive.role, ElementRole.referenceLine);
      expect(refractive.hitBox.center, const Offset(360, 250));
      expect(refractive.hitBox.width, closeTo(132, 1e-9));
      expect(refractive.hitBox.height, 20);
    });

    test('optics line fallback id remains deterministic without entityId', () {
      final length = math.sqrt(100 * 100 + 0 * 0);
      final snapshot = OpticsRenderSnapshot(
        lightSources: const [],
        segments: const [],
        mirrors: const [
          RaySegmentSnapshot(
            x1: 0,
            y1: 0,
            x2: 100,
            y2: 0,
            kind: 'mirror',
          ),
        ],
        refractive: const [],
        totalInternalReflection: false,
      );

      final element = snapshot.discoverInteractiveElements().single;

      expect(element.id.localId, 'mirror_0');
      expect(element.hitBox.width, length + 12);
    });
  });
}
