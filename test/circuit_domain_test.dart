import 'package:flutter_test/flutter_test.dart';
import 'package:egplab/core/ecs/ecs_resource_world.dart';
import 'package:egplab/domains/circuit/circuit_domain.dart';
import 'support/test_yaml_warmup.dart';

/// T-6: CircuitDomain 单元测试。
void main() {
  setUpAll(() {
    // CircuitDomain 构造时读 DeclarativeFactory 的 registry，需要先 warmUp。
    ensureFactoryWarmed();
  });

  test('name = "circuit"', () {
    final dom = CircuitDomain();
    expect(dom.name, 'circuit');
  });

  test('analyzer 非 null（AnomalyDetector + ResultReporter 复合）', () {
    final dom = CircuitDomain();
    expect(dom.analyzer, isNotNull);
  });

  test('componentRegistry 暴露已注册 kind（battery 等）', () {
    final dom = CircuitDomain();
    final kinds = dom.componentRegistry.registeredKinds;
    expect(kinds, contains('battery'));
    expect(kinds, contains('bulb'));
    // portsOf('battery') 应该含 positive/negative
    expect(
      dom.componentRegistry.portsOf('battery'),
      containsAll(['positive', 'negative']),
    );
  });

  test('setupSystems 之后 driver 可用，未调用前抛 StateError', () {
    final dom = CircuitDomain();
    expect(() => dom.driver, throwsStateError);

    final world = EcsResourceWorld();
    dom.setupSystems(world);
    expect(dom.driver, isNotNull);
    expect(dom.connectionSystem, isNotNull);
    expect(dom.overloadSystem, isNotNull);
  });
}
