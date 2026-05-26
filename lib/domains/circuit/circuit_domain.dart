/// CircuitDomain —— 电路领域的 IDomain 实现。
///
/// 把 ConnectionSystem / Stamp / MNA / GaussSolve / OverloadCheck / EventApply
/// 6 个系统装入 driver，并暴露给 Provider 拿到的关键系统引用（连接装配、
/// 功率清理）。
///
/// 也提供 [analyzer]：以 ResultReporter + AnomalyDetector 串行报告灯泡状态
/// 与异常事件。
library;

import 'package:flutter/widgets.dart';

import '../../core/contracts/base_domain.dart';
import '../../core/contracts/connection_consumer.dart';
import '../../core/contracts/diagnostics.dart';
import '../../core/contracts/domain.dart';
import '../../core/contracts/interactive_domain.dart';
import '../../core/ecs/ecs_index.dart';
import '../../core/interactive/interactive.dart';
import 'canvas/circuit_canvas.dart';
import 'diagnostics/anomaly_detector.dart';
import 'diagnostics/result_reporter.dart';
import 'ecs/circuit_ecs_index.dart';

class CircuitDomain extends BaseDomain
    with IConnectionConsumer, InteractionHandlerCapable
    implements IInteractiveDomain {
  late final ConnectionSystem connectionSystem;
  late final StampSystem stampSystem;
  late final OverloadCheckSystem overloadSystem;

  @override
  String get name => 'circuit';

  @override
  IDomainAnalyzer? get analyzer => const _CompositeAnalyzer();

  @override
  List<EcsSystem> buildSystems(EcsWorld world) {
    connectionSystem = ConnectionSystem();
    stampSystem = StampSystem();
    overloadSystem = OverloadCheckSystem();

    if (world is EcsResource) {
      world.setResource<EventQueueResource>(EventQueueResource());
    }

    return [
      connectionSystem,
      stampSystem,
      MnaSystem(),
      GaussSolveSystem(),
      overloadSystem,
      EventApplySystem(),
      LightingStateSystem(),
    ];
  }

  @override
  void preTick(EcsWorld world) {
    overloadSystem.clearManualPowers();
  }

  @override
  Widget buildCanvas(BuildContext context, EcsWorld world) {
    return CircuitCanvas(world: world);
  }

  @override
  bool dispatchInteraction(
    EcsWorld world,
    String action, {
    int? target,
    Map<String, Object?> payload = const {},
  }) {
    if (action != 'toggle' || target == null) return false;

    final entity = world.getEntity(target);
    final switchComp = entity?.get<SwitchComponent>();
    if (switchComp == null) return false;

    world.replaceComponent<SwitchComponent>(
      target,
      switchComp.copyWith(isOpen: !switchComp.isOpen),
    );
    return true;
  }

  @override
  Map<String, Object?> snapshotResult(EcsWorld world) {
    if (world is! EcsResource) return const {};

    final result = world.getResource<SolveResultResource>();
    if (result == null) return const {};

    return {
      'voltages': List<double>.unmodifiable(result.voltages),
      'nodeVoltages': Map<String, double>.unmodifiable(result.nodeVoltages),
      'perComponentVoltage': Map<int, double>.unmodifiable(
        result.perComponent.map((id, value) => MapEntry(id, value.voltage)),
      ),
      'perComponentCurrent': Map<int, double>.unmodifiable(
        result.perComponent.map((id, value) => MapEntry(id, value.current)),
      ),
      'perComponentPower': Map<int, double>.unmodifiable(
        result.perComponent.map((id, value) => MapEntry(id, value.power)),
      ),
    };
  }

  @override
  void registerInteractionHandlers(HandlerRegistry registry) {
    registry.register(
      HandlerKey(role: ElementRole.controlHandle, gesture: GestureKind.tap),
      (world, event) {
        final entityId = event.metadata['entityId'] as int?;
        if (entityId == null) return false;
        final entity = world.getEntity(entityId);
        final switchComp = entity?.get<SwitchComponent>();
        if (switchComp == null) return false;
        world.replaceComponent<SwitchComponent>(
          entityId,
          switchComp.copyWith(isOpen: !switchComp.isOpen),
        );
        return true;
      },
    );
  }

  @override
  void onConnectionsResolved(List<(String, String)> connections) {
    connectionSystem.setConnections(connections);
  }
}

/// 把 ResultReporter + AnomalyDetector 串成单一 analyzer。
///
/// 顺序：先 detector（异常优先），后 reporter（语义化状态），保证 UI 列表里
/// 错误/警告永远排在普通状态之上。
class _CompositeAnalyzer implements IDomainAnalyzer {
  const _CompositeAnalyzer();

  @override
  List<DiagnosticReport> analyze(EcsWorld world) {
    return [
      ...const AnomalyDetector().analyze(world),
      ...const ResultReporter().analyze(world),
    ];
  }
}
