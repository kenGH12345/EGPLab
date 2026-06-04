import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:egplab/core/services/domain_router.dart';
import 'package:egplab/domains/circuit/circuit_domain.dart';
import 'package:egplab/domains/circuit/ecs/circuit_ecs_components.dart';
import 'package:egplab/domains/circuit/ecs/lighting_state_component.dart';
import 'package:egplab/core/services/experiment_library_loader.dart';
import 'package:egplab/providers/experiment_provider.dart';
import '../test/support/test_yaml_warmup.dart';

void main() {
  setUpAll(ensureFactoryWarmed);

  setUp(() {
    DomainRouter.instance.clear();
    DomainRouter.instance.register(CircuitDomain());
  });

  test('开关断开→灯泡 off 最小复现', () {
    final provider = ExperimentProvider();
    final spec = ExperimentLibraryLoader.parseFromJsonString(jsonEncode({
      'domain': 'circuit',
      'components': [
        {
          'id': 'bat',
          'kind': 'battery',
          'props': {'voltage': 1.5, 'internalResistance': 0.1},
          'anchor': {'x': 50.0, 'y': 100.0},
        },
        {
          'id': 'sw',
          'kind': 'switch',
          'props': {'isOpen': false},
          'anchor': {'x': 150.0, 'y': 100.0},
        },
        {
          'id': 'bulb',
          'kind': 'bulb',
          'props': {'resistance': 10.0, 'ratedPower': 5.0},
          'anchor': {'x': 250.0, 'y': 100.0},
        },
      ],
      'connections': [
        {'from': 'bat/positive', 'to': 'sw/a'},
        {'from': 'sw/b', 'to': 'bulb/a'},
        {'from': 'bulb/b', 'to': 'bat/negative'},
      ],
    }));
    provider.loadAssembly(spec);
    provider.tick();

    // 打印所有实体
    print('=== 实体 ===');
    for (final e in provider.components) {
      final sw = e.get<SwitchComponent>();
      final r = e.get<ResistanceComponent>();
      final rp = e.get<RatedPowerComponent>();
      final ls = e.get<LightingStateComponent>();
      print('  id=${e.id}: sw=${sw != null} r=${r != null} rp=${rp != null} ls=${ls != null}');
      if (sw != null) print('    sw.isOpen=${sw.isOpen}');
      if (r != null) print('    r.resistance=${r.resistance}');
      if (ls != null) print('    ls.state=${ls.state}');
    }

    // 验证开关存在且闭合
    final swEntity = provider.components.firstWhere(
      (e) => e.get<SwitchComponent>() != null,
    );
    final swComp = swEntity.get<SwitchComponent>()!;
    print('开关状态: isOpen=${swComp.isOpen}');
    expect(swComp.isOpen, isFalse, reason: '开关应闭合');

    // 验证灯泡有 LightingState 且非 off
    final bulbEntity = provider.components.firstWhere(
      (e) => e.get<RatedPowerComponent>() != null,
    );
    final ls = bulbEntity.get<LightingStateComponent>();
    print('灯泡 LightingState: ${ls?.state}');
    expect(ls, isNotNull, reason: '灯泡应有 LightingStateComponent');
    expect(ls!.state, isNot(LightingState.off),
        reason: '开关闭合时灯泡应非 off');

    // 打开开关
    provider.toggleSwitch(swEntity.id);
    provider.tick();

    final swComp2 = swEntity.get<SwitchComponent>()!;
    print('打开后开关状态: isOpen=${swComp2.isOpen}');
    expect(swComp2.isOpen, isTrue, reason: '开关应断开');

    // 验证灯泡 off
    final ls2 = bulbEntity.get<LightingStateComponent>()!;
    print('打开后灯泡 LightingState: ${ls2.state}');
    expect(ls2.state, LightingState.off,
        reason: '开关断开后灯泡应 off');
  });
}
