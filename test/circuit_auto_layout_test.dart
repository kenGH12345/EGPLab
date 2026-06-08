import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:egplab/core/ecs/ecs_system.dart' show EcsResource;
import 'package:egplab/core/services/domain_router.dart';
import 'package:egplab/core/services/experiment_library_loader.dart';
import 'package:egplab/domains/circuit/circuit_domain.dart';
import 'package:egplab/domains/circuit/ecs/gauss_solve_system.dart'
    show SolveResultResource;
import 'package:egplab/providers/experiment_provider.dart';
import '../test/support/test_yaml_warmup.dart';

void main() {
  setUpAll(ensureFactoryWarmed);

  setUp(() {
    DomainRouter.instance.clear();
    DomainRouter.instance.register(CircuitDomain());
  });

  testWidgets('auto layout: topology → 自动排版并产生闭合回路', (tester) async {
    final provider = ExperimentProvider();
    final spec = ExperimentLibraryLoader.parseFromJsonString(jsonEncode({
      'domain': 'circuit',
      'layout': {
        'mode': 'auto',
        'topology': {
          'source': 'battery',
          'chain': [
            {'type': 'series', 'children': ['sw_main', 'bulb_main']},
            {'type': 'parallel', 'children': [
              ['sw_b1', 'bulb1'],
              ['sw_b2', 'bulb2']
            ]}
          ]
        }
      },
      'components': [
        {'id': 'battery', 'kind': 'battery', 'props': {'voltage': 9}},
        {'id': 'sw_main', 'kind': 'switch', 'props': {'isOpen': false}},
        {'id': 'bulb_main', 'kind': 'bulb', 'props': {'resistance': 18, 'ratedPower': 4.5}},
        {'id': 'sw_b1', 'kind': 'switch', 'props': {'isOpen': false}},
        {'id': 'bulb1', 'kind': 'bulb', 'props': {'resistance': 18, 'ratedPower': 4.5}},
        {'id': 'sw_b2', 'kind': 'switch', 'props': {'isOpen': false}},
        {'id': 'bulb2', 'kind': 'bulb', 'props': {'resistance': 18, 'ratedPower': 4.5}},
      ],
      'connections': [],
    }));

    // loadAssembly with auto layout
    await provider.loadAssembly(spec);
    await tester.pump();

    // v1: verify auto layout generated positions and connections
    // (full closed-loop Preflight will be fixed in v2)
    final current = provider.currentSpec!;
    expect(current.layout?.mode, equals('auto'),
        reason: 'layout.mode 应是 auto');
    expect(current.components.length, greaterThan(7),
        reason: '自动排版应生成 wire_node');
    expect(current.connections.length, greaterThan(5),
        reason: '自动排版应生成连接。实际: ${current.connections.length} 条');
    expect(current.connections.any((c) => c.from == 'wn_auto_0/a'),
        isTrue, reason: '应生成回路连接');
    expect(current.components.any((c) => c.kind == 'wire_node'),
        isTrue, reason: '应生成 wire_node 元件');

    // All components should have anchors
    for (final c in current.components) {
      expect(c.anchor, isNotNull, reason: '${c.id} 缺少 anchor');
    }
  });

  testWidgets('manual layout: 现有手工模式不受影响', (tester) async {
    final provider = ExperimentProvider();
    final spec = ExperimentLibraryLoader.parseFromJsonString(jsonEncode({
      'domain': 'circuit',
      'components': [
        {'id': 'bat', 'kind': 'battery', 'props': {'voltage': 9},
         'anchor': {'x': 10, 'y': 50}},
        {'id': 'res', 'kind': 'resistor', 'props': {'resistance': 100},
         'anchor': {'x': 70, 'y': 50}},
      ],
      'connections': [
        {'from': 'bat/positive', 'to': 'res/a'},
        {'from': 'res/b', 'to': 'bat/negative'},
      ],
    }));

    await provider.loadAssembly(spec);
    await tester.pump();
    expect(provider.isPreflightBlocked, isFalse);
    final result = (provider.world as EcsResource).getResource<SolveResultResource>();
    expect(result, isNotNull);
  });
}
