import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:egplab/core/contracts/diagnostics.dart';
import 'package:egplab/core/contracts/domain.dart';
import 'package:egplab/core/contracts/validation.dart';
import 'package:egplab/core/ecs/ecs_index.dart';
import 'package:egplab/core/services/domain_router.dart';

/// 协约层 + 路由层单元测试（T-1/T-2/T-3）。
void main() {
  group('T-2: ValidationResult / ValidationError', () {
    test('valid() 返回常量空错误结果', () {
      final r = ValidationResult.valid();
      expect(r.isValid, isTrue);
      expect(r.errors, isEmpty);
      expect(identical(r, ValidationResult.valid()), isTrue);
    });

    test('invalid(errors).toJson() 含 isValid + errors 数组', () {
      final r = ValidationResult.invalid([
        const ValidationError(
          code: ErrorCode.unknownKind,
          target: 'C1',
          messageEn: 'Unknown kind "battary"',
          messageZh: '未知元件类型',
          meta: {
            'available': ['battery'],
          },
        ),
      ]);
      expect(r.isValid, isFalse);
      final json = r.toJson();
      expect(json['isValid'], false);
      expect((json['errors'] as List).length, 1);
      expect((json['errors'] as List).first['code'], 'unknownKind');
      expect((json['errors'] as List).first['meta']['available'], ['battery']);
    });
  });

  group('T-3: DiagnosticReport', () {
    test('toJson 省略空 referencedEntityIds 与空 data', () {
      const r = DiagnosticReport(
        code: DiagnosticCode.bulbNormal,
        severity: Severity.info,
        messageEn: 'bulb normal',
        messageZh: '灯泡正常',
      );
      final json = r.toJson();
      expect(json.containsKey('referencedEntityIds'), isFalse);
      expect(json.containsKey('data'), isFalse);
      expect(json['severity'], 'info');
    });
  });

  group('T-1: DomainRouter', () {
    setUp(() {
      // 路由器是单例，每个测试前清空。
      DomainRouter.instance.clear();
    });

    test('register + resolve 正常流程', () {
      final fake = _FakeDomain('circuit');
      DomainRouter.instance.register(fake);

      expect(DomainRouter.instance.resolve('circuit'), same(fake));
      expect(DomainRouter.instance.registeredDomains, ['circuit']);
    });

    test('重复注册同名 domain 抛 StateError', () {
      DomainRouter.instance.register(_FakeDomain('circuit'));
      expect(
        () => DomainRouter.instance.register(_FakeDomain('circuit')),
        throwsA(isA<StateError>()),
      );
    });

    test('resolve 未注册 → DomainNotRegisteredError 含已注册列表', () {
      DomainRouter.instance.register(_FakeDomain('circuit'));
      try {
        DomainRouter.instance.resolve('chemistry');
        fail('expected DomainNotRegisteredError');
      } on DomainNotRegisteredError catch (e) {
        expect(e.requested, 'chemistry');
        expect(e.registered, ['circuit']);
        expect(e.toString(), contains('chemistry'));
        expect(e.toString(), contains('circuit'));
      }
    });

    test('tryResolve 未注册 → null（友好降级）', () {
      expect(DomainRouter.instance.tryResolve('chemistry'), isNull);
    });

    test('clear() 清空所有注册（测试用）', () {
      DomainRouter.instance.register(_FakeDomain('circuit'));
      DomainRouter.instance.clear();
      expect(DomainRouter.instance.registeredDomains, isEmpty);
    });

    test('registeredDomains 是不可变快照', () {
      DomainRouter.instance.register(_FakeDomain('a'));
      final snap = DomainRouter.instance.registeredDomains;
      expect(() => snap.add('b'), throwsUnsupportedError);
    });
  });
}

/// 测试用最小 IDomain 实现 —— 仅 name 字段有意义，其它返回桩。
class _FakeDomain implements IDomain {
  @override
  final String name;

  _FakeDomain(this.name);

  @override
  IComponentRegistry get componentRegistry => _NullRegistry();

  @override
  void setupSystems(EcsWorld world) {}

  @override
  EcsSystemDriver get driver => throw StateError(
    '_FakeDomain.driver not available; router tests do not tick.',
  );

  @override
  IDomainAnalyzer? get analyzer => null;

  @override
  void preTick(EcsWorld world) {}

  @override
  void postTick(EcsWorld world) {}

  @override
  Widget buildCanvas(BuildContext context, EcsWorld world) =>
      const SizedBox.shrink();
}

class _NullRegistry implements IComponentRegistry {
  @override
  bool hasKind(String kind) => false;
  @override
  Set<String> portsOf(String kind) => const {};
  @override
  List<String> get registeredKinds => const [];
}
