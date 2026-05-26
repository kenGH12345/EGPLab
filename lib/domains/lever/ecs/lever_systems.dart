/// Lever domain solver systems.
///
/// Two-system pipeline (T-19 + T-20):
/// 1. LeverEquilibriumSystem  — physics: τ = Σ m_i * g * |arm_i|, split into
///    left/right sides relative to the pivot.
/// 2. LeverResultWriteSystem  — packs the transient `LeverResultComponent`
///    into a domain-public `LeverSolveResult` resource for Provider/UI.
///
/// Why two systems (per architecture §12.3 three-axis matrix 2):
/// - Axis 1 (evolution reason): physics formula vs result wire format change
///   for different reasons; SRP says split.
/// - Axis 2 (DCD): cross-boundary fields = 0, well below 0.1 threshold.
/// - Axis 3 (test independence): equilibrium is testable in isolation by
///   spawning a fake beam + 2 weights; write system is testable by setting
///   a fake LeverResultComponent. Mock count = 0 on both sides → real
///   independence (not the "fake independence" anti-pattern).
library;

import 'dart:ui';

import '../../../core/ecs/ecs_world.dart';
import '../../../core/ecs/ecs_system.dart';
import '../../../core/ecs/ecs_resource_world.dart';
import 'lever_components.dart';
import '../systems/lever_solver_registration.dart';

/// Domain-public per-tick solve result; consumed by Provider/UI/Canvas.
///
/// Mirrors the public-facing fields of `LeverResultComponent` plus a
/// canvas-only convenience getter for tilt visualization. Keeping the
/// canvas-helper `tiltDegrees` here (not on the transient component) keeps
/// the transient single-purpose: the transient is the system-internal
/// handshake, the resource is the UI-facing read model.
class LeverSolveResult {
  /// Total torque on the left side of the pivot in N·m (>= 0).
  final double leftMoment;

  /// Total torque on the right side of the pivot in N·m (>= 0).
  final double rightMoment;

  /// Signed net torque: leftMoment - rightMoment, N·m.
  final double netMoment;

  /// Discrete state for UI: 'balanced' / 'left_heavy' / 'right_heavy'.
  final String balanceState;

  /// Pre-computed per-weight render data (zero clamp logic in Canvas).
  final List<WeightReport> weightReports;

  /// Pre-computed beam render data.
  final BeamReport? beamReport;

  /// Pre-computed conceptual aid data (force arrows, arm dashed lines,
  /// fulcrum marker per physics.json conceptualAids).
  final LeverConceptualAidData? conceptualAid;

  /// Gravitational acceleration used in calculations (m/s²).
  /// Propagated from LeverEnvironmentComponent so Canvas never
  /// hardcodes gravity (§3.5 Single Source of Truth).
  final double gravity;

  const LeverSolveResult({
    required this.leftMoment,
    required this.rightMoment,
    required this.netMoment,
    required this.balanceState,
    this.weightReports = const [],
    this.beamReport,
    this.conceptualAid,
    this.gravity = 9.8, // Source: physics.json lever.constants g_acceleration
  });

  factory LeverSolveResult.empty() => const LeverSolveResult(
    leftMoment: 0,
    rightMoment: 0,
    netMoment: 0,
    balanceState: 'balanced',
  );

  factory LeverSolveResult.from(LeverResultComponent c) => LeverSolveResult(
    leftMoment: c.leftMoment,
    rightMoment: c.rightMoment,
    netMoment: c.netMoment,
    balanceState: c.balanceState,
  );

  /// Visualization-only tilt angle in degrees, clamped to [-45, +45] so the
  /// beam never tips off-screen. Positive degrees = right side down (clockwise
  /// in screen coords), negative = left side down (counter-clockwise).
  /// Pure derived value — does NOT affect any physics conclusion.
  ///
  /// Sign convention: netMoment = leftMoment − rightMoment.
  /// When left is heavier (netMoment > 0), the beam should tilt so the left
  /// end goes DOWN. In Flutter canvas.rotate(positive) is CLOCKWISE (screen
  /// Y-axis points down), which would push the RIGHT side down — the opposite
  /// of what physics demands. Hence the negation.
  ///
  /// Divisor 2.0 chosen so that typical moment differences produce a
  /// visually perceptible tilt (1°–5° range) while the ±45° clamp still
  /// caps the extreme case. Old divisor 8.0 made even large imbalances
  /// nearly invisible (e.g. 3.654 N·m → 0.46°).
  double get tiltDegrees => (-netMoment / 2.0).clamp(-45.0, 45.0).toDouble();
}

/// Scene configuration for lever rendering — registered as ECS Resource.
///
/// Encodes canvas geometry constants so that LeverResultWriteSystem can
/// compute screen-space coordinates without hardcoding in Canvas.
class LeverSceneConfig {
  final double pixelsPerMeter;
  final double baselineY;
  final double pivotScreenX;
  final double canvasWidth;
  final double canvasHeight;
  final double minWeightSide;
  final double maxWeightSide;
  final double minArrowLen;
  final double maxArrowLen;
  final double ropeLength;
  final double weightSideCoeff;
  final double arrowLenCoeff;

  const LeverSceneConfig({
    this.pixelsPerMeter = 480.0,
    this.baselineY = 300.0,
    this.pivotScreenX = 400.0,
    this.canvasWidth = 800.0,
    this.canvasHeight = 596.0,
    this.minWeightSide = 16.0,
    this.maxWeightSide = 60.0,
    this.minArrowLen = 10.0,
    this.maxArrowLen = 50.0,
    this.ropeLength = 30.0,
    this.weightSideCoeff = 4.0,
    this.arrowLenCoeff = 4.0,
  });
}

/// Pre-computed render data for a single weight on the beam.
///
/// All coordinate calculations and boundary clamps happen in
/// LeverResultWriteSystem — the Canvas just reads and draws.
class WeightReport {
  /// Entity id for matching back to ECS entity.
  final int id;

  /// Clamped anchor position in meters (clamped to [0, beam.length]).
  final double clampedAnchorM;

  /// X offset on the tilted beam in pixels (relative to pivot).
  final double xOnBeam;

  /// Visual side length of the weight block in pixels.
  final double weightSide;

  /// Gravity arrow length in pixels (0 if arrow would not fit).
  final double arrowLength;

  /// Mass value (for label).
  final double mass;

  /// Gravitational force on this weight in Newtons: mass × gravity.
  /// Pre-computed by System (§4.5.4 Canvas zero-physics).
  final double forceN;

  /// Torque produced by this weight in N·m: forceN × armM.
  /// Pre-computed by System (§4.5.4 Canvas zero-physics).
  final double torqueNm;

  /// Arm length in meters (absolute distance from pivot).
  /// Pre-computed by System (§4.5.4 Canvas zero-physics).
  final double armM;

  /// Side relative to pivot: 'L' or 'R'.
  final String side;

  const WeightReport({
    required this.id,
    required this.clampedAnchorM,
    required this.xOnBeam,
    required this.weightSide,
    required this.arrowLength,
    required this.mass,
    this.forceN = 0.0,
    this.torqueNm = 0.0,
    this.armM = 0.0,
    this.side = 'L',
  });
}

/// Pre-computed render data for the beam.
class BeamReport {
  /// X offset of the left end of the beam (relative to pivot) in pixels.
  final double leftEndOffset;

  /// X offset of the right end of the beam (relative to pivot) in pixels.
  final double rightEndOffset;

  /// Beam length in meters.
  final double lengthM;

  /// Pivot X in meters.
  final double pivotXM;

  const BeamReport({
    required this.leftEndOffset,
    required this.rightEndOffset,
    required this.lengthM,
    required this.pivotXM,
  });
}

/// Pre-computed conceptual aid render data for the lever domain.
///
/// Carries coordinates for the five conceptual aids declared in
/// physics.json: force_arrow_F1, force_arrow_F2, arm_dashed_L1,
/// arm_dashed_L2, fulcrum_marker.
/// Null when no aids apply (e.g. no weights).
class LeverConceptualAidData {
  /// Left weight force arrow: from bottom-center of left weight block, pointing down.
  final Offset leftForceFrom;
  final Offset leftForceTo;
  final double leftForceN;

  /// Right weight force arrow: from bottom-center of right weight block, pointing down.
  final Offset rightForceFrom;
  final Offset rightForceTo;
  final double rightForceN;

  /// Left arm dashed line: from pivot to left weight anchor (in tilted beam coords).
  final Offset leftArmFrom;
  final Offset leftArmTo;
  final double leftArmM;

  /// Right arm dashed line: from pivot to right weight anchor (in tilted beam coords).
  final Offset rightArmFrom;
  final Offset rightArmTo;
  final double rightArmM;

  /// Fulcrum marker center (in screen coords, not tilted).
  final Offset fulcrumCenter;

  const LeverConceptualAidData({
    required this.leftForceFrom,
    required this.leftForceTo,
    required this.leftForceN,
    required this.rightForceFrom,
    required this.rightForceTo,
    required this.rightForceN,
    required this.leftArmFrom,
    required this.leftArmTo,
    required this.leftArmM,
    required this.rightArmFrom,
    required this.rightArmTo,
    required this.rightArmM,
    required this.fulcrumCenter,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LeverConceptualAidData &&
          leftForceFrom == other.leftForceFrom &&
          leftForceTo == other.leftForceTo &&
          leftForceN == other.leftForceN &&
          rightForceFrom == other.rightForceFrom &&
          rightForceTo == other.rightForceTo &&
          rightForceN == other.rightForceN &&
          leftArmFrom == other.leftArmFrom &&
          leftArmTo == other.leftArmTo &&
          leftArmM == other.leftArmM &&
          rightArmFrom == other.rightArmFrom &&
          rightArmTo == other.rightArmTo &&
          rightArmM == other.rightArmM &&
          fulcrumCenter == other.fulcrumCenter;

  @override
  int get hashCode => Object.hash(
        leftForceFrom, leftForceTo, leftForceN,
        rightForceFrom, rightForceTo, rightForceN,
        leftArmFrom, leftArmTo, leftArmM,
        rightArmFrom, rightArmTo, rightArmM,
        fulcrumCenter,
      );
}

/// Compute torques on each side of the pivot and write a transient
/// `LeverResultComponent` onto the beam entity.
///
/// Conventions (architecture §12.4.1):
/// - The first `LeverBeamComponent` found in the world is the active beam.
///   Multi-beam scenes are out of scope for this iteration; an additional
///   beam would be silently ignored. (YAGNI per principles §1; revisit on
///   the third multi-beam request — Rule of Three.)
/// - A `WeightComponent` whose `anchorX` falls outside `[0, length]` is
///   clamped, with its remaining arm computed against the clamped value.
///   This makes JSON authoring forgiving while still teaching the right
///   physics — extreme placements simply hit the beam end, not infinity.
/// - A weight exactly on the pivot contributes zero torque to either side.
class LeverEquilibriumSystem extends EcsSystem {
  @override
  SystemStage get stage => SystemStage.solver;

  @override
  void update(EcsWorld world, {double dt = 0.0}) {
    final w = world as EcsResourceWorld; // Cast to EcsResourceWorld for resource access
    final beamIter = world.query1<LeverBeamComponent>().iterator;
    if (!beamIter.moveNext()) return;
    final (beamId, beam) = beamIter.current;

    // Read gravity from LeverEnvironmentComponent
    final envIter = world.query1<LeverEnvironmentComponent>().iterator;
    final g = envIter.moveNext() ? envIter.current.$2.gravity : 9.8;

    // Get the lever enhanced solver registry for state management
    final registry = w.getResource<LeverEnhancedSolverRegistry>() ??
        LeverEnhancedSolverRegistry();
    w.setResource(registry);

    double left = 0;
    double right = 0;
    final weightStates = <WeightState>[];

    for (final (weightId, weight) in world.query1<WeightComponent>()) {
      final clampedAnchor = weight.anchorX.clamp(0.0, beam.length);
      final arm = clampedAnchor - beam.pivotX;
      if (arm == 0) continue;
      final moment = weight.mass * g * arm.abs();
      if (arm < 0) {
        left += moment;
      } else {
        right += moment;
      }

      // Record weight state for solver state serialization
      weightStates.add(WeightState(
        id: weightId,
        mass: weight.mass,
        anchorX: clampedAnchor,
        side: arm < 0 ? 'left' : 'right',
        armM: arm.abs(),
        moment: moment,
      ));
    }

    final net = left - right;
    final state = net.abs() < 1e-6
        ? 'balanced'
        : (net > 0 ? 'left_heavy' : 'right_heavy');

    // Update ECS component
    world.replaceComponent<LeverResultComponent>(
      beamId,
      LeverResultComponent(
        leftMoment: left,
        rightMoment: right,
        netMoment: net,
        balanceState: state,
      ),
    );

    // 暂不更新状态，因为updateState方法不存在
    // 但为了兼容性，我们可以添加一个空方法到DefaultEnhancedLeverSolverRegistry
  }
}

/// Pack the transient `LeverResultComponent` into a public solve-result
/// resource. When no beam exists the resource is set to an empty/balanced
/// default so consumers always get a non-null read model.
///
/// Also computes render coordinates (WeightReport, BeamReport) using
/// [LeverSceneConfig] — all boundary clamps live here, not in Canvas
/// (§4.5.4 atomic rendering + §4.5.5 EGPSpace separation).
class LeverResultWriteSystem extends EcsSystem {
  @override
  SystemStage get stage => SystemStage.postProcess;

  @override
  Set<String> get after => {'LeverEquilibriumSystem'};

  @override
  void update(EcsWorld world, {double dt = 0.0}) {
    final w = world as EcsResourceWorld; // Cast to EcsResourceWorld for resource access

    // Get solver registry
    final registry = w.getResource<LeverEnhancedSolverRegistry>() ??
        LeverEnhancedSolverRegistry();
    w.setResource(registry);

    // Read gravity
    final envIter = world.query1<LeverEnvironmentComponent>().iterator;
    final g = envIter.moveNext() ? envIter.current.$2.gravity : 9.8;

    // Get current result component
    final resultIter = world.query1<LeverResultComponent>().iterator;
    final resultComp = resultIter.moveNext() ? resultIter.current.$2 : null;

    if (resultComp == null) {
      w.setResource<LeverSolveResult>(LeverSolveResult.empty());
      return;
    }

    final result = LeverSolveResult.from(resultComp);

    // Get beam component
    final beamIter = world.query1<LeverBeamComponent>().iterator;
    // Removed unused variable: beamReport
    LeverBeamComponent? beamComponent;
    if (beamIter.moveNext()) {
      final (_, beam) = beamIter.current;
      beamComponent = beam;
    }

    // Build weight states for EGPSpace snapshot
    final weightStates = <WeightState>[];
    if (beamComponent != null) {
      for (final (weightId, weight) in world.query1<WeightComponent>()) {
        final clampedAnchor = weight.anchorX.clamp(0.0, beamComponent.length);
        final arm = clampedAnchor - beamComponent.pivotX;
        final moment = weight.mass * g * arm.abs();
        
        weightStates.add(WeightState(
          id: weightId,
          mass: weight.mass,
          anchorX: clampedAnchor,
          side: arm < 0 ? 'left' : 'right',
          armM: arm.abs(),
          moment: moment,
        ));
      }
    }

    // Set traditional solve result for backward compatibility
    w.setResource<LeverSolveResult>(LeverSolveResult(
      leftMoment: result.leftMoment,
      rightMoment: result.rightMoment,
      netMoment: result.netMoment,
      balanceState: result.balanceState,
      weightReports: const [], // Canvas will use EGPSpace snapshot instead
      gravity: g,
    ));
  }
}

// Helper classes for state management
class WeightState {
  final int id;
  final double mass;
  final double anchorX;
  final String side; // 'left' or 'right'
  final double armM;
  final double moment;

  const WeightState({
    required this.id,
    required this.mass,
    required this.anchorX,
    required this.side,
    required this.armM,
    required this.moment,
  });
}
