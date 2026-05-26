import 'package:flutter_test/flutter_test.dart';
import 'package:egplab/core/contracts/assembly.dart';
import 'package:egplab/core/contracts/domain.dart';
import 'package:egplab/core/contracts/validation.dart';
import 'package:egplab/core/services/spec_validator.dart';

/// T-5: SpecValidator 单元测试 —— 覆盖 6 个 ErrorCode + 1 个有效路径。
void main() {
  const validator = SpecValidator();
  final registry = _StubRegistry({
    'battery': {'positive', 'negative'},
    'bulb': {'a', 'b'},
  });

  test('valid spec → ValidationResult.valid', () {
    final spec = AssemblySpec(
      domain: 'circuit',
      components: const [
        ComponentDecl(id: 'B', kind: 'battery', props: {}),
        ComponentDecl(id: 'L', kind: 'bulb', props: {}),
      ],
      connections: const [
        ConnectionDecl(from: 'B/positive', to: 'L/a'),
        ConnectionDecl(from: 'L/b', to: 'B/negative'),
      ],
    );
    expect(validator.validate(spec, registry).isValid, isTrue);
  });

  test('emptyComponents 短路返回（不再继续累计）', () {
    final spec = const AssemblySpec(
      domain: 'circuit',
      components: [],
      connections: [],
    );
    final r = validator.validate(spec, registry);
    expect(r.isValid, isFalse);
    expect(r.errors.length, 1);
    expect(r.errors.first.code, ErrorCode.emptyComponents);
  });

  test('unknownKind 错误含 available 列表', () {
    final spec = AssemblySpec(
      domain: 'circuit',
      components: const [
        ComponentDecl(id: 'X', kind: 'battary', props: {}), // typo
      ],
      connections: const [],
    );
    final r = validator.validate(spec, registry);
    expect(r.isValid, isFalse);
    final err = r.errors.firstWhere((e) => e.code == ErrorCode.unknownKind);
    expect(err.target, 'X');
    expect(err.meta['available'], containsAll(['battery', 'bulb']));
  });

  test('duplicateComponentId 报告每个重复 id 一次', () {
    final spec = AssemblySpec(
      domain: 'circuit',
      components: const [
        ComponentDecl(id: 'B', kind: 'battery', props: {}),
        ComponentDecl(id: 'B', kind: 'bulb', props: {}),
      ],
      connections: const [],
    );
    final r = validator.validate(spec, registry);
    final dup = r.errors.firstWhere(
      (e) => e.code == ErrorCode.duplicateComponentId,
    );
    expect(dup.target, 'B');
    expect(dup.meta['count'], 2);
  });

  test('malformedConnection: 端点不含斜杠', () {
    final spec = AssemblySpec(
      domain: 'circuit',
      components: const [ComponentDecl(id: 'B', kind: 'battery', props: {})],
      connections: const [
        ConnectionDecl(from: 'just-a-string', to: 'B/positive'),
      ],
    );
    final r = validator.validate(spec, registry);
    expect(
      r.errors.any((e) => e.code == ErrorCode.malformedConnection),
      isTrue,
    );
  });

  test('componentNotFound: connection 引用未声明的 id', () {
    final spec = AssemblySpec(
      domain: 'circuit',
      components: const [ComponentDecl(id: 'B', kind: 'battery', props: {})],
      connections: const [
        ConnectionDecl(from: 'GHOST/positive', to: 'B/negative'),
      ],
    );
    final r = validator.validate(spec, registry);
    expect(r.errors.any((e) => e.code == ErrorCode.componentNotFound), isTrue);
  });

  test('portNotFound: 端口名未在 kind 声明', () {
    final spec = AssemblySpec(
      domain: 'circuit',
      components: const [
        ComponentDecl(id: 'B', kind: 'battery', props: {}),
        ComponentDecl(id: 'L', kind: 'bulb', props: {}),
      ],
      connections: const [
        ConnectionDecl(from: 'B/red', to: 'L/a'), // battery 没有 red 端口
      ],
    );
    final r = validator.validate(spec, registry);
    final portErr = r.errors.firstWhere(
      (e) => e.code == ErrorCode.portNotFound,
    );
    expect(portErr.meta['port'], 'red');
    expect(
      (portErr.meta['availablePorts'] as List),
      containsAll(['positive', 'negative']),
    );
  });

  test('收集多种错误 —— 一次返回完整诊断（DEC-G）', () {
    final spec = AssemblySpec(
      domain: 'circuit',
      components: const [
        ComponentDecl(id: 'X', kind: 'unknown_kind', props: {}),
        ComponentDecl(id: 'X', kind: 'bulb', props: {}), // duplicate id
      ],
      connections: const [ConnectionDecl(from: 'malformed', to: 'X/missing')],
    );
    final r = validator.validate(spec, registry);
    final codes = r.errors.map((e) => e.code).toSet();
    expect(
      codes,
      containsAll([
        ErrorCode.duplicateComponentId,
        ErrorCode.unknownKind,
        ErrorCode.malformedConnection,
      ]),
    );
  });
}

/// 测试桩：直接喂 kind→portKeys 映射的最小 IComponentRegistry。
class _StubRegistry implements IComponentRegistry {
  final Map<String, Set<String>> _kinds;

  _StubRegistry(this._kinds);

  @override
  bool hasKind(String kind) => _kinds.containsKey(kind);

  @override
  Set<String> portsOf(String kind) => _kinds[kind] ?? const {};

  @override
  List<String> get registeredKinds => _kinds.keys.toList()..sort();
}
