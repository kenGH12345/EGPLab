import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:egplab/core/contracts/assembly.dart';
import 'package:egplab/core/contracts/domain.dart';
import 'package:egplab/core/contracts/validation.dart';
import 'package:egplab/core/ecs/ecs_index.dart';
import 'package:egplab/core/services/domain_router.dart';
import 'package:egplab/domains/buoyancy/buoyancy_domain.dart';
import 'package:egplab/domains/buoyancy/ecs/buoyancy_systems.dart';
import 'package:egplab/domains/circuit/circuit_domain.dart';
import 'package:egplab/domains/lever/lever_domain.dart';
import 'package:egplab/domains/lever/ecs/lever_systems.dart';
import 'package:egplab/domains/optics/optics_domain.dart';
import 'package:egplab/providers/experiment_provider.dart';
import 'support/test_yaml_warmup.dart';

/// T-11: ExperimentProvider 改造（校验→路由→装配→诊断）单元测试。
void main() {
  setUpAll(() {
    ensureFactoryWarmed();
  });

  setUp(() {
    DomainRouter.instance.clear();
  });

  test('valid spec → 装配成功，hasWorld + diagnostics 非空', () {
    DomainRouter.instance.register(CircuitDomain());

    final provider = ExperimentProvider();
    provider.loadAssembly(
      const AssemblySpec(
        domain: 'circuit',
        components: [
          ComponentDecl(id: 'B', kind: 'battery', props: {'voltage': 9.0}),
          ComponentDecl(
            id: 'L',
            kind: 'bulb',
            props: {'resistance': 18.0, 'ratedPower': 4.5},
          ),
        ],
        connections: [
          ConnectionDecl(from: 'B/positive', to: 'L/a'),
          ConnectionDecl(from: 'L/b', to: 'B/negative'),
        ],
      ),
    );

    expect(provider.lastValidation.isValid, isTrue);
    expect(provider.hasWorld, isTrue);
    // 诊断必含至少一个 BULB_* 报告
    expect(provider.diagnostics, isNotEmpty);
  });

  test('未注册 domain → ValidationError.unknownDomain，不崩溃', () {
    // 不注册任何 domain
    final provider = ExperimentProvider();
    provider.loadAssembly(
      const AssemblySpec(
        domain: 'mystery',
        components: [ComponentDecl(id: 'X', kind: 'battery', props: {})],
        connections: [],
      ),
    );

    expect(provider.lastValidation.isValid, isFalse);
    expect(provider.lastValidation.errors.first.code, ErrorCode.unknownDomain);
    expect(provider.hasWorld, isFalse); // 装配不发生
  });

  test('invalid spec (unknown kind) → ValidationError 聚合，不进入装配', () {
    DomainRouter.instance.register(CircuitDomain());

    final provider = ExperimentProvider();
    provider.loadAssembly(
      const AssemblySpec(
        domain: 'circuit',
        components: [ComponentDecl(id: 'X', kind: 'unicorn', props: {})],
        connections: [],
      ),
    );

    expect(provider.lastValidation.isValid, isFalse);
    expect(
      provider.lastValidation.errors.any(
        (e) => e.code == ErrorCode.unknownKind,
      ),
      isTrue,
    );
    expect(provider.hasWorld, isFalse);
  });

  test(
    'toggleSwitch wrapper dispatches through interactive domain capability',
    () {
      DomainRouter.instance.register(CircuitDomain());

      final provider = ExperimentProvider();
      provider.loadAssembly(
        const AssemblySpec(
          domain: 'circuit',
          components: [
            ComponentDecl(id: 'B', kind: 'battery', props: {'voltage': 9.0}),
            ComponentDecl(id: 'S', kind: 'switch', props: {'isOpen': true}),
            ComponentDecl(
              id: 'R',
              kind: 'resistor',
              props: {'resistance': 18.0},
            ),
          ],
          connections: [
            ConnectionDecl(from: 'B/positive', to: 'S/a'),
            ConnectionDecl(from: 'S/b', to: 'R/a'),
            ConnectionDecl(from: 'R/b', to: 'B/negative'),
          ],
        ),
      );

      final switchEntityId = provider.entityIdOf('S');
      expect(switchEntityId, isNotNull);
      expect(provider.resultSnapshot, contains('nodeVoltages'));

      final handled = provider.dispatchInteraction(
        'toggle',
        target: switchEntityId,
      );

      expect(handled, isTrue);
      expect(provider.hasResult, isTrue);
      expect(provider.nodeVoltages, isA<Map<String, double>>());
    },
  );

  test('tick(dt) propagates dt to active domain systems', () {
    final recorder = _DtRecordingSystem();
    DomainRouter.instance.register(_FakeDtDomain(recorder));

    final provider = ExperimentProvider();
    provider.loadAssembly(
      const AssemblySpec(
        domain: 'fake_dt',
        components: [ComponentDecl(id: 'probe', kind: 'probe', props: {})],
        connections: [],
      ),
    );
    recorder.receivedDt.clear();

    provider.tick(dt: 0.125);

    expect(recorder.receivedDt, [0.125]);
  });

  test('advanceFixedStep runs one tick per consumed fixed step', () {
    final recorder = _DtRecordingSystem();
    DomainRouter.instance.register(_FakeDtDomain(recorder));

    final provider = ExperimentProvider();
    provider.loadAssembly(
      const AssemblySpec(
        domain: 'fake_dt',
        components: [ComponentDecl(id: 'probe', kind: 'probe', props: {})],
        connections: [],
      ),
    );
    recorder.receivedDt.clear();

    final steps = provider.advanceFixedStep(const Duration(milliseconds: 50));

    expect(steps, 3);
    expect(recorder.receivedDt, hasLength(3));
    expect(
      recorder.receivedDt,
      everyElement(provider.simulationClock.fixedStepSeconds),
    );
    expect(
      provider.simulationClock.accumulated,
      const Duration(milliseconds: 2),
    );
  });

  test(
    'advanceFixedStep keeps sub-step elapsed in accumulator without ticking',
    () {
      final recorder = _DtRecordingSystem();
      DomainRouter.instance.register(_FakeDtDomain(recorder));

      final provider = ExperimentProvider();
      provider.loadAssembly(
        const AssemblySpec(
          domain: 'fake_dt',
          components: [ComponentDecl(id: 'probe', kind: 'probe', props: {})],
          connections: [],
        ),
      );
      recorder.receivedDt.clear();

      final steps = provider.advanceFixedStep(const Duration(milliseconds: 15));

      expect(steps, 0);
      expect(recorder.receivedDt, isEmpty);
      expect(
        provider.simulationClock.accumulated,
        const Duration(milliseconds: 15),
      );
    },
  );

  test('initialize() 加载 0 资产时 library 为空但不崩溃', () async {
    final provider = ExperimentProvider();
    await provider.initialize();
    // 测试环境下 rootBundle 没有真实 assets manifest，library 可为空
    expect(provider.library, isA<List<AssemblySpec>>());
  });

  test(
    'view runtime setters update conceptual aid visibility and transition duration',
    () {
      final provider = ExperimentProvider();

      provider.setConceptualAidVisible('lever/fulcrum_marker', false);
      expect(
        provider.viewRuntimeState.isAidVisible('lever/fulcrum_marker'),
        isFalse,
      );

      provider.toggleAidVisibility('lever/fulcrum_marker');
      expect(
        provider.viewRuntimeState.isAidVisible('lever/fulcrum_marker'),
        isTrue,
      );

      provider.setAidTransitionDuration(Duration.zero);
      expect(provider.viewRuntimeState.aidTransitionDuration, Duration.zero);
    },
  );

  test('setForceAnalysisEnabled toggles force analysis overlay', () {
    final provider = ExperimentProvider();

    expect(provider.viewRuntimeState.forceAnalysisEnabled, isFalse);

    provider.setForceAnalysisEnabled(true);
    expect(provider.viewRuntimeState.forceAnalysisEnabled, isTrue);

    provider.setForceAnalysisEnabled(false);
    expect(provider.viewRuntimeState.forceAnalysisEnabled, isFalse);
  });

  test('setMotionTraceEnabled toggles motion trace overlay', () {
    final provider = ExperimentProvider();

    expect(provider.viewRuntimeState.motionTraceEnabled, isFalse);

    provider.setMotionTraceEnabled(true);
    expect(provider.viewRuntimeState.motionTraceEnabled, isTrue);

    provider.setMotionTraceEnabled(false);
    expect(provider.viewRuntimeState.motionTraceEnabled, isFalse);
  });

  test('toggleAidVisibility flips from true→false→true', () {
    final provider = ExperimentProvider();

    expect(
      provider.viewRuntimeState.isAidVisible('buoyancy/gravity_arrow'),
      isTrue,
    );

    provider.toggleAidVisibility('buoyancy/gravity_arrow');
    expect(
      provider.viewRuntimeState.isAidVisible('buoyancy/gravity_arrow'),
      isFalse,
    );

    provider.toggleAidVisibility('buoyancy/gravity_arrow');
    expect(
      provider.viewRuntimeState.isAidVisible('buoyancy/gravity_arrow'),
      isTrue,
    );
  });

  test(
    'physics library entries load into worlds instead of failing silently',
    () {
      DomainRouter.instance.register(BuoyancyDomain());
      DomainRouter.instance.register(LeverDomain());
      DomainRouter.instance.register(OpticsDomain());

      final specs = <AssemblySpec>[
        const AssemblySpec(
          domain: 'buoyancy',
          components: [
            ComponentDecl(id: 'water', kind: 'water', props: {}),
            ComponentDecl(id: 'cork', kind: 'cork', props: {}),
            ComponentDecl(id: 'wood', kind: 'wood', props: {}),
            ComponentDecl(id: 'stone', kind: 'stone', props: {}),
          ],
          connections: [],
        ),
        const AssemblySpec(
          domain: 'lever',
          components: [
            ComponentDecl(
              id: 'main_beam',
              kind: 'lever_beam',
              props: {'length': 1.0, 'pivotX': 0.5},
            ),
            ComponentDecl(
              id: 'left_weight',
              kind: 'weight',
              props: {'mass': 2.0, 'anchorX': 0.2},
            ),
            ComponentDecl(
              id: 'right_weight',
              kind: 'weight',
              props: {'mass': 3.0, 'anchorX': 0.7},
            ),
          ],
          connections: [],
        ),
        const AssemblySpec(
          domain: 'optics',
          components: [
            ComponentDecl(
              id: 'lamp',
              kind: 'light_source',
              props: {'directionDeg': 35.0, 'maxDistance': 600.0},
            ),
            ComponentDecl(
              id: 'mirror_h',
              kind: 'mirror',
              props: {'x1': 50, 'y1': 350, 'x2': 600, 'y2': 350},
            ),
          ],
          connections: [],
        ),
        const AssemblySpec(
          domain: 'optics',
          components: [
            ComponentDecl(
              id: 'lamp',
              kind: 'light_source',
              props: {'directionDeg': 60.0, 'maxDistance': 700.0},
            ),
            ComponentDecl(
              id: 'water_surface',
              kind: 'refractive_surface',
              props: {
                'x1': 50,
                'y1': 300,
                'x2': 700,
                'y2': 300,
                'refractiveIndex': 1.33,
              },
            ),
          ],
          connections: [],
        ),
      ];

      for (final spec in specs) {
        final provider = ExperimentProvider();
        provider.loadAssembly(spec);

        expect(provider.lastValidation.isValid, isTrue, reason: spec.domain);
        expect(provider.warnings, isEmpty, reason: spec.domain);
        expect(provider.hasWorld, isTrue, reason: spec.domain);
        expect(provider.domain?.name, spec.domain);

        if (spec.domain == 'buoyancy') {
          // Note: ForceAnalysisResource vectors and MotionTraceResource are no longer populated here after T3 refactoring
          // which moved Canvas calculation logic to the Canvas layer.
          expect(
            provider.world.getResource<BuoyancySolveResult>()?.reports,
            isNotEmpty,
            reason: 'buoyancy should publish solve results',
          );
        }
        if (spec.domain == 'lever') {
          expect(
            provider.world.getResource<LeverSolveResult>(),
            isNotNull,
            reason: 'lever should publish solve results',
          );
        }
      }
    },
  );
}

class _DtRecordingSystem extends EcsSystem {
  final List<double> receivedDt = <double>[];

  @override
  void update(EcsWorld world, {double dt = 0.0}) {
    receivedDt.add(dt);
  }
}

class _EmptyComponentRegistry implements IComponentRegistry {
  const _EmptyComponentRegistry();

  @override
  bool hasKind(String kind) => kind == 'probe';

  @override
  Set<String> portsOf(String kind) => const {};

  @override
  List<String> get registeredKinds => const ['probe'];
}

class _FakeDtDomain implements IDomain {
  _FakeDtDomain(this.recorder);

  final _DtRecordingSystem recorder;
  late EcsSystemDriver _driver;

  @override
  String get name => 'fake_dt';

  @override
  IComponentRegistry get componentRegistry => const _EmptyComponentRegistry();

  @override
  void setupSystems(EcsWorld world) {
    _driver = EcsSystemDriver(world: world, systems: [recorder]);
  }

  @override
  EcsSystemDriver get driver => _driver;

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
