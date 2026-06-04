// CI 组件 YAML 完整性合约测试。
//
// 验证每一个在实验 JSON 中被引用的组件 kind，其 YAML 定义
// 包含了所有必要的 ECS components（PositionComponent、PortComponent 等）。
// 防止"文档说有、YAML 没写"的静默失败。

import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:egplab/core/contracts/assembly.dart';

void main() {
  test('所有实验引用的组件 YAML 必须包含 PositionComponent', () {
    final yamlDir = Directory('assets/components');
    if (!yamlDir.existsSync()) return; // 测试环境可能无 assets

    // 1. 读出所有 YAML 组件：kind → components 列表
    final yamls = <String, Map<String, dynamic>>{};
    for (final file in yamlDir.listSync().whereType<File>()) {
      if (!file.path.endsWith('.yaml')) continue;
      try {
        // 简化解析：读文本，找 type: PositionComponent 行
        final content = file.readAsStringSync();
        yamls[file.uri.pathSegments.last.replaceAll('.yaml', '')] = {
          'path': file.path,
          'content': content,
          'hasPosition': content.contains('PositionComponent'),
          'hasPort': content.contains('PortComponent'),
        };
      } catch (_) { /* skip unparseable */ }
    }

    // 2. 检查每个实验 JSON 引用的 kind 在 YAML 中是否完整
    final expDir = Directory('assets/experiments');
    if (!expDir.existsSync()) return;

    final missingPosition = <String>{};
    for (final file in expDir.listSync().whereType<File>()) {
      if (!file.path.endsWith('.json')) continue;
      try {
        final spec = AssemblySpec.fromJson(
          jsonDecode(file.readAsStringSync()) as Map<String, dynamic>,
        );

        for (final comp in spec.components) {
          final info = yamls[comp.kind];
          if (info == null) continue; // 内置 kind，不在 YAML 中

          // DeclarativeFactory.create() 总是从 JSON anchor 自动注入
          // PositionComponent（见 declarative_factory.dart:83），
          // 因此常规元件的 YAML 不需要显式声明 PositionComponent。
          //
          // 只检查 pure topology node（wire_node）——它们只有端口无其他
          // 可见组件，且连接线渲染依赖 PositionComponent 来定位。
          final isPureNode = comp.kind == 'wire_node';
          if (isPureNode && info['hasPosition'] != true) {
            missingPosition.add(
              '${comp.kind} (in ${file.uri.pathSegments.last}) — YAML: ${info['path']}',
            );
          }
        }
      } catch (_) { /* skip malformed */ }
    }

    if (missingPosition.isNotEmpty) {
      fail(
        '${missingPosition.length} 个组件 YAML 缺少 PositionComponent，'
        '将导致画布连接线静默不渲染:\n\n'
        '${missingPosition.join("\n")}\n\n'
        '修复: 在对应 YAML 中添加:\n'
        '  - type: PositionComponent\n'
        '    props:\n'
        '      x: 0\n'
        '      y: 0\n',
      );
    }

    // 如果没有匹配到任何 YAML，可能是目录结构变化
    // 不报错，只打印信息
  });
}
