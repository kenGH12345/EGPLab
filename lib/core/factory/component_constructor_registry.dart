import '../contracts/port.dart' show PortDirection;
import '../ecs/ecs_component.dart' show IEcsComponent;
import '../../domains/circuit/ecs/circuit_ecs_components.dart';
import '../../domains/buoyancy/ecs/buoyancy_components.dart';
import '../../domains/lever/ecs/lever_components.dart';
import '../../domains/oscillator/ecs/oscillator_components.dart';
import '../../domains/optics/ecs/optics_components.dart';

/// 组件构造函数签名：从 YAML props 构造一个 ECS 组件实例。
typedef ComponentConstructor =
    IEcsComponent Function(Map<String, dynamic> props);

/// 组件构造器注册表 —— 字符串类型名（如 "ResistanceComponent"）→ 构造函数。
///
/// 这是 YAML 真配置化的地基：
/// 1. YAML 里 `components: - type: ResistanceComponent` 不再是文档注释，
///    而是真实的类型标识，由该注册表解析到具体的 Dart 类。
/// 2. 新增 ECS 组件类型时在 [registerBuiltinComponentConstructors] 里补一条即可，
///    YAML 层自动获得新类型的表达能力。
/// 3. AI 生成的元件可扩展自定义 component type（先注册 → 再在 YAML 中引用）。
class ComponentConstructorRegistry {
  /// 全局单例，生产代码复用同一注册表。
  static final ComponentConstructorRegistry instance =
      ComponentConstructorRegistry._();

  final Map<String, ComponentConstructor> _ctors = {};

  ComponentConstructorRegistry._();

  /// 测试友好的空实例 —— 不预注册任何内置构造器。
  factory ComponentConstructorRegistry.empty() =>
      ComponentConstructorRegistry._();

  /// 注册/覆盖一个类型构造器。
  void register(String typeName, ComponentConstructor ctor) {
    _ctors[typeName] = ctor;
  }

  /// 检查某类型是否已注册。
  bool has(String typeName) => _ctors.containsKey(typeName);

  /// 调用对应构造器；未注册则抛 [ArgumentError]。
  IEcsComponent construct(String typeName, Map<String, dynamic> props) {
    final ctor = _ctors[typeName];
    if (ctor == null) {
      throw ArgumentError(
        '未注册的组件类型: $typeName（检查 YAML 拼写或在 ComponentConstructorRegistry 中注册）',
      );
    }
    return ctor(props);
  }

  /// 所有已注册的类型名。
  List<String> get registeredTypes => List.unmodifiable(_ctors.keys);
}

/// 注册 8 个内置 ECS 组件类型的构造器。
///
/// 与 [circuit_ecs_components.dart] 的类一一对应，
/// 构造函数内完成"YAML props → 强类型字段"的反序列化。
void registerBuiltinComponentConstructors(
  ComponentConstructorRegistry registry,
) {
  // ── 电压源 ──────────────────────────────────────────────
  registry.register('VoltageSourceComponent', (p) {
    return VoltageSourceComponent(
      voltage: _asDouble(p['voltage'], 0.0),
      internalResistance: _asDouble(p['internalResistance'], 0.001),
    );
  });

  // ── 电阻 ───────────────────────────────────────────────
  registry.register('ResistanceComponent', (p) {
    return ResistanceComponent(resistance: _parseResistance(p['resistance']));
  });

  // ── 开关（状态组件，mutable）─────────────────────────────
  registry.register('SwitchComponent', (p) {
    return SwitchComponent(isOpen: _asBool(p['isOpen'], true));
  });

  // ── 烧损状态（状态组件，mutable）─────────────────────────
  registry.register('BurnoutComponent', (p) {
    final actualPower = p['actualPower'];
    return BurnoutComponent(
      destroyed: _asBool(p['destroyed'], false),
      actualPower: actualPower == null ? null : _asDouble(actualPower, 0.0),
    );
  });

  // ── 额定功率 ────────────────────────────────────────────
  registry.register('RatedPowerComponent', (p) {
    return RatedPowerComponent(ratedPower: _asDouble(p['ratedPower'], 1.0));
  });

  // ── 端口 ───────────────────────────────────────────────
  registry.register('PortComponent', (p) {
    return PortComponent(
      key: p['key']?.toString() ?? '',
      direction: _parsePortDirection(p['direction']),
    );
  });

  // ── 可视 ───────────────────────────────────────────────
  registry.register('VisualComponent', (p) {
    return VisualComponent(
      shape: p['shape']?.toString() ?? 'rectangle',
      icon: p['icon']?.toString(),
      primaryColor: p['primaryColor']?.toString(),
      width: _asDouble(p['width'], 64.0),
      height: _asDouble(p['height'], 64.0),
    );
  });

  // ── 位置 ───────────────────────────────────────────────
  registry.register('PositionComponent', (p) {
    return PositionComponent(
      x: _asDouble(p['x'], 0.0),
      y: _asDouble(p['y'], 0.0),
    );
  });

  // ── 浮力域 ──────────────────────────────────────────────
  registry.register('FluidComponent', (p) {
    return FluidComponent(
      density: _asDouble(p['density'], 1000.0), // Source: physics.json buoyancy.constants water_density
      gravity: _asDouble(p['gravity'], 9.8),    // Source: physics.json buoyancy.constants g_acceleration
    );
  });

  registry.register('BuoyantBodyComponent', (p) {
    final mass = _asDouble(p['mass'], 0.5);
    final volume = _asDouble(p['volume'], 0.001);
    final density = _asDouble(p['density'], mass / volume);
    // ignore: deprecated_member_use_from_same_package
    final submergence = p['submergence']?.toString() ?? 'full';
    return BuoyantBodyComponent(
      density: density,
      mass: mass,
      volume: volume,
      // ignore: deprecated_member_use
      submergence: submergence,
    );
  });

  // ── 杠杆域 ──────────────────────────────────────────────
  registry.register('LeverBeamComponent', (p) {
    return LeverBeamComponent(
      length: _asDouble(p['length'], 1.0),
      pivotX: _asDouble(p['pivotX'], 0.5),
    );
  });

  registry.register('WeightComponent', (p) {
    return WeightComponent(
      mass: _asDouble(p['mass'], 1.0),
      anchorX: _asDouble(p['anchorX'], 0.5),
    );
  });

  registry.register('LeverEnvironmentComponent', (p) {
    return LeverEnvironmentComponent(
      gravity: _asDouble(p['gravity'], 9.8), // Source: physics.json lever.constants g_acceleration
    );
  });

  // ── 弹簧域 ──────────────────────────────────────────────
  registry.register('OscillatorEnvironmentComponent', (p) {
    return OscillatorEnvironmentComponent(
      gravity: _asDouble(p['gravity'], 9.8), // Source: physics.json oscillator.constants g_acceleration
    );
  });

  registry.register('SpringParamsComponent', (p) {
    return SpringParamsComponent(
      k: _asDouble(p['k'] ?? p['springConstant'], 10.0),
      m: _asDouble(p['m'] ?? p['mass'], 1.0),
      x0: _asDouble(p['x0'] ?? p['initialDisplacement'], 0.1),
      v0: _asDouble(p['v0'] ?? p['initialVelocity'], 0.0),
      integratorType: p['integratorType']?.toString() ?? 'rk4',
    );
  });

  // ── 光学域 ──────────────────────────────────────────────
  registry.register('OpticsEnvironmentComponent', (p) {
    return OpticsEnvironmentComponent(
      nAir: _asDouble(p['nAir'], 1.0), // Source: physics.json optics.constants n_air
    );
  });

  // ── 浮力域 ──────────────────────────────────────────────
  registry.register('BuoyancyEnvironmentComponent', (p) {
    return BuoyancyEnvironmentComponent(
      gravity: _asDouble(p['gravity'], 9.8),     // Source: physics.json buoyancy.constants g_acceleration
      density: _asDouble(p['density'], 1000.0),  // Source: physics.json buoyancy.constants water_density
    );
  });
}

// ──────────────────────────────────────────────────────────
// 内部工具：YAML 原始值到强类型的安全转换
// ──────────────────────────────────────────────────────────

double _asDouble(dynamic v, double fallback) {
  if (v is num) return v.toDouble();
  if (v is String) {
    final s = v.trim();
    if (s == 'infinity' || s == 'inf' || s == '+infinity') {
      return double.infinity;
    }
    if (s == '-infinity' || s == '-inf') return double.negativeInfinity;
    final parsed = double.tryParse(s);
    if (parsed != null) return parsed;
  }
  return fallback;
}

bool _asBool(dynamic v, bool fallback) {
  if (v is bool) return v;
  if (v is String) {
    final s = v.toLowerCase().trim();
    if (s == 'true' || s == 'yes' || s == '1') return true;
    if (s == 'false' || s == 'no' || s == '0') return false;
  }
  return fallback;
}

/// 解析电阻值：支持数字、"infinity" 字符串、以及 `very_large` 等语义关键字。
double _parseResistance(dynamic v) {
  if (v == null) return 100.0;
  if (v is num) return v.toDouble();
  if (v is String) {
    final s = v.toLowerCase().trim();
    if (s == 'infinity' || s == 'inf' || s == 'open') return double.infinity;
    if (s == 'very_large') return 1e12;
    if (s == 'very_small') return 1e-6;
    final parsed = double.tryParse(s);
    if (parsed != null) return parsed;
  }
  return 100.0;
}

/// 解析端口方向枚举。支持 input / output / bidirectional 三个字符串。
PortDirection _parsePortDirection(dynamic v) {
  if (v is PortDirection) return v;
  switch (v?.toString().toLowerCase().trim()) {
    case 'input':
    case 'in':
      return PortDirection.input;
    case 'output':
    case 'out':
      return PortDirection.output;
    case 'bidirectional':
    case 'bi':
    case null:
    case '':
      return PortDirection.bidirectional;
    default:
      return PortDirection.bidirectional;
  }
}
