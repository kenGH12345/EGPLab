import 'dart:collection';

import 'ecs_system.dart';
import 'ecs_world.dart';

/// ECS 系统调度器 —— 按 [SystemStage] 阶段顺序执行所有注册的系统。
///
/// 替代旧架构中的 `InteractionEngine`。每个 tick 按以下规则执行：
/// 1. 遍历 [SystemStage.values] 的声明顺序。
/// 2. 同一阶段内的 system 按 [systems] 列表的注册顺序执行。
/// 3. 单个 system 抛异常时记录但不中断后续阶段（异常隔离）。
///
/// 用法：
/// ```dart
/// final driver = EcsSystemDriver(
///   world: world,
///   systems: [
///     ConnectionSystem(),    // simulation
///     StampSystem(),         // simulation
///     MnaSystem(),           // solver
///     GaussSolveSystem(),    // solver
///     OverloadCheckSystem(), // postProcess
///     EventApplySystem(),    // postProcess
///   ],
/// );
/// driver.tick();
/// ```
class EcsSystemDriver {
  final EcsWorld world;
  final List<EcsSystem> systems;

  /// 上一次 tick 中各 system 抛出的异常（用于调试）。
  final List<({EcsSystem system, Object error, StackTrace stack})> errors = [];

  List<EcsSystem>? _executionPlan;

  EcsSystemDriver({required this.world, required this.systems});

  /// 注册新 system，等价于 `systems.add(system)`。
  /// 保留以便向后兼容增量注册场景。
  void register(EcsSystem system) {
    systems.add(system);
    _executionPlan = null;
  }

  /// 按阶段顺序执行一次完整 tick。
  void tick({double dt = 0.0}) {
    errors.clear();
    final plan = _executionPlan ??= _buildExecutionPlan();
    for (final system in plan) {
      try {
        system.update(world, dt: dt);
      } catch (e, st) {
        errors.add((system: system, error: e, stack: st));
      }
    }
  }

  List<EcsSystem> _buildExecutionPlan() {
    final result = <EcsSystem>[];
    for (final stage in SystemStage.values) {
      final staged = systems.where((system) => system.stage == stage).toList();
      result.addAll(_sortStage(stage, staged));
    }
    return result;
  }

  List<EcsSystem> _sortStage(SystemStage stage, List<EcsSystem> staged) {
    if (staged.length <= 1) return staged;

    final byId = <String, EcsSystem>{};
    for (final system in staged) {
      if (byId.containsKey(system.systemId)) {
        throw SystemDependencyCycleError(
          stage: stage,
          cycleSystemIds: [system.systemId],
          message: 'Duplicate ECS system id "${system.systemId}" in stage $stage.',
        );
      }
      byId[system.systemId] = system;
    }

    final edges = <String, Set<String>>{
      for (final system in staged) system.systemId: <String>{},
    };
    final inDegree = <String, int>{
      for (final system in staged) system.systemId: 0,
    };

    void addEdge(String from, String to) {
      if (!byId.containsKey(from) || !byId.containsKey(to)) return;
      if (from == to) {
        throw SystemDependencyCycleError(
          stage: stage,
          cycleSystemIds: [from],
          message: 'ECS system "$from" depends on itself in stage $stage.',
        );
      }
      final outgoing = edges[from]!;
      if (outgoing.add(to)) {
        inDegree[to] = inDegree[to]! + 1;
      }
    }

    for (final system in staged) {
      for (final predecessor in system.after) {
        addEdge(predecessor, system.systemId);
      }
      for (final successor in system.before) {
        addEdge(system.systemId, successor);
      }
    }

    final registrationIndex = <String, int>{};
    for (var i = 0; i < staged.length; i++) {
      registrationIndex[staged[i].systemId] = i;
    }

    final ready = Queue<String>.from(
      staged
          .where((system) => inDegree[system.systemId] == 0)
          .map((system) => system.systemId),
    );
    final sorted = <EcsSystem>[];

    while (ready.isNotEmpty) {
      final currentId = ready.removeFirst();
      sorted.add(byId[currentId]!);

      final nextIds = edges[currentId]!.toList()
        ..sort((a, b) => registrationIndex[a]!.compareTo(registrationIndex[b]!));
      for (final nextId in nextIds) {
        final nextDegree = inDegree[nextId]! - 1;
        inDegree[nextId] = nextDegree;
        if (nextDegree == 0) ready.add(nextId);
      }
    }

    if (sorted.length != staged.length) {
      final remaining = inDegree.entries
          .where((entry) => entry.value > 0)
          .map((entry) => entry.key)
          .toList();
      throw SystemDependencyCycleError(
        stage: stage,
        cycleSystemIds: remaining,
        message: 'ECS system dependency cycle in stage $stage: ${remaining.join(' -> ')}',
      );
    }

    return sorted;
  }
}

class SystemDependencyCycleError extends StateError {
  final SystemStage stage;
  final List<String> cycleSystemIds;

  SystemDependencyCycleError({
    required this.stage,
    required this.cycleSystemIds,
    required String message,
  }) : super(message);
}
