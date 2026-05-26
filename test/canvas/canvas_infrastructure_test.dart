import 'package:flutter_test/flutter_test.dart';
import 'package:egplab/core/canvas/canvas.dart';

void main() {
  group('CanvasRenderConfig', () {
    test('fromJson with empty map returns default values', () {
      final config = CanvasRenderConfig.fromJson({});
      expect(config.canvasWidth, equals(800.0));
      expect(config.canvasHeight, equals(600.0));
      expect(config.minScale, equals(0.2));
      expect(config.maxScale, equals(4.0));
      expect(config.params, isEmpty);
    });

    test('fromJson with full input parses correctly', () {
      final config = CanvasRenderConfig.fromJson({
        'canvasWidth': 1024.0,
        'canvasHeight': 768.0,
        'minScale': 0.1,
        'maxScale': 5.0,
        'params': {'waterSurfaceY': 200.0, 'containerBottomY': 560.0},
      });
      expect(config.canvasWidth, equals(1024.0));
      expect(config.canvasHeight, equals(768.0));
      expect(config.minScale, equals(0.1));
      expect(config.maxScale, equals(5.0));
      expect(config.params['waterSurfaceY'], equals(200.0));
      expect(config.params['containerBottomY'], equals(560.0));
    });

    test('param returns value for existing key', () {
      final config = CanvasRenderConfig(
        params: {'gravity': 9.81},
      );
      expect(config.param('gravity', 0.0), equals(9.81));
    });

    test('param returns fallback for missing key', () {
      final config = CanvasRenderConfig();
      expect(config.param('missing', 42.0), equals(42.0));
    });

    test('toJson/fromJson round-trip is consistent', () {
      final original = CanvasRenderConfig(
        canvasWidth: 1024,
        canvasHeight: 768,
        minScale: 0.1,
        maxScale: 5.0,
        params: {'pixelsPerMeter': 480.0, 'baselineY': 300.0},
      );
      final json = original.toJson();
      final restored = CanvasRenderConfig.fromJson(json);
      expect(restored.canvasWidth, equals(original.canvasWidth));
      expect(restored.canvasHeight, equals(original.canvasHeight));
      expect(restored.minScale, equals(original.minScale));
      expect(restored.maxScale, equals(original.maxScale));
      expect(restored.params, equals(original.params));
    });
  });

  group('CoordinateTransform', () {
    test('physicsToCanvasY inverts Y axis correctly', () {
      final result = CoordinateTransform.physicsToCanvasY(
        physicsY: 1.0,
        canvasOriginY: 300,
        pixelsPerMeter: 100,
      );
      expect(result, equals(200.0));
    });

    test('canvasToPhysicsY inverts Y axis correctly', () {
      final result = CoordinateTransform.canvasToPhysicsY(
        canvasY: 200,
        canvasOriginY: 300,
        pixelsPerMeter: 100,
      );
      expect(result, equals(1.0));
    });

    test('submergedEntityY computes correct Y for floating body', () {
      final result = CoordinateTransform.submergedEntityY(
        waterSurfaceY: 200,
        bodyHeight: 50,
        submergedFraction: 0.6,
      );
      expect(result, equals(180.0));
    });

    test('submergedEntityY clamps submergedFraction to [0, 1]', () {
      final resultAbove = CoordinateTransform.submergedEntityY(
        waterSurfaceY: 200,
        bodyHeight: 50,
        submergedFraction: -0.5,
      );
      // fraction clamped to 0 → fully above water: top = 200 - 50 = 150
      expect(resultAbove, equals(150.0));

      final resultBelow = CoordinateTransform.submergedEntityY(
        waterSurfaceY: 200,
        bodyHeight: 50,
        submergedFraction: 1.5,
      );
      // fraction clamped to 1 → fully submerged: top = 200 - 0 = 200
      expect(resultBelow, equals(200.0));
    });

    test('bottomRestY computes correct Y for resting body', () {
      final result = CoordinateTransform.bottomRestY(
        containerBottomY: 560,
        bodyHeight: 50,
        padding: 5,
      );
      expect(result, equals(505.0));
    });

    test('physicsToCanvasY and canvasToPhysicsY are inverse operations', () {
      const origin = 300.0;
      const ppm = 100.0;
      const physicsY = 2.5;

      final canvasY = CoordinateTransform.physicsToCanvasY(
        physicsY: physicsY,
        canvasOriginY: origin,
        pixelsPerMeter: ppm,
      );
      final restoredPhysics = CoordinateTransform.canvasToPhysicsY(
        canvasY: canvasY,
        canvasOriginY: origin,
        pixelsPerMeter: ppm,
      );
      expect(restoredPhysics, closeTo(physicsY, 1e-10));
    });
  });
}
