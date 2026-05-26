import 'package:flutter_test/flutter_test.dart';
import 'package:egplab/core/ecs/ecs_index.dart';

class RecordingSystem extends EcsSystem {
  final String id;
  final List<String> log;
  final List<double>? dtLog;
  final Set<String> runAfter;
  final Set<String> runBefore;

  const RecordingSystem({
    required this.id,
    required this.log,
    this.dtLog,
    this.runAfter = const {},
    this.runBefore = const {},
  });

  @override
  String get systemId => id;

  @override
  Set<String> get after => runAfter;

  @override
  Set<String> get before => runBefore;

  @override
  void update(EcsWorld world, {double dt = 0.0}) {
    log.add(id);
    dtLog?.add(dt);
  }
}

void main() {
  test('dependency scheduler reorders systems inside the same stage', () {
    final log = <String>[];
    final driver = EcsSystemDriver(
      world: EcsResourceWorld(),
      systems: [
        RecordingSystem(id: 'B', log: log, runAfter: {'A'}),
        RecordingSystem(id: 'A', log: log),
      ],
    );

    driver.tick();

    expect(log, ['A', 'B']);
  });

  test('systems without dependencies keep registration order', () {
    final log = <String>[];
    final driver = EcsSystemDriver(
      world: EcsResourceWorld(),
      systems: [
        RecordingSystem(id: 'A', log: log),
        RecordingSystem(id: 'B', log: log),
      ],
    );

    driver.tick();

    expect(log, ['A', 'B']);
  });

  test('dependency cycles throw SystemDependencyCycleError', () {
    final driver = EcsSystemDriver(
      world: EcsResourceWorld(),
      systems: [
        RecordingSystem(id: 'A', log: <String>[], runAfter: {'B'}),
        RecordingSystem(id: 'B', log: <String>[], runAfter: {'A'}),
      ],
    );

    expect(driver.tick, throwsA(isA<SystemDependencyCycleError>()));
  });

  test('three-system chain respects transitive dependency', () {
    final log = <String>[];
    final driver = EcsSystemDriver(
      world: EcsResourceWorld(),
      systems: [
        RecordingSystem(id: 'C', log: log, runAfter: {'B'}),
        RecordingSystem(id: 'A', log: log),
        RecordingSystem(id: 'B', log: log, runAfter: {'A'}),
      ],
    );

    driver.tick();

    expect(log, ['A', 'B', 'C']);
  });

  test('before constraint is respected', () {
    final log = <String>[];
    final driver = EcsSystemDriver(
      world: EcsResourceWorld(),
      systems: [
        RecordingSystem(id: 'A', log: log, runBefore: {'B'}),
        RecordingSystem(id: 'B', log: log),
      ],
    );

    driver.tick();

    expect(log, ['A', 'B']);
  });

  test('system with no after/before returns empty sets', () {
    final log = <String>[];
    final system = RecordingSystem(id: 'X', log: log);

    expect(system.after, isEmpty);
    expect(system.before, isEmpty);
  });

  test('multiple ticks execute systems in consistent order', () {
    final log = <String>[];
    final driver = EcsSystemDriver(
      world: EcsResourceWorld(),
      systems: [
        RecordingSystem(id: 'B', log: log, runAfter: {'A'}),
        RecordingSystem(id: 'A', log: log),
      ],
    );

    driver.tick();
    driver.tick();

    expect(log, ['A', 'B', 'A', 'B']);
  });

  test('driver propagates dt to every system', () {
    final log = <String>[];
    final dtLog = <double>[];
    final driver = EcsSystemDriver(
      world: EcsResourceWorld(),
      systems: [
        RecordingSystem(id: 'A', log: log, dtLog: dtLog),
        RecordingSystem(id: 'B', log: log, dtLog: dtLog),
      ],
    );

    driver.tick(dt: 0.125);

    expect(log, ['A', 'B']);
    expect(dtLog, [0.125, 0.125]);
  });

  test('duplicate system id throws SystemDependencyCycleError with id', () {
    final driver = EcsSystemDriver(
      world: EcsResourceWorld(),
      systems: [
        RecordingSystem(id: 'dup', log: <String>[]),
        RecordingSystem(id: 'dup', log: <String>[]),
      ],
    );

    expect(
      driver.tick,
      throwsA(
        isA<SystemDependencyCycleError>().having(
          (error) => error.toString(),
          'message',
          contains('dup'),
        ),
      ),
    );
  });

  test('cycle error message contains participating system ids', () {
    final driver = EcsSystemDriver(
      world: EcsResourceWorld(),
      systems: [
        RecordingSystem(id: 'A', log: <String>[], runAfter: {'B'}),
        RecordingSystem(id: 'B', log: <String>[], runAfter: {'A'}),
      ],
    );

    expect(
      driver.tick,
      throwsA(
        isA<SystemDependencyCycleError>()
            .having(
              (error) => error.cycleSystemIds,
              'cycleSystemIds',
              containsAll(['A', 'B']),
            )
            .having(
              (error) => error.toString(),
              'message',
              allOf(contains('A'), contains('B')),
            ),
      ),
    );
  });
}
