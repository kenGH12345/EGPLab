/// AnomalyDetector —— 后求解阶段的电路异常检测器。
///
/// 通过读取 [SolveResultResource] 来判断：
/// - SHORT_CIRCUIT  : 大电流 + 低回路电阻
/// - OPEN_CIRCUIT   : 闭合开关 + 电源存在 + 0 电流
/// - OVERLOAD_BURNOUT : Burnout.destroyed == true
/// - ISOLATED_COMPONENT : 求解结果中无该元件（拓扑孤岛）
///
/// 与 [ResultReporter] 不同：本类只关心"故障"，不报告正常状态。
library;

import '../../../core/contracts/diagnostics.dart';
import '../../../core/contracts/domain.dart';
import '../../../core/ecs/ecs_system.dart' show EcsResource;
import '../../../core/ecs/ecs_world.dart';
import '../ecs/circuit_ecs_components.dart';
import '../ecs/gauss_solve_system.dart' show SolveResultResource;
import 'thresholds.dart';

class AnomalyDetector implements IDomainAnalyzer {
  const AnomalyDetector();

  @override
  List<DiagnosticReport> analyze(EcsWorld world) {
    final reports = <DiagnosticReport>[];
    _detectBurnouts(world, reports);
    _detectShortCircuit(world, reports);
    _detectOpenCircuit(world, reports);
    _detectIsolatedComponents(world, reports);
    return reports;
  }

  void _detectBurnouts(EcsWorld world, List<DiagnosticReport> out) {
    for (final (id, burnout) in world.query1<BurnoutComponent>()) {
      if (!burnout.destroyed) continue;
      out.add(
        DiagnosticReport(
          code: DiagnosticCode.overloadBurnout,
          severity: Severity.error,
          messageEn: 'Component #$id burnt out due to overload.',
          messageZh: '元件 #$id 因过载烧毁。',
          referencedEntityIds: [id],
          data: {
            if (burnout.actualPower != null) 'actualPower': burnout.actualPower,
          },
        ),
      );
    }
  }

  void _detectShortCircuit(EcsWorld world, List<DiagnosticReport> out) {
    if (world is! EcsResource) return;
    final solve = world.getResource<SolveResultResource>();
    if (solve == null) return;
    for (final entry in solve.perComponent.entries) {
      final r = entry.value;
      if (r.current.abs() < CircuitThresholds.shortCircuitCurrent) continue;
      // 单个元件视角：电压 / 电流 ≈ 元件电阻；低阻 + 大电流 → 短路热点
      final approxResistance = r.current == 0
          ? double.infinity
          : (r.voltage / r.current).abs();
      if (approxResistance >= CircuitThresholds.shortCircuitResistance) {
        continue;
      }
      out.add(
        DiagnosticReport(
          code: DiagnosticCode.shortCircuit,
          severity: Severity.error,
          messageEn:
              'Short circuit detected: component #${entry.key} carries ${r.current.toStringAsFixed(1)}A '
              'across ${approxResistance.toStringAsFixed(4)}Ω.',
          messageZh:
              '检测到短路：元件 #${entry.key} 电流 ${r.current.toStringAsFixed(1)}A，'
              '近似电阻 ${approxResistance.toStringAsFixed(4)}Ω。',
          referencedEntityIds: [entry.key],
          data: {'current': r.current, 'resistance': approxResistance},
        ),
      );
    }
  }

  void _detectOpenCircuit(EcsWorld world, List<DiagnosticReport> out) {
    // 必须有电源 + 至少一个闭合开关 + 0 电流 才算"开路"
    final hasVoltageSource = world.query1<VoltageSourceComponent>().isNotEmpty;
    if (!hasVoltageSource) return;

    final closedSwitchExists = world.query1<SwitchComponent>().any(
      (tuple) => !tuple.$2.isOpen,
    );
    if (!closedSwitchExists) return;

    if (world is! EcsResource) return;

    final solve = world.getResource<SolveResultResource>();
    if (solve == null) return;
    final allZero = solve.perComponent.values.every(
      (r) => r.current.abs() < 1e-9,
    );
    if (!allZero) return;

    out.add(
      const DiagnosticReport(
        code: DiagnosticCode.openCircuit,
        severity: Severity.warning,
        messageEn: 'Open circuit: voltage source present but no current flows.',
        messageZh: '开路：存在电源但未形成回路（无电流）。',
      ),
    );
  }

  void _detectIsolatedComponents(EcsWorld world, List<DiagnosticReport> out) {
    if (world is! EcsResource) return;
    final solve = world.getResource<SolveResultResource>();
    if (solve == null) return;
    for (final (id, _) in world.query1<ResistanceComponent>()) {
      if (!solve.perComponent.containsKey(id)) {
        out.add(
          DiagnosticReport(
            code: DiagnosticCode.isolatedComponent,
            severity: Severity.warning,
            messageEn:
                'Component #$id is isolated (not part of any closed loop).',
            messageZh: '元件 #$id 处于孤岛状态（不属于任何闭合回路）。',
            referencedEntityIds: [id],
          ),
        );
      }
    }
  }
}
