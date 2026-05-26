// Runtime state + aid filter unit tests.
//
// Acceptance criteria (AC-T1-8):
// - isAidVisible defaults to true
// - toggled off returns false
// - unknown key defaults to true
// - isCategoryVisible fallback to true for empty category
// - ConceptualAidFilter.visible filters correctly
// - ConceptualAidFilter.isVisible with null state returns true

import 'package:flutter_test/flutter_test.dart';

import 'package:egplab/core/canvas/conceptual_aid_descriptor.dart';
import 'package:egplab/core/canvas/experiment_view_runtime_state.dart';

void main() {
  group('ExperimentViewRuntimeState', () {
    test('isAidVisible defaults to true for any key', () {
      final state = ExperimentViewRuntimeState();
      expect(state.isAidVisible('buoyancy/gravity_arrow'), isTrue);
      expect(state.isAidVisible('lever/force_arrow_F1'), isTrue);
      expect(state.isAidVisible('optics/normal_line'), isTrue);
    });

    test('isAidVisible returns false when explicitly turned off', () {
      final state = ExperimentViewRuntimeState(
        conceptualAidVisibilityMap: {'buoyancy/gravity_arrow': false},
      );
      expect(state.isAidVisible('buoyancy/gravity_arrow'), isFalse);
    });

    test('isAidVisible returns true for unknown key even when other keys are set',
        () {
      final state = ExperimentViewRuntimeState(
        conceptualAidVisibilityMap: {'buoyancy/gravity_arrow': false},
      );
      expect(state.isAidVisible('buoyancy/buoyancy_arrow'), isTrue);
      expect(state.isAidVisible('lever/force_arrow_F1'), isTrue);
    });

    test('copyWith preserves unmodified fields', () {
      final original = ExperimentViewRuntimeState(
        conceptualAidVisibilityMap: {'buoyancy/gravity_arrow': false},
        forceAnalysisEnabled: true,
        motionTraceEnabled: false,
      );
      final modified = original.copyWith(
        motionTraceEnabled: true,
      );
      expect(
          modified.isAidVisible('buoyancy/gravity_arrow'), isFalse);
      expect(modified.forceAnalysisEnabled, isTrue);
      expect(modified.motionTraceEnabled, isTrue);
    });

    test('isCategoryVisible returns true when no keys match prefix', () {
      final state = ExperimentViewRuntimeState(
        conceptualAidVisibilityMap: {'buoyancy/gravity_arrow': false},
      );
      expect(state.isCategoryVisible('lever'), isTrue);
    });

    test('isCategoryVisible returns true if at least one aid is visible', () {
      final state = ExperimentViewRuntimeState(
        conceptualAidVisibilityMap: {
          'buoyancy/gravity_arrow': false,
          'buoyancy/buoyancy_arrow': true,
        },
      );
      expect(state.isCategoryVisible('buoyancy'), isTrue);
    });

    test('isCategoryVisible returns false when all matching aids are hidden',
        () {
      final state = ExperimentViewRuntimeState(
        conceptualAidVisibilityMap: {
          'buoyancy/gravity_arrow': false,
          'buoyancy/buoyancy_arrow': false,
        },
      );
      expect(state.isCategoryVisible('buoyancy'), isFalse);
    });

    test('equality works across identical states', () {
      final a = ExperimentViewRuntimeState(
        conceptualAidVisibilityMap: {'lever/force_arrow_F1': false},
        forceAnalysisEnabled: true,
      );
      final b = ExperimentViewRuntimeState(
        conceptualAidVisibilityMap: {'lever/force_arrow_F1': false},
        forceAnalysisEnabled: true,
      );
      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
    });

    test('default state has forceAnalysis and motionTrace off', () {
      final state = ExperimentViewRuntimeState();
      expect(state.forceAnalysisEnabled, isFalse);
      expect(state.motionTraceEnabled, isFalse);
    });

    test('constructor defensively copies visibility map', () {
      final source = {'lever/fulcrum_marker': false};
      final state = ExperimentViewRuntimeState(
        conceptualAidVisibilityMap: source,
      );
      source['lever/fulcrum_marker'] = true;

      expect(state.isAidVisible('lever/fulcrum_marker'), isFalse);
      expect(
        () => state.conceptualAidVisibilityMap['lever/force_arrow_F1'] = false,
        throwsUnsupportedError,
      );
    });

    test('copyWith preserves and updates aid transition duration', () {
      final state = ExperimentViewRuntimeState().copyWith(
        aidTransitionDuration: Duration.zero,
      );

      expect(state.aidTransitionDuration, Duration.zero);
      expect(
        state,
        equals(ExperimentViewRuntimeState(aidTransitionDuration: Duration.zero)),
      );
    });
  });

  group('ConceptualAidFilter', () {
    test('isVisible returns true for null state (no preference)', () {
      expect(
          ConceptualAidFilter.isVisible('buoyancy/gravity_arrow', null),
          isTrue);
    });

    test('isVisible returns true when aid is visible in state', () {
      final state = ExperimentViewRuntimeState(
        conceptualAidVisibilityMap: {'buoyancy/gravity_arrow': true},
      );
      expect(
          ConceptualAidFilter.isVisible('buoyancy/gravity_arrow', state),
          isTrue);
    });

    test('isVisible returns false when aid is hidden in state', () {
      final state = ExperimentViewRuntimeState(
        conceptualAidVisibilityMap: {'buoyancy/gravity_arrow': false},
      );
      expect(
          ConceptualAidFilter.isVisible('buoyancy/gravity_arrow', state),
          isFalse);
    });

    test('visible filters descriptors by visibility map', () {
      final descriptors = [
        ConceptualAidDescriptor<int>(
            aidKey: 'buoyancy/gravity_arrow', payload: 1),
        ConceptualAidDescriptor<int>(
            aidKey: 'buoyancy/buoyancy_arrow', payload: 2),
        ConceptualAidDescriptor<int>(
            aidKey: 'lever/force_arrow_F1', payload: 3),
      ];

      // Hide gravity_arrow only
      final state = ExperimentViewRuntimeState(
        conceptualAidVisibilityMap: {'buoyancy/gravity_arrow': false},
      );

      final result = ConceptualAidFilter.visible(descriptors, state);
      expect(result.length, equals(2));
      expect(result[0].aidKey, equals('buoyancy/buoyancy_arrow'));
      expect(result[1].aidKey, equals('lever/force_arrow_F1'));
    });

    test('visible returns all descriptors when state is null', () {
      final descriptors = [
        ConceptualAidDescriptor<String>(
            aidKey: 'buoyancy/gravity_arrow', payload: 'a'),
        ConceptualAidDescriptor<String>(
            aidKey: 'lever/force_arrow_F1', payload: 'b'),
      ];
      final result = ConceptualAidFilter.visible(descriptors, null);
      expect(result.length, equals(2));
    });

    test('visible returns all descriptors when state has empty map', () {
      final descriptors = [
        ConceptualAidDescriptor<String>(
            aidKey: 'optics/normal_line', payload: 'n'),
      ];
      final state = ExperimentViewRuntimeState();
      final result = ConceptualAidFilter.visible(descriptors, state);
      expect(result.length, equals(1));
    });

    test('visible hides all when every aid is turned off', () {
      final descriptors = [
        ConceptualAidDescriptor<int>(
            aidKey: 'buoyancy/gravity_arrow', payload: 1),
        ConceptualAidDescriptor<int>(
            aidKey: 'buoyancy/buoyancy_arrow', payload: 2),
      ];
      final state = ExperimentViewRuntimeState(
        conceptualAidVisibilityMap: {
          'buoyancy/gravity_arrow': false,
          'buoyancy/buoyancy_arrow': false,
        },
      );
      final result = ConceptualAidFilter.visible(descriptors, state);
      expect(result, isEmpty);
    });
  });
}
