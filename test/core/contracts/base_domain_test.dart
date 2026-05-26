import 'package:egplab/core/contracts/base_domain.dart';
import 'package:egplab/core/ecs/ecs_index.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeDomain extends BaseDomain {
  @override
  String get name => 'fake';

  @override
  List<EcsSystem> buildSystems(EcsWorld world) => [_FakeSystem()];

  @override
  Widget buildCanvas(BuildContext context, EcsWorld world) {
    return const SizedBox.shrink();
  }
}

class _FakeSystem extends EcsSystem {
  @override
  void update(EcsWorld world, {double dt = 0.0}) {}
}

void main() {
  group('BaseDomain', () {
    test('throws before setupSystems initializes the driver', () {
      final domain = _FakeDomain();

      expect(() => domain.driver, throwsA(isA<StateError>()));
    });

    test('creates a usable system driver after setupSystems', () {
      final domain = _FakeDomain();
      final world = EcsWorld();

      domain.setupSystems(world);

      expect(domain.driver.world, same(world));
      expect(domain.driver.systems, hasLength(1));
      expect(() => domain.driver.tick(), returnsNormally);
    });
  });
}
