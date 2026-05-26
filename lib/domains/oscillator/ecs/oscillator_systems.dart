/// Oscillator domain solver systems.
///
/// Two-system pipeline (following the same pattern as lever/buoyancy):
/// 1. OscillatorDynamicsSystem — ODE integration using Integrator interface.
///    State vector [x, v] evolves via dx/dt = v, dv/dt = -(k/m)*x.
/// 2. OscillatorResultWriteSystem — packs transient OscillatorResultComponent
///    into a public OscillatorSolveResult resource for Provider/UI/Canvas.
library;

import 'dart:math' as math;

import '../../../core/ecs/ecs_index.dart';
import 'oscillator_components.dart';

/// Domain-public per-tick solve result; consumed by Provider/UI/Canvas.
class OscillatorSolveResult {
  /// Current displacement from equilibrium (m).
  final double x;

  /// Current velocity (m/s).
  final double v;

  /// Elapsed simulation time (s).
  final double t;

  /// Kinetic energy ½mv² (J).
  final double kineticEnergy;

  /// Potential energy ½kx² (J).
  final double potentialEnergy;

  /// Total mechanical energy (J).
  final double totalEnergy;

  /// Discrete motion state: 'oscillating' / 'stationary'.
  final String motionState;

  /// Spring constant (N/m).
  final double k;

  /// Mass (kg).
  final double m;

  /// Angular frequency ω = √(k/m) (rad/s), pre-computed by System.
  final double omega;

  /// Period T = 2π/ω (s), pre-computed by System.
  final double period;

  /// Analytical displacement for comparison: x_analytical = x0*cos(ωt).
  final double xAnalytical;

  const OscillatorSolveResult({
    required this.x,
    required this.v,
    required this.t,
    required this.kineticEnergy,
    required this.potentialEnergy,
    required this.totalEnergy,
    required this.motionState,
    required this.k,
    required this.m,
    required this.omega,
    required this.period,
    required this.xAnalytical,
  });

  factory OscillatorSolveResult.empty() => const OscillatorSolveResult(
        x: 0,
        v: 0,
        t: 0,
        kineticEnergy: 0,
        potentialEnergy: 0,
        totalEnergy: 0,
        motionState: 'stationary',
        k: 0,
        m: 0,
        omega: 0,
        period: 0,
        xAnalytical: 0,
      );
}

/// Scene configuration for oscillator rendering — registered as ECS Resource.
class OscillatorSceneConfig {
  /// Canvas width in logical pixels.
  final double canvasWidth;

  /// Canvas height in logical pixels.
  final double canvasHeight;

  /// X position of the fixed wall/anchor (left side).
  final double wallX;

  /// Y position of the equilibrium line (center of mass at rest).
  final double equilibriumY;

  /// Pixels per meter for displacement scaling.
  final double pixelsPerMeter;

  /// Mass block visual side length in pixels.
  final double massBlockSide;

  /// Wall visual width in pixels.
  final double wallWidth;

  /// Wall visual height in pixels.
  final double wallHeight;

  /// Number of spring coils to draw.
  final int springCoils;

  /// Spring coil amplitude in pixels (visual only).
  final double springAmplitude;

  const OscillatorSceneConfig({
    this.canvasWidth = 800.0,
    this.canvasHeight = 600.0,
    this.wallX = 80.0,
    this.equilibriumY = 300.0,
    this.pixelsPerMeter = 400.0,
    this.massBlockSide = 48.0,
    this.wallWidth = 20.0,
    this.wallHeight = 100.0,
    this.springCoils = 12,
    this.springAmplitude = 14.0,
  });
}

/// ODE dynamics system for the spring-mass oscillator.
///
/// Uses the existing Integrator interface (EulerIntegrator or Rk4Integrator)
/// to advance the state vector [x, v] each tick.
///
/// The derivative function: dx/dt = v, dv/dt = -(k/m)*x
/// models a simple harmonic oscillator without damping.
class OscillatorDynamicsSystem extends EcsSystem {
  @override
  SystemStage get stage => SystemStage.solver;

  @override
  void update(EcsWorld world, {double dt = 0.0}) {
    if (dt <= 0) return;

    // Merge SpringParamsComponent from all entities — the spring entity
    // contributes k while the mass_block entity contributes m/x0/v0.
    // Non-default (non-zero where zero is unusual) values take precedence.
    final params = _mergeParams(world.query1<SpringParamsComponent>());
    if (params == null) return;

    // Get or initialize state
    var state = world.query1<OscillatorStateComponent>().iterator;
    double x, v, t;
    int stateEntityId;

    // Use the entity that carries SpringParamsComponent for state
    final firstParamIter = world.query1<SpringParamsComponent>().iterator;
    final entityId = firstParamIter.moveNext() ? firstParamIter.current.$1 : -1;

    if (state.moveNext()) {
      final (_, s) = state.current;
      x = s.x;
      v = s.v;
      t = s.t;
      stateEntityId = state.current.$1;
    } else {
      x = params.x0;
      v = params.v0;
      t = 0.0;
      stateEntityId = entityId;
      world.replaceComponent<OscillatorStateComponent>(
        stateEntityId,
        OscillatorStateComponent(x: x, v: v, t: t),
      );
    }

    // Select integrator
    final integrator = params.integratorType == 'euler'
        ? const EulerIntegrator()
        : const Rk4Integrator();

    // Derivative function: dx/dt = v, dv/dt = -(k/m)*x
    final omega2 = params.k / params.m;
    List<double> derivative(double t, List<double> s) {
      return [s[1], -omega2 * s[0]];
    }

    // Integrate one step
    final newState = integrator.step(
      t: t,
      state: [x, v],
      dt: dt,
      derivative: derivative,
    );

    final newX = newState[0];
    final newV = newState[1];
    final newT = t + dt;

    // Update state component
    world.replaceComponent<OscillatorStateComponent>(
      stateEntityId,
      OscillatorStateComponent(x: newX, v: newV, t: newT),
    );

    // Compute energies
    final ke = 0.5 * params.m * newV * newV;
    final pe = 0.5 * params.k * newX * newX;
    final te = ke + pe;
    final motionState = (newX.abs() > 1e-8 || newV.abs() > 1e-8)
        ? 'oscillating'
        : 'stationary';

    // Write transient result
    world.replaceComponent<OscillatorResultComponent>(
      entityId,
      OscillatorResultComponent(
        x: newX,
        v: newV,
        t: newT,
        kineticEnergy: ke,
        potentialEnergy: pe,
        totalEnergy: te,
        motionState: motionState,
      ),
    );
  }
}

/// Merge SpringParamsComponent instances from multiple entities.
///
/// The oscillator experiment splits parameters across two entities:
/// `spring` (contributes k) and `mass_block` (contributes m, x0, v0).
/// This merger picks the "most specific" value for each field:
/// - k: non-default (!= 10.0) preferred, else first found
/// - m: non-default (!= 1.0) preferred, else first found
/// - x0, v0: non-zero preferred over zero
/// - integratorType: first non-'rk4' if any, else 'rk4'
SpringParamsComponent? _mergeParams(
  Iterable<(int, SpringParamsComponent)> entries,
) {
  final list = entries.toList();
  if (list.isEmpty) return null;
  if (list.length == 1) return list.first.$2;

  double bestK = 10.0, bestM = 1.0, bestX0 = 0.0, bestV0 = 0.0;
  String bestIntegrator = 'rk4';

  for (final (_, p) in list) {
    if (p.k != 10.0 && bestK == 10.0) bestK = p.k;
    if (p.m != 1.0 && bestM == 1.0) bestM = p.m;
    if (p.x0 != 0.0 && bestX0 == 0.0) bestX0 = p.x0;
    if (p.v0 != 0.0 && bestV0 == 0.0) bestV0 = p.v0;
    if (p.integratorType != 'rk4' && bestIntegrator == 'rk4') {
      bestIntegrator = p.integratorType;
    }
  }

  return SpringParamsComponent(
    k: bestK,
    m: bestM,
    x0: bestX0,
    v0: bestV0,
    integratorType: bestIntegrator,
  );
}

/// Pack the transient OscillatorResultComponent into a public solve-result
/// resource and compute analytical solution for comparison.
class OscillatorResultWriteSystem extends EcsSystem {
  @override
  SystemStage get stage => SystemStage.postProcess;

  @override
  Set<String> get after => {'OscillatorDynamicsSystem'};

  @override
  void update(EcsWorld world, {double dt = 0.0}) {
    final w = world as EcsResourceWorld;

    final resultIter = world.query1<OscillatorResultComponent>().iterator;
    final resultComp = resultIter.moveNext() ? resultIter.current.$2 : null;

    if (resultComp == null) {
      w.setResource<OscillatorSolveResult>(OscillatorSolveResult.empty());
      return;
    }

    final paramIter = world.query1<SpringParamsComponent>().iterator;
    if (!paramIter.moveNext()) {
      w.setResource<OscillatorSolveResult>(OscillatorSolveResult.empty());
      return;
    }
    // Use merged params to account for split k/m across entities
    final params = _mergeParams(world.query1<SpringParamsComponent>()) ?? paramIter.current.$2;

    // Analytical solution: x(t) = x0*cos(ωt) + (v0/ω)*sin(ωt)
    final omega = math.sqrt(params.k / params.m);
    final period = omega > 0 ? 2 * math.pi / omega : 0.0;
    final xAnalytical = params.x0 * math.cos(omega * resultComp.t) +
        (params.v0 / omega) * math.sin(omega * resultComp.t);

    w.setResource<OscillatorSolveResult>(OscillatorSolveResult(
      x: resultComp.x,
      v: resultComp.v,
      t: resultComp.t,
      kineticEnergy: resultComp.kineticEnergy,
      potentialEnergy: resultComp.potentialEnergy,
      totalEnergy: resultComp.totalEnergy,
      motionState: resultComp.motionState,
      k: params.k,
      m: params.m,
      omega: omega,
      period: period,
      xAnalytical: xAnalytical,
    ));
  }
}
