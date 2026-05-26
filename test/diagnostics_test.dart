import 'package:flutter_test/flutter_test.dart';
import 'package:egplab/core/contracts/port.dart' show PortDirection;
import 'package:egplab/core/contracts/diagnostics.dart';
import 'package:egplab/core/ecs/ecs_resource_world.dart';
import 'package:egplab/domains/circuit/diagnostics/anomaly_detector.dart';
import 'package:egplab/domains/circuit/diagnostics/result_reporter.dart';
import 'package:egplab/domains/circuit/ecs/circuit_ecs_components.dart';
import 'package:egplab/domains/circuit/ecs/gauss_solve_system.dart'
    show SolveResultResource;

/// T-9 + T-10: ResultReporter 与 AnomalyDetector 单元测试。
void main() {
  group('T-9: ResultReporter', () {
    late EcsResourceWorld world;
    const reporter = ResultReporter();

    setUp(() {
      world = EcsResourceWorld();
    });

    test('actualPower < 30% rated → BULB_DIM', () {
      world.spawn([
        const RatedPowerComponent(ratedPower: 1.0),
        BurnoutComponent(destroyed: false, actualPower: 0.1),
      ]);
      final reports = reporter.analyze(world);
      expect(reports.length, 1);
      expect(reports.first.code, DiagnosticCode.bulbDim);
      expect(reports.first.severity, Severity.info);
    });

    test('30%~110% → BULB_NORMAL', () {
      world.spawn([
        const RatedPowerComponent(ratedPower: 1.0),
        BurnoutComponent(destroyed: false, actualPower: 0.9),
      ]);
      final reports = reporter.analyze(world);
      expect(reports.first.code, DiagnosticCode.bulbNormal);
    });

    test('>110% 未烧毁 → BULB_OVERLOAD', () {
      world.spawn([
        const RatedPowerComponent(ratedPower: 1.0),
        BurnoutComponent(destroyed: false, actualPower: 1.5),
      ]);
      final reports = reporter.analyze(world);
      expect(reports.first.code, DiagnosticCode.bulbOverload);
      expect(reports.first.severity, Severity.warning);
    });

    test('destroyed → BULB_BURNT (优先级最高)', () {
      world.spawn([
        const RatedPowerComponent(ratedPower: 1.0),
        BurnoutComponent(destroyed: true, actualPower: 5.0),
      ]);
      final reports = reporter.analyze(world);
      expect(reports.first.code, DiagnosticCode.bulbBurnt);
      expect(reports.first.severity, Severity.error);
    });
  });

  group('T-10: AnomalyDetector', () {
    late EcsResourceWorld world;
    const detector = AnomalyDetector();

    setUp(() {
      world = EcsResourceWorld();
    });

    test('Burnout.destroyed → OVERLOAD_BURNOUT', () {
      world.spawn([
        const ResistanceComponent(resistance: double.infinity),
        BurnoutComponent(destroyed: true, actualPower: 5.0),
      ]);
      final reports = detector.analyze(world);
      expect(
        reports.any((r) => r.code == DiagnosticCode.overloadBurnout),
        isTrue,
      );
    });

    test('大电流 + 低电阻 → SHORT_CIRCUIT', () {
      final id = world.spawn([
        const ResistanceComponent(resistance: 0.001),
        const PortComponent(key: 'a', direction: PortDirection.input),
        const PortComponent(key: 'b', direction: PortDirection.output),
      ]).id;
      world.setResource(
        SolveResultResource(
          voltages: const [],
          nodeVoltages: const {},
          perComponent: {id: (voltage: 0.5, current: 500.0, power: 250.0)},
        ),
      );
      final reports = detector.analyze(world);
      expect(reports.any((r) => r.code == DiagnosticCode.shortCircuit), isTrue);
    });

    test('电源 + 闭合开关 + 全 0 电流 → OPEN_CIRCUIT', () {
      world.spawn([
        const VoltageSourceComponent(voltage: 9.0, internalResistance: 0.001),
      ]);
      final swId = world.spawn([
        SwitchComponent(isOpen: false),
        const ResistanceComponent(resistance: 0.001),
      ]).id;
      world.setResource(
        SolveResultResource(
          voltages: const [],
          nodeVoltages: const {},
          perComponent: {swId: (voltage: 0.0, current: 0.0, power: 0.0)},
        ),
      );
      final reports = detector.analyze(world);
      expect(reports.any((r) => r.code == DiagnosticCode.openCircuit), isTrue);
    });

    test('未在 SolveResult 中的电阻元件 → ISOLATED_COMPONENT', () {
      final id = world.spawn([const ResistanceComponent(resistance: 100.0)]).id;
      world.setResource(
        SolveResultResource(
          voltages: const [],
          nodeVoltages: const {},
          perComponent: const {},
        ),
      );
      final reports = detector.analyze(world);
      expect(
        reports.any(
          (r) =>
              r.code == DiagnosticCode.isolatedComponent &&
              r.referencedEntityIds.contains(id),
        ),
        isTrue,
      );
    });
  });
}
