/// Domain contract — every science domain (circuit / chemistry / biology / ...)
/// implements this interface to plug into the workflow pipeline.
///
/// IDomain v2 (DEC-2026-05-K): extended with driver/preTick/postTick/buildCanvas
/// so ExperimentProvider and UI no longer depend on concrete domain classes.
library;

import 'package:flutter/widgets.dart';

import '../ecs/ecs_index.dart';
import 'diagnostics.dart';

/// Read-only abstraction of a per-domain component registry.
///
/// Used by [SpecValidator] to verify that a kind exists and that a port name
/// is declared on the kind. CircuitDomain backs this with
/// `ComponentTypeRegistry`; future domains can back it with anything.
abstract class IComponentRegistry {
  /// Whether [kind] is registered in this domain.
  bool hasKind(String kind);

  /// Declared port keys for [kind]. Empty set if the kind has no ports.
  Set<String> portsOf(String kind);

  /// All registered kinds (snapshot).
  List<String> get registeredKinds;
}

/// Optional per-domain post-solve analyzer.
///
/// Returns a list of [DiagnosticReport] entries (info/warning/error) describing
/// the world state after one tick — e.g. dim/normal/overload bulb status,
/// short-circuit detection, isolated components.
abstract class IDomainAnalyzer {
  /// Analyze [world] and return diagnostic reports. Must be side-effect free.
  List<DiagnosticReport> analyze(EcsWorld world);
}

/// A pluggable simulation domain.
abstract class IDomain {
  /// Unique short name, e.g. `'circuit'`. Used as routing key.
  String get name;

  /// Component registry exposing kind/port metadata for validation.
  IComponentRegistry get componentRegistry;

  /// Install the domain's systems into [world]. Called once after world reset.
  void setupSystems(EcsWorld world);

  /// System driver produced by [setupSystems]. Provider calls `driver.tick()`
  /// once per interaction tick. Must not be null after setupSystems returns.
  EcsSystemDriver get driver;

  /// Optional post-solve analyzer; null = no diagnostics for this domain.
  IDomainAnalyzer? get analyzer;

  /// Per-tick hook run BEFORE [driver.tick()]. Override to reset transient
  /// state (e.g. circuit manual power overrides, optic light segments).
  /// Default implementation is a no-op.
  void preTick(EcsWorld world) {}

  /// Per-tick hook run AFTER [driver.tick()] and analyzer collection.
  /// Default implementation is a no-op.
  void postTick(EcsWorld world) {}

  /// Build the domain-specific canvas widget. UI hosts this widget inside
  /// a neutral frame (toolbar + status bar) without knowing domain internals.
  ///
  /// [world] is the live ECS world; widgets should listen via Provider
  /// instead of capturing it directly.
  Widget buildCanvas(BuildContext context, EcsWorld world);
}

/// Thrown by [DomainRouter.resolve] when a domain name is not registered.
///
/// The message intentionally lists currently-registered names to give AI
/// callers (or humans) a usable error trail.
class DomainNotRegisteredError implements Exception {
  final String requested;
  final List<String> registered;

  const DomainNotRegisteredError(this.requested, this.registered);

  @override
  String toString() {
    final list = registered.isEmpty ? '<none>' : registered.join(', ');
    return 'DomainNotRegisteredError: domain "$requested" is not registered. '
        'Available: [$list].';
  }
}

/// Cross-domain trait: component emits power (heat, light, mechanical, etc.).
abstract class IPowerEmitter {
  /// Rated (maximum) power the component can safely handle, in Watts.
  double get ratedPower;

  /// Actual power currently being dissipated/emitted, in Watts.
  double get actualPower;
}

/// Cross-domain trait: component emits light.
abstract class ILightEmitter {
  /// Luminous flux in lumens.
  double get luminousFluxLumen;
}
