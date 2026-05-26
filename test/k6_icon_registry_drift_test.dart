// K-6 ComponentWidget._resolveIcon 防漂移测试。
//
// 验收标准 (AC-K-6-1, AC-K-6-2, AC-K-6-3)：
// AC-K-6-1: 19 个 yaml icon 名全部断言通过（非 question_mark）
// AC-K-6-2: 故意伪造 _resolveIcon 中分支返回 question_mark → 测试 fail（确认守卫有效）
// AC-K-6-3: 测试运行时间 < 200ms
//
// 这是"注册表漂移反模式"的标准防御手法：
// 把分布式维护点（每加 yaml icon 都要回写 switch 表）用一个单元测试串起来。

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';
import 'package:egplab/widgets/component_widget.dart';

void main() {
  group('K-6 _resolveIcon 防漂移', () {
    test('AC-K-6-1+3: 所有 yaml icon 字段都命中显式映射（< 200ms）', () async {
      final stopwatch = Stopwatch()..start();
      final dir = Directory('assets/components');
      expect(await dir.exists(), isTrue, reason: 'assets/components 目录应存在');

      final iconNames = <String>{};
      final yamlFiles = dir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.yaml'))
          .toList();
      expect(
        yamlFiles.length,
        greaterThanOrEqualTo(19),
        reason: '应至少 19 个 yaml 元件文件',
      );

      for (final f in yamlFiles) {
        final doc = loadYaml(await f.readAsString());
        if (doc is! YamlMap) continue;
        final components = doc['components'];
        if (components is! YamlList) continue;
        for (final comp in components) {
          if (comp is! YamlMap) continue;
          final props = comp['props'];
          if (props is! YamlMap) continue;
          final icon = props['icon'];
          if (icon is String && icon.isNotEmpty) {
            iconNames.add(icon);
          }
        }
      }

      expect(iconNames, isNotEmpty, reason: '至少应收集到一些 icon 名');

      final unmapped = <String>[];
      for (final name in iconNames) {
        final resolved = ComponentWidget.resolveIconForTest(name);
        if (resolved == Icons.question_mark) {
          unmapped.add(name);
        }
      }

      expect(
        unmapped,
        isEmpty,
        reason:
            '以下 yaml icon 未在 _resolveIcon 中映射，会显示问号: $unmapped\n'
            '请在 lib/widgets/component_widget.dart 的 _resolveIcon switch 表中添加映射。',
      );

      stopwatch.stop();
      expect(
        stopwatch.elapsedMilliseconds,
        lessThan(200),
        reason: 'AC-K-6-3: 防漂移测试应在 200ms 内完成',
      );
    });

    test('AC-K-6-1 子集: 已知 yaml icon 显式校验（防止 yaml 解析跳过的回归）', () {
      // 这些 icon 名覆盖所有 yaml 元件文件的 icon 字段。
      const expectedIconNames = [
        // 电路域 (9)
        'battery_full', 'toggle_on', 'toggle_off', 'lightbulb',
        'lightbulb_outline', 'linear_scale', 'electrical_services',
        'bolt', 'highlight',
        // 浮力域 (5)
        'spa', 'square', 'terrain', 'water_drop', 'park',
        // 杠杆域 (3)
        'horizontal_rule', 'crop_portrait', 'crop_square',
        // 光学域 (3)
        'wb_sunny', 'water', 'crop_landscape',
      ];

      for (final name in expectedIconNames) {
        final resolved = ComponentWidget.resolveIconForTest(name);
        expect(
          resolved,
          isNot(Icons.question_mark),
          reason: 'icon "$name" 应有显式映射，但回退到 question_mark',
        );
      }
    });

    test('AC-K-6-2: question_mark 守卫语义（未知 icon 名返回 question_mark）', () {
      final resolved = ComponentWidget.resolveIconForTest(
        'this_icon_does_not_exist_99',
      );
      expect(
        resolved,
        Icons.question_mark,
        reason: 'fallback 守卫应仍可达——这是防漂移测试的反向证据',
      );
    });

    test('battery_full 已映射到 battery_charging_full（Windows 渲染稳定）', () {
      final resolved = ComponentWidget.resolveIconForTest('battery_full');
      expect(
        resolved,
        Icons.battery_charging_full,
        reason:
            'DEC-2026-05-K-5: battery_full 应映射到 battery_charging_full（codepoint 0xe1a3）',
      );
    });
  });
}
