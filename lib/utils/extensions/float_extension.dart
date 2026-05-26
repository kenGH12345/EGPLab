library;

import 'dart:math' show pow;

/// Floating-point utilities for physics & scientific calculations.
///
/// Includes rounding helpers, range clamping, and density/mass/volume
/// inter-conversions commonly used in buoyancy experiments.

extension FloatExtension on double {
  /// Rounds to [decimals] decimal places using standard half-up.
  ///
  /// Example: `1.23456.roundTo(3)` → `1.235`
  double roundTo(int decimals) {
    final factor = pow(10, decimals).toDouble();
    return (this * factor).roundToDouble() / factor;
  }

  /// Clamps this value to the inclusive range [min, max].
  double clampRange(double min, double max) =>
      clamp(min, max).toDouble();
}

/// Physics convenience helpers for buoyancy-related entities.
extension PhysicsExtension on double {
  /// Computes density from mass and volume.
  static double densityFromMassVolume(double mass, double volume) =>
      volume > 1e-12 ? mass / volume : 0.0;

  /// Computes mass from density and volume.
  static double massFromDensityVolume(double density, double volume) =>
      density * volume;

  /// Computes volume from mass and density.
  static double volumeFromMassDensity(double mass, double density) =>
      density > 1e-12 ? mass / density : 0.0;
}
