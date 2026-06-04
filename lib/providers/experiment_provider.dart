import 'package:flutter/foundation.dart';
import '../core/contracts/assembly.dart';
import '../core/contracts/connection_consumer.dart';
import '../core/contracts/diagnostics.dart';
import '../core/contracts/domain.dart';
import '../core/contracts/interactive_domain.dart';
import '../core/contracts/validation.dart';
import '../core/canvas/experiment_view_runtime_state.dart';
import '../core/ecs/ecs_index.dart';
import '../core/factory/yaml_to_ecs_factory.dart';
import '../core/interactive/handler_registry.dart';
import '../core/interactive/interaction_event.dart';
import '../core/interactive/interaction_handler_capable.dart';
import '../core/interactive/interactive_element.dart';
import '../core/services/domain_router.dart';
import '../core/services/experiment_library_loader.dart';
import '../core/services/spec_validator.dart';
import '../core/services/common_sense_validator_registry.dart';
import '../core/layout/auto_layout_engine.dart';
import '../core/ecs/ecs_system.dart' show EcsResource;
import '../domains/circuit/ecs/connection_system.dart' show ConnectionLinesResource;
import '../domains/circuit/validation/layout_drc_checker.dart' show LayoutDrcChecker;

/// Flutter state provider for experiment simulation using ECS architecture.
/// Wraps [EcsResourceWorld], domain-provided [EcsSystemDriver], and tick lifecycle.
///
/// 在 T-11（C→B→A 治理工作流）改造为依赖 IDomain：
/// - loadAssembly 入口先做 SpecValidator 校验；
/// - 校验通过后通过 DomainRouter.tryResolve 拿 IDomain；
/// - 装配 systems 的职责委托给 domain.setupSystems(world)；
/// - tick 之后通过 domain.analyzer 收集 DiagnosticReport。
class ExperimentProvider extends ChangeNotifier {
  late EcsResourceWorld _world;
  IDomain? _domain;
  HandlerRegistry? _handlerRegistry;

  /// AssemblySpec 中的逻辑 ID → ECS 实体 ID 映射。
  final Map<String, int> _specIdToEntityId = {};

  Map<String, Object?> _lastSnapshot = const {};

  List<String> _warnings = [];
  ValidationResult _lastValidation = ValidationResult.valid();
  List<DiagnosticReport> _diagnostics = const [];

  /// True when a pre-solve topology check blocked auto-run (warning-level).
  /// UI surfaces a "run anyway" action while this is set.
  bool _isPreflightBlocked = false;

  /// 内置实验库（main 启动时通过 [initialize] 注入）。
  List<AssemblySpec> _library = const [];

  /// Runtime view preferences — visibility, force analysis, motion trace.
  ExperimentViewRuntimeState _viewRuntimeState = ExperimentViewRuntimeState();

  final SimulationClock _simulationClock = SimulationClock();

  /// Current view runtime state (immutable snapshot).
  ExperimentViewRuntimeState get viewRuntimeState => _viewRuntimeState;

  /// Deterministic fixed-step simulation clock used by explicit simulation advancement.
  SimulationClock get simulationClock => _simulationClock;

  /// ECS world accessor.
  EcsResourceWorld get world => _world;

  /// All component entities (those with PositionComponent).
  List<EcsEntity> get components {
    final ids = <int>{};
    for (final (id, _) in _world.query1<PositionComponent>()) {
      ids.add(id);
    }
    return ids.map((i) => _world.getEntity(i)).whereType<EcsEntity>().toList();
  }

  /// Current warnings.
  List<String> get warnings => List.unmodifiable(_warnings);

  /// Whether the world has entities.
  bool get hasWorld => _world.entityCount > 0;

  /// Whether a solve result exists.
  bool get hasResult => _lastSnapshot.isNotEmpty;

  /// Last domain-owned result snapshot.
  Map<String, Object?> get resultSnapshot => Map.unmodifiable(_lastSnapshot);

  /// 入口校验结果（失败时含 ErrorCode + 中英双语消息）。
  ValidationResult get lastValidation => _lastValidation;

  /// 求解后由 domain.analyzer 产出的诊断报告（语义化状态 + 异常）。
  List<DiagnosticReport> get diagnostics => _diagnostics;

  /// Whether the last load was blocked by a pre-solve topology check.
  bool get isPreflightBlocked => _isPreflightBlocked;

  /// 内置实验库快照（UI 下拉的数据源）。
  List<AssemblySpec> get library => List.unmodifiable(_library);

  /// Active domain after [loadAssembly] succeeds; null when no spec is loaded
  /// or validation failed. UI uses `domain?.buildCanvas` for rendering.
  IDomain? get domain => _domain;

  /// Handler registry for the new structured interaction event protocol.
  /// Null until a domain that supports the protocol is loaded.
  HandlerRegistry? get handlerRegistry => _handlerRegistry;

  AssemblySpec? _currentSpec;

  AssemblySpec? get currentSpec => _currentSpec;

  /// 通过 spec ID 获取对应 ECS 实体 ID（不存在返回 null）。
  int? entityIdOf(String specId) => _specIdToEntityId[specId];

  ExperimentProvider() {
    _world = EcsResourceWorld();
  }

  /// 启动期一次性初始化：加载内置实验库。
  ///
  /// 失败不抛异常 —— 库为空时 UI 仍可工作（用户可手动加载 spec）。
  /// [fallbackJsons] 当 asset 加载失败时使用的内联实验 JSON 列表，
  /// 确保 Windows 等环境下首屏不为空。
  Future<void> initialize({List<String>? fallbackJsons}) async {
    try {
      _library = await ExperimentLibraryLoader.loadAllFromAssets(
        fallbackJsons: fallbackJsons,
      );
    } catch (e) {
      debugPrint('[ExperimentProvider.initialize] library load failed: $e');
      _library = const [];
    }
    notifyListeners();
  }

  /// Load an experiment from an assembly spec.
  ///
  /// 流程（T-11 改造）：
  /// 1. tryResolve domain（缺失则报 ValidationError.unknownDomain）
  /// 2. SpecValidator 校验（错误聚合）
  /// 3. 重置 world + domain.setupSystems
  /// 4. spawn 实体 + 装配 connections
  /// 5. tick → 读 SolveResult + analyzer.analyze
  void loadAssembly(
    AssemblySpec spec, {
    bool forceRelayout = false,
  }) {
    _warnings = [];
    _diagnostics = const [];
    _isPreflightBlocked = false;
    _specIdToEntityId.clear();
    _currentSpec = spec;

    // Step 1: 解析 domain
    final domain = DomainRouter.instance.tryResolve(spec.domain);
    if (domain == null) {
      _lastValidation = ValidationResult.invalid([
        ValidationError(
          code: ErrorCode.unknownDomain,
          target: '<spec.domain>',
          messageEn:
              'Unknown domain "${spec.domain}". Available: ${DomainRouter.instance.registeredDomains}.',
          messageZh:
              '未知领域 "${spec.domain}"。可用：${DomainRouter.instance.registeredDomains}。',
          meta: {'available': DomainRouter.instance.registeredDomains},
        ),
      ]);
      _resetWorld();
      notifyListeners();
      return;
    }

    // Step 2: 入口校验（DEC-2026-05-F）—— 结构合法性
    _lastValidation = const SpecValidator().validate(
      spec,
      domain.componentRegistry,
    );
    if (!_lastValidation.isValid) {
      _resetWorld();
      notifyListeners();
      return;
    }

    // Step 2b: 常识校验 —— 物理/化学/生物语义合理性
    final csValidator = CommonSenseValidatorRegistry.resolve(spec.domain);
    if (csValidator != null) {
      final csResult = csValidator.validate(spec);
      if (!csResult.isValid) {
        _lastValidation = csResult;
        _resetWorld();
        notifyListeners();
        return;
      }
    }

    // Step 3: 重置 world + 装配 systems（IDomain v2 后无需类型嗅探）
    _resetWorld();
    _domain = domain;
    domain.setupSystems(_world);

    // Step 3b: 初始化新交互协议 handler registry（如果 domain 支持）
    if (domain case final InteractionHandlerCapable capable) {
      _handlerRegistry = HandlerRegistry();
      capable.registerInteractionHandlers(_handlerRegistry!);
    } else {
      _handlerRegistry = null;
    }

    // Step 3.5: 自动布局 —— 为缺少 anchor 的组件补全坐标（或强制重排）
    spec = _autoLayout(spec, forceRelayout: forceRelayout);

    // Step 4: spawn 实体
    final factory = YamlToEcsFactory(_world);
    for (final decl in spec.components) {
      try {
        final anchor = decl.anchor;
        final entityId = factory.createFromYaml(
          decl.kind,
          decl.props,
          x: anchor?.x ?? 0,
          y: anchor?.y ?? 0,
        );
        _specIdToEntityId[decl.id] = entityId;
      } catch (e) {
        _warnings.add('Failed to create component ${decl.id}: $e');
      }
    }

    // 把 spec 字符串端口转换为 ECS 实体端口形式，再交给 IConnectionConsumer。
    // connections 提升到方法作用域，供 Step 4.5 preflight 复用（无连线域保持空）。
    final connections = <(String, String)>[];
    final dom = _domain;
    if (dom is IConnectionConsumer && spec.connections.isNotEmpty) {
      for (final conn in spec.connections) {
        final from = _resolvePortId(conn.from);
        final to = _resolvePortId(conn.to);
        if (from == null || to == null) {
          _warnings.add(
            'Skipped connection ${conn.from} <-> ${conn.to}: unresolved port',
          );
          continue;
        }
        connections.add((from, to));
      }
      (dom as IConnectionConsumer).onConnectionsResolved(connections);
    }

    // Step 4.5: 前求解拓扑校验（advisory，仅当领域提供 preflight）。
    // 拓扑残缺 → 仅产 warning、不 tick（电路可见但不通电）；world 已装配完毕，
    // forceRunCurrent() 复用它直接 tick，无需重跑 setupSystems。
    final pf = _domain?.preflight;
    if (pf != null) {
      final reports = pf.preflight(_world, connections);
      if (reports.isNotEmpty) {
        _diagnostics = reports;
        _isPreflightBlocked = true;
        notifyListeners();
        return;
      }
    }

    // Step 5: 求解 + 诊断
    tick();

    // Step 5b: 布局 DRC —— 检查连接线是否穿过元件
    _runLayoutDrc();
  }

  /// 扫描 ConnectionLinesResource 的每条线段是否穿过元件边界框。
  void _runLayoutDrc() {
    if (_domain?.name != 'circuit') return;
    final linesRes = (_world as EcsResource).getResource<ConnectionLinesResource>();
    if (linesRes == null || linesRes.lines.isEmpty) return;
    final drcReports = const LayoutDrcChecker().check(linesRes.lines, _world);
    if (drcReports.isNotEmpty) {
      _diagnostics = [..._diagnostics, ...drcReports];
      _warnings.add('布局 DRC: ${drcReports.length} 条线段穿过元件');
      notifyListeners();
    }
  }

  /// 重置 world 与 domain 引用 —— 用于失败降级路径与正常装配前。

  /// 重置 world 与 domain 引用 —— 用于失败降级路径与正常装配前。
  void _resetWorld() {
    _world.clearAllResources();
    _world = EcsResourceWorld();
    _domain = null;
    _handlerRegistry = null;
    _isPreflightBlocked = false;
    _lastSnapshot = const {};
    _viewRuntimeState = ExperimentViewRuntimeState();
    _simulationClock.reset();
  }

  /// 将 spec 中的端口 ID（如 "battery1/positive"）解析为 ECS 端口 ID（"1/positive"）。
  String? _resolvePortId(String specPortId) {
    final slashIdx = specPortId.indexOf('/');
    if (slashIdx <= 0) return null;
    final specId = specPortId.substring(0, slashIdx);
    final portKey = specPortId.substring(slashIdx + 1);
    final entityId = _specIdToEntityId[specId];
    if (entityId == null) return null;
    return '$entityId/$portKey';
  }

  /// Step 3.5: Run auto-layout engine for components missing anchors.
  /// When [forceRelayout] is true, recompute ALL positions regardless of existing anchors.
  AssemblySpec _autoLayout(AssemblySpec spec, {bool forceRelayout = false}) {
    final engine = AutoLayoutEngine();
    final computedAnchors = forceRelayout
        ? engine.forceRelayout(spec)
        : engine.layout(spec);
    if (computedAnchors.isEmpty) return spec;
    return _applyAnchors(spec, computedAnchors);
  }

  /// Apply computed anchors to a spec, producing an immutable copy.
  /// Components with IDs in [anchors] get replaced; others are preserved.
  AssemblySpec _applyAnchors(AssemblySpec spec, Map<String, ComponentAnchor> anchors) {
    return AssemblySpec(
      domain: spec.domain,
      metadata: spec.metadata,
      expectedPhenomena: spec.expectedPhenomena,
      referenceReview: spec.referenceReview,
      solverProfile: spec.solverProfile,
      components: spec.components.map((c) {
        final newAnchor = anchors[c.id];
        if (newAnchor == null) return c;
        return ComponentDecl(id: c.id, kind: c.kind, props: c.props, anchor: newAnchor);
      }).toList(),
      connections: spec.connections,
    );
  }

  /// Force re-layout: strip all existing anchors and recompute via domain strategy.
  /// Call this when user taps "smart layout" to get domain-optimal arrangement.
  void forceRelayout() {
    final spec = _currentSpec;
    if (spec == null) return;
    loadAssembly(spec, forceRelayout: true);
  }

  /// Re-run the current spec, bypassing the pre-solve topology block.
  /// Backs the UI "run anyway" action when [isPreflightBlocked] is true.
  ///
  /// 复用已装配完毕的 world 直接 tick——避免重跑 [loadAssembly]，否则
  /// CircuitDomain.connectionSystem（late final）会二次初始化而崩溃。
  /// 求解后将原 preflight 警告并入诊断，提示用户当前为强制运行结果。
  void forceRunCurrent() {
    if (!_isPreflightBlocked) return;
    final preflightWarnings = _diagnostics;
    _isPreflightBlocked = false;
    tick();
    _diagnostics = [...preflightWarnings, ..._diagnostics];
    notifyListeners();
  }
  void tick({double dt = 0.0}) {
    final dom = _domain;
    if (dom == null) {
      notifyListeners();
      return;
    }

    // IDomain v2 lifecycle: preTick → driver → analyzer → postTick.
    dom.preTick(_world);
    dom.driver.tick(dt: dt);

    final IInteractiveDomain? interactive = dom is IInteractiveDomain
        ? dom as IInteractiveDomain
        : null;
    _lastSnapshot = interactive?.snapshotResult(_world) ?? const {};
    final analyzer = dom.analyzer;
    _diagnostics = analyzer == null ? const [] : analyzer.analyze(_world);

    dom.postTick(_world);
    notifyListeners();
  }

  int advanceFixedStep(Duration elapsed) {
    final steps = _simulationClock.consumeFixedSteps(elapsed);
    for (final dt in steps) {
      tick(dt: dt);
    }
    return steps.length;
  }

  /// 切换开关 —— 兼容 wrapper，实际交互由 active domain capability 处理。
  void toggleSwitch(int entityId) {
    dispatchInteraction('toggle', target: entityId);
  }

  bool dispatchInteraction(
    String action, {
    int? target,
    Map<String, Object?> payload = const {},
  }) {
    final dom = _domain;
    final IInteractiveDomain? interactive = dom is IInteractiveDomain
        ? dom as IInteractiveDomain
        : null;
    if (interactive == null) return false;

    final handled = interactive.dispatchInteraction(
      _world,
      action,
      target: target,
      payload: payload,
    );
    if (handled) tick();
    return handled;
  }

  /// New event-driven interaction dispatch using structured [InteractionEvent].
  /// Routes through [HandlerRegistry] if the active domain supports it.
  /// Returns true if a handler consumed the event.
  bool dispatchInteractionEvent(
    InteractionEvent event,
    InteractiveElement element,
  ) {
    final registry = _handlerRegistry;
    if (registry == null) return false;

    final handled = registry.dispatch(_world, event, element);
    if (handled) tick();
    return handled;
  }

  /// Get solved values for a component by entity ID, or null if not solved.
  double? getNodeVoltage(String nodeId) {
    return nodeVoltages[nodeId];
  }

  /// Get all node voltages.
  Map<String, double> get nodeVoltages {
    final value = _lastSnapshot['nodeVoltages'];
    if (value is Map<String, double>) return value;
    if (value is! Map) return const {};

    final voltages = <String, double>{};
    for (final entry in value.entries) {
      final key = entry.key;
      final voltage = entry.value;
      if (key is String && voltage is num) {
        voltages[key] = voltage.toDouble();
      }
    }
    return voltages;
  }

  /// Replace the entire view runtime state.
  void setViewRuntimeState(ExperimentViewRuntimeState state) {
    if (_viewRuntimeState == state) return;
    _viewRuntimeState = state;
    notifyListeners();
  }

  /// Toggle a single conceptual aid visibility key.
  void toggleAidVisibility(String aidKey) {
    final current =
        _viewRuntimeState.conceptualAidVisibilityMap[aidKey] ?? true;
    setConceptualAidVisible(aidKey, !current);
  }

  /// Set a single conceptual aid visibility key.
  void setConceptualAidVisible(String aidKey, bool visible) {
    final updated = Map<String, bool>.from(
      _viewRuntimeState.conceptualAidVisibilityMap,
    );
    updated[aidKey] = visible;
    setViewRuntimeState(
      _viewRuntimeState.copyWith(conceptualAidVisibilityMap: updated),
    );
  }

  /// Set force analysis mode.
  void setForceAnalysisEnabled(bool enabled) {
    setViewRuntimeState(
      _viewRuntimeState.copyWith(forceAnalysisEnabled: enabled),
    );
  }

  /// Set motion trace mode.
  void setMotionTraceEnabled(bool enabled) {
    setViewRuntimeState(
      _viewRuntimeState.copyWith(motionTraceEnabled: enabled),
    );
  }

  /// Set conceptual aid transition duration.
  void setAidTransitionDuration(Duration duration) {
    setViewRuntimeState(
      _viewRuntimeState.copyWith(aidTransitionDuration: duration),
    );
  }

  @override
  void dispose() {
    _world.clearAllResources();
    _lastSnapshot = const {};
    _warnings = [];
    _diagnostics = const [];
    _specIdToEntityId.clear();
    super.dispose();
  }
}
