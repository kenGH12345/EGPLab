import 'package:flutter_test/flutter_test.dart';
import 'package:egplab/core/contracts/assembly.dart';
import 'package:egplab/core/services/experiment_library_loader.dart';
import 'package:egplab/core/services/spec_metadata.dart';

/// T-7 + T-8 测试：SpecMetadata + ExperimentLibraryLoader.parseFromJsonString。
void main() {
  group('T-7: SpecMetadata', () {
    test('toJson 省略 null 字段', () {
      const m = SpecMetadata(title: 'Hello');
      expect(m.toJson(), {'title': 'Hello'});
    });

    test('fromJson 处理空字段', () {
      final m = SpecMetadata.fromJson({
        'title': 'X',
        'tags': ['a', 'b'],
      });
      expect(m.title, 'X');
      expect(m.description, isNull);
      expect(m.tags, ['a', 'b']);
    });

    test('AssemblySpec 不含 metadata 字段时仍能 fromJson（向后兼容）', () {
      final spec = AssemblySpec.fromJson({
        'domain': 'circuit',
        'components': [
          {
            'id': 'B',
            'kind': 'battery',
            'props': {'voltage': 9.0},
          },
        ],
        'connections': [],
      });
      expect(spec.metadata, isNull);
      expect(spec.components.length, 1);
    });

    test('AssemblySpec 含 metadata 时 fromJson 解析正确', () {
      final spec = AssemblySpec.fromJson({
        'domain': 'circuit',
        'metadata': {'title': '入门实验', 'difficulty': 'beginner'},
        'components': [
          {'id': 'B', 'kind': 'battery', 'props': {}},
        ],
        'connections': [],
      });
      expect(spec.metadata!.title, '入门实验');
      expect(spec.metadata!.difficulty, 'beginner');
    });

    test('toJson 含 metadata 时输出 metadata 字段', () {
      final spec = AssemblySpec(
        domain: 'circuit',
        metadata: const SpecMetadata(title: 't'),
        components: const [],
        connections: const [],
      );
      expect(spec.toJson()['metadata'], {'title': 't'});
    });
  });

  group('T-8: ExperimentLibraryLoader.parseFromJsonString', () {
    test('正常 JSON → AssemblySpec', () {
      final spec = ExperimentLibraryLoader.parseFromJsonString('''
        {
          "domain": "circuit",
          "metadata": {"title": "Demo"},
          "components": [{"id": "B", "kind": "battery", "props": {}}],
          "connections": []
        }
      ''');
      expect(spec.domain, 'circuit');
      expect(spec.metadata!.title, 'Demo');
    });

    test('损坏 JSON → 抛 FormatException 由调用方捕获', () {
      expect(
        () => ExperimentLibraryLoader.parseFromJsonString('not-json'),
        throwsA(anyOf(isA<FormatException>(), isA<Exception>())),
      );
    });

    test('根节点非 Map → FormatException', () {
      expect(
        () => ExperimentLibraryLoader.parseFromJsonString('[1,2,3]'),
        throwsA(isA<FormatException>()),
      );
    });
  });
}
