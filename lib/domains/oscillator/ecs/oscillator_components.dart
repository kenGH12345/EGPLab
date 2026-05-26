/// Oscillator domain ECS components.
///
/// SpringParamsComponent holds the physical parameters (k, m, initial
/// displacement). OscillatorStateComponent carries the ODE state vector
/// [x, v] and simulation time. OscillatorResultComponent is a transient
/// produced by OscillatorDynamicsSystem and consumed by
/// OscillatorResultWriteSystem.
///
/// Environment (physical constants SSOT per §3.6):
/// - OscillatorEnvironmentComponent: gravitational acceleration for pendulum extension
library;

import 'dart:math' as math;

import '../../../core/ecs/ecs_index.dart';

/// Physical constants for the oscillator domain (§3.6 SSOT).
/// All physical constant values must be sourced from physics.json oscillator.constants.
class OscillatorEnvironmentComponent extends IEcsComponent {
  /// Gravitational acceleration in m/s² (Earth ~ 9.8).
  /// Source: physics.json oscillator.constants g_acceleration
  final double gravity;

  const OscillatorEnvironmentComponent({this.gravity = 9.8}); // Source: physics.json oscillator.constants g_acceleration
}

/// Physical parameters for a spring-mass oscillator.///
/// k  — spring constant (N/m), must be > 0.
/// m  — mass attached to spring (kg), must be > 0.
/// x0 — initial displacement from equilibrium (m).
/// v0 — initial velocity (m/s), defaults to 0.
/// integratorType — 'euler' or 'rk4', defaults to 'rk4'.
class SpringParamsComponent extends IEcsComponent {
  final double k;
  final double m;
  final double x0;
  final double v0;
  final String integratorType;

  const SpringParamsComponent({
    required this.k,
    required this.m,
    this.x0 = 0.1,
    this.v0 = 0.0,
    this.integratorType = 'rk4',
  });

  /// Angular frequency ω = √(k/m).
  double get omega => k > 0 && m > 0 ? math.sqrt(k / m) : 1.0;

  /// Period T = 2π/ω.
  double get period => 2 * math.pi / omega;
}

/// ODE state for the spring-mass system.
///
/// State vector: [x, v] where x = displacement, v = velocity.
/// Also carries elapsed simulation time `t`.
class OscillatorStateComponent extends IEcsComponent {
  /// Displacement from equilibrium (m).
  final double x;

  /// Velocity (m/s).
  final double v;

  /// Elapsed simulation time (s).
  final double t;

  const OscillatorStateComponent({
    required this.x,
    required this.v,
    this.t = 0.0,
  });
}

/// Transient solver output produced by OscillatorDynamicsSystem.
///
/// Carries the current state snapshot for the write system to pack
/// into the public OscillatorSolveResult resource.
class OscillatorResultComponent extends IEcsComponent {
  final double x;
  final double v;
  final double t;
  final double kineticEnergy;
  final double potentialEnergy;
  final double totalEnergy;
  final String motionState;

  const OscillatorResultComponent({
    required this.x,
    required this.v,
    required this.t,
    required this.kineticEnergy,
    required this.potentialEnergy,
    required this.totalEnergy,
    required this.motionState,
  });
}
