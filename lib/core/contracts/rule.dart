import 'events.dart';

/// Domain identifier for component categorisation.
enum ComponentDomain { circuit, mechanics, optics }

/// A reaction rule evaluates the ECS world state and emits events.
///
/// ECS-aware replacement for the old graph-based [ReactionRule].
/// Implementations should query the ECS world for solved data and
/// produce [ReactionEvent]s that the system can apply.
abstract class EcsReactionRule {
  /// Unique rule identifier, e.g. "circuit/overload-bulb".
  String get id;

  /// Domain this rule applies to.
  ComponentDomain get domain;

  /// Human-readable description of what this rule does.
  String get description;

  /// Evaluate the ECS world and emit reaction events.
  ///
  /// [solveResult] carries raw solver data (e.g. per-component voltages / currents).
  List<ReactionEvent> evaluate(
    Map<String, (double voltage, double current, double power)> solveResult,
  );
}
