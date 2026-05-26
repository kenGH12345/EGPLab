# Architecture: Component Atomicity & Configuration Upgrade

> **Project**: EGPLab  
> **Date**: 2026-05-09  
> **Stage**: ARCHITECT  
> **Upstream**: [output/analysis-component-atomicity.md](../analysis-component-atomicity.md)  
> **Goal**: Transform from hard-coded classes to config-driven, MMV-separated, independently-communicating components

---

## 🧠 Architecture Reasoning

### 1. 核心质量属性 (Core Quality Attributes)

| 属性 | 优先级 | 权衡说明 |
|------|--------|----------|
| **可扩展性 (Extensibility)** | P0 | 新元件应通过配置添加，无需修改现有代码 |
| **关注点分离 (Separation of Concerns)** | P0 | Model / Logic / View 三层严格分离，每层可独立演进 |
| **类型安全 (Type Safety)** | P1 | 禁止 `dynamic` 扩散；仅在 Registry 边界允许类型擦除 |
| **性能 (Performance)** | P1 | 配置解析一次、缓存；运行时零反射 |
| **向后兼容 (Backward Compatibility)** | P1 | 现有 8 个硬编码元件继续运行，逐步迁移 |
| **AI 友好 (AI-Compatible)** | P2 | Schema 自描述、含示例；LLM 能生成 ≥90% 有效配置 |

### 2. 硬约束 (Hard Constraints)

1. **Flutter 禁止 `dart:mirrors`** — 运行时反射不可用，必须用显式注册表 + 代码生成替代。
2. **单线程事件循环** — Dart 的 isolate 模型天然避免了竞态，消息总线不需要锁。
3. **现有 8 个硬编码元件必须继续工作** — 不能破坏现有实验功能。
4. **Widget 渲染必须是 const-friendly** — Flutter 的 `Widget` 系统要求渲染函数无副作用。

### 3. 最简可行架构 (Simplest Architecture That Works)

我们采用**混合策略 (Hybrid Strategy)**：

- **核心元件** (Battery, Resistor, Bulb 等) → 保留硬编码类，保证性能和类型安全
- **自定义 / AI 生成元件** → 纯配置驱动 (`ConfigComponent`)，无需 Dart 代码
- **迁移路径** → 硬编码类自动生成 `ComponentMeta` 混入配置系统

这比"全部配置化"更简单，比"全部硬编码"更灵活，是 80/20 的最优解。

### 4. 可复用模块 (Reusable Modules)

| 现有模块 | 复用方式 |
|----------|----------|
| `ComponentRegistry` | 扩展以支持 `ComponentMeta` 注册 |
| `EventBus<T>` | 复用为 `ComponentMessageBus` 的底层 |
| `DomainGraph<C>` | 无需修改，兼容 `IExperimentComponent` |
| `InteractionEngine` | 扩展 tick 循环，在 solve 前后处理消息 |

### 5. 前 3 技术风险与缓解

| 风险 | 缓解策略 |
|------|----------|
| **配置 schema 覆盖不全** → 某些复杂元件无法用配置表达 | 保留硬编码作为逃生舱；schema 随使用迭代扩展 |
| **性能退化** → 配置解析慢于硬编码对象创建 | 启动时一次性解析所有 `.component.yaml` 并缓存 `ComponentMeta` 对象 |
| **消息总线与 solver 竞态** → 消息触发的状态变更与 solve 结果冲突 | 消息仅在 tick 间处理，solve 期间冻结消息队列；或消息合并到下一轮 tick |

---

## 🔥 Adversarial Review (对抗性审查)

**Devil's Advocate**: "如果配置 schema 过于简单，无法表达 future 的半导体元件怎么办？"
→ 答：我们保留 `CustomComponent` 扩展点——任何无法被配置表达的元件都可以写一个 20 行的 Dart 类并手动注册。配置系统是 80% 场景的快捷方式，不是 100% 的牢笼。

**Simplicity Challenge**: "能不能不做消息总线，直接让 solver 处理一切交互？"
→ 答：可以，但不符合用户"独立通讯"的明确要求。且物理上开关控制灯泡ønskelig涉及的只有两个节点，运行完整 MNA solve 是 O(n³) 开销，消息传递是 O(1)。对于 n=50 的电路，差距是可感知的。

**Dependency Risk**: `yaml` 包是 Flutter 内置的，零新增依赖。

---

## 📐 总体架构

### 新目录结构

```
lib/
├── core/
│   ├── contracts/
│   │   ├── component.dart          ← 扩展 copyWith 到接口
│   │   ├── config_component.dart   ← 新增：配置驱动元件接口
│   │   ├── component_meta.dart     ← 新增：元件元数据模型
│   │   ├── message_bus.dart        ← 新增：元件间消息总线
│   │   └── ...
│   └── config/                     ← 新增：配置解析层
│       ├── schema.dart             ← ComponentConfigSchema
│       ├── validator.dart          ← 配置校验器
│       └── loader.dart             ← YamlConfigLoader
├── domains/
│   └── circuit/
│       ├── components/             ← 新增：原子化目录
│       │   ├── battery/
│       │   │   ├── battery.component.yaml   ← 配置声明
│       │   │   ├── battery_model.dart       ← BatteryProps (Model)
│       │   │   ├── battery_logic.dart       ← BatteryStampLogic (Logic)
│       │   │   └── battery_view.dart        ← BatteryWidget (View)
│       │   ├── resistor/
│       │   │   ├── resistor.component.yaml
│       │   │   ├── resistor_model.dart
│       │   │   ├── resistor_logic.dart
│       │   │   └── resistor_view.dart
│       │   ├── bulb/
│       │   ├── switch/
│       │   ├── wire/
│       │   ├── ammeter/
│       │   ├── voltmeter/
│       │   └── burnt_bulb/
│       │
│       ├── components.dart         ← 保留但重构：仅导出 barrel
│       ├── component_index.dart    ← 新增：自动索引所有子目录
│       ├── circuit_graph.dart
│       ├── circuit_solver.dart
│       ├── reactions.dart
│       └── index.dart
└── widgets/
    ├── component_widget.dart       ← 重写：基于 ComponentMeta 动态渲染
    └── component_view_registry.dart ← 新增：kind → WidgetBuilder 映射表
```

### 架构分层图 (Mermaid)

```mermaid
flowchart TB
    subgraph User["👤 User Layer"]
        NL["Natural Language Prompt"]
        UI["Flutter UI (Canvas)"]
    end

    subgraph Config["⚙️ Configuration Layer"]
        Schema["ComponentConfigSchema\n(JSON Schema / YAML Spec)"]
        Loader["YamlConfigLoader\n(启动时解析)"]
        AI["AI Prompt Template\n(LLM 生成配置)"]
    end

    subgraph Core["🧩 Core Framework"]
        Meta["ComponentMeta\n(元数据对象)"]
        Registry["ComponentRegistry\n(硬编码 + Meta 混合)"]
        Bus["ComponentMessageBus\n(元件间通信)"]
        Engine["InteractionEngine\n(tick + solve + 消息)"]
    end

    subgraph Domain["🔌 Domain Layer (Circuit)"]
        Hard["Hard-coded Components\n(Battery, Resistor...)"]
        ConfigComp["ConfigComponent\n(纯配置驱动)"]
        MMV["MMV Triples\nmodel.dart / logic.dart / view.dart"]
    end

    NL --> AI --> Schema --> Loader --> Meta
    Meta --> Registry
    Hard --> Registry
    ConfigComp --> Registry
    Registry --> MMV
    MMV --> UI
    Bus --> Engine
    Engine --> Domain
```

---

## 🔧 核心设计

### 1. ComponentMeta — 元件元数据

```dart
// lib/core/contracts/component_meta.dart

/// 描述一个元件"长什么样"的元数据。
/// 运行时通过 ComponentMeta 即可构造任意元件实例，无需预知具体 Dart 类。
@immutable
class ComponentMeta {
  final String kind;
  final ComponentDomain domain;
  final List<PortMeta> ports;
  final List<PropMeta> props;      // ← 驱动 Model 和表单 UI
  final StampMeta stamp;           // ← 驱动 Logic (solver)
  final ViewMeta view;             // ← 驱动 View (渲染)
  final List<BehaviorMeta> behaviors;

  const ComponentMeta({
    required this.kind,
    required this.domain,
    this.ports = const [],
    this.props = const [],
    required this.stamp,
    required this.view,
    this.behaviors = const [],
  });

  /// 从 YAML/JSON 反序列化
  factory ComponentMeta.fromJson(Map<String, dynamic> json) => ...

  /// 生成 JSON Schema 用于 AI prompt
  static Map<String, dynamic> get jsonSchema => ...
}

@immutable
class PortMeta {
  final String key;           // "positive", "negative"
  final PortDirection direction; // input / output / bidirectional
  const PortMeta(this.key, {this.direction = PortDirection.bidirectional});
}

@immutable
class PropMeta {
  final String key;
  final PropType type;        // number / boolean / string / enum
  final dynamic defaultValue;
  final num? min;             // 用于 validation + AI prompt constraint
  final num? max;
  final List<String>? enumValues;
  final String description;   // ← AI 读取此字段理解属性含义
  const PropMeta(...);
}

enum PropType { number, boolean, string, enumValue }
enum PortDirection { input, output, bidirectional }

@immutable
class StampMeta {
  final StampType type;       // voltageSource / currentSource / resistor / custom
  final Map<String, dynamic> params; // 模板参数，运行时从 props 填充
  const StampMeta(...);
}

enum StampType { voltageSource, currentSource, resistor, custom }

@immutable
class ViewMeta {
  final String shape;         // "rectangle", "circle", "triangle", "custom"
  final String? icon;         // Material icon name, e.g., "battery_full"
  final String? primaryColor; // "amber", "blue", "green"
  final double width;
  final double height;
  const ViewMeta(...);
}

@immutable
class BehaviorMeta {
  final String trigger;       // "onMessage", "onOverload", "onTick"
  final String action;        // "emitEvent", "mutateSelf", "sendMessage"
  final Map<String, dynamic> params;
  const BehaviorMeta(...);
}
```

**设计决策**: `ComponentMeta` 是**不可变的纯数据**，不含任何行为。所有行为（stamp生成、消息处理）通过 `Registry` 和 `Logic` 层委托。这保证元数据可被安全缓存、序列化、在网络中传递。

### 2. ConfigComponent — 纯配置驱动元件

```dart
// lib/core/contracts/config_component.dart

/// 配置驱动的元件实现。
/// 不继承任何硬编码类；所有行为由 [ComponentMeta] + [IComponentLogic] 提供。
class ConfigComponent implements IExperimentComponent<Map<String, dynamic>, List<double>> {
  @override final String id;
  @override final ComponentDomain domain;
  @override final String kind;
  @override final List<String> ports;
  @override final Map<String, dynamic> props;
  @override ComponentAnchor? anchor;

  final ComponentMeta _meta;

  ConfigComponent({
    required this.id,
    required this.kind,
    required this.domain,
    required this.props,
    this.anchor,
    required ComponentMeta meta,
  })  : _meta = meta,
        ports = meta.ports.map((p) => p.key).toList();

  @override
  ComponentStamp<List<double>> toStamp() {
    // 1. 读取 stamp 模板
    final stampMeta = _meta.stamp;
    // 2. 从 props 中解析模板参数
    final resolved = _resolveStampParams(stampMeta.params, props);
    // 3. 返回 stamp
    return ComponentStamp<List<double>>(
      componentId: id,
      entries: resolved,
    );
  }

  @override
  Map<String, dynamic> serialize() => {
    'id': id,
    'kind': kind,
    'domain': domain.name,
    'props': props,
    'anchor': anchor?.serialize(),
  };

  @override
  IExperimentComponent<Map<String, dynamic>, List<double>> copyWith({
    Map<String, dynamic>? props,
    ComponentAnchor? anchor,
  }) => ConfigComponent(
    id: id,
    kind: kind,
    domain: domain,
    props: props ?? this.props,
    anchor: anchor ?? this.anchor,
    meta: _meta,
  );

  List<double> _resolveStampParams(
    Map<String, dynamic> template,
    Map<String, dynamic> props,
  ) {
    // 模板参数如 {"voltage": "\${voltage}", "resistance": "\${internalResistance ?? 0}"}
    // 解析为实际数值
    return template.entries.map((e) {
      final value = e.value;
      if (value is String && value.startsWith(r'${') && value.endsWith('}')) {
        final key = value.substring(2, value.length - 1);
        return (props[key] as num?)?.toDouble() ?? 0.0;
      }
      return (value as num).toDouble();
    }).toList();
  }
}
```

**设计决策**: `ConfigComponent` 是 `IExperimentComponent` 的实现，不是 `AbstractComponent` 的子类。这保持了"配置层"和"硬编码层"的独立性——两者互不继承，只共享接口。

### 3. ComponentMessageBus — 元件间独立通信

```dart
// lib/core/contracts/message_bus.dart

/// 元件间发送的消息。
@immutable
class ComponentMessage {
  final String type;      // "stateChange", "signal", "query"
  final Map<String, dynamic> payload;
  final DateTime timestamp;

  const ComponentMessage({
    required this.type,
    this.payload = const {},
  }) : timestamp = DateTime.now();
}

/// 元件间消息总线 — 独立于 solver，纯事件驱动。
class ComponentMessageBus {
  final Map<String, List<void Function(ComponentMessage)>> _handlers = {};
  final List<_PendingMessage> _pending = [];
  bool _isDelivering = false;

  /// 注册消息处理器。
  void on(String componentId, void Function(ComponentMessage) handler) {
    _handlers.putIfAbsent(componentId, () => []).add(handler);
  }

  void off(String componentId, void Function(ComponentMessage) handler) {
    _handlers[componentId]?.remove(handler);
  }

  /// 发送消息（可单播/广播）。
  void send({
    required String sender,
    required String recipient, // "all" = 广播
    required ComponentMessage message,
  }) {
    final pending = _PendingMessage(sender, recipient, message);
    if (_isDelivering) {
      // 如果在投递中，加入队列避免嵌套触发
      _pending.add(pending);
    } else {
      _deliver(pending);
    }
  }

  void _deliver(_PendingMessage msg) {
    _isDelivering = true;
    try {
      if (msg.recipient == 'all') {
        for (final handlers in _handlers.values) {
          for (final h in handlers) h(msg.message);
        }
      } else {
        final handlers = _handlers[msg.recipient];
        if (handlers != null) {
          for (final h in List.of(handlers)) h(msg.message);
        }
      }
    } finally {
      _isDelivering = false;
      // 处理投递期间累积的消息
      while (_pending.isNotEmpty) {
        final next = _pending.removeAt(0);
        _deliver(next);
      }
    }
  }

  /// 清除所有处理器（用于 experiment 卸载）。
  void clear() {
    _handlers.clear();
    _pending.clear();
  }
}

class _PendingMessage {
  final String sender;
  final String recipient;
  final ComponentMessage message;
  _PendingMessage(this.sender, this.recipient, this.message);
}
```

**设计决策**:
- 与 `EventBus<T>` 对比：`EventBus` 是"按事件名订阅"（发布-订阅），`ComponentMessageBus` 是"按元件 ID 订阅"（点对点 + 广播）。
- 投递期间的消息缓冲：防止 handler 内发送新消息导致的无限递归。
- 无锁：依赖 Dart 单线程保证线程安全。

### 4. 扩展 ComponentRegistry 支持混合注册

```dart
// lib/runtime/registry.dart  — 扩展后

class ComponentRegistry {
  // 原有：硬编码 factory
  final Map<String, Map<String, ComponentFactory>> _factories = {};
  // 新增：配置元数据
  final Map<String, Map<String, ComponentMeta>> _metas = {};

  /// 注册硬编码 factory（保留，兼容旧代码）。
  void register<C extends IExperimentComponent>(...) { ... }

  /// 注册配置驱动的元件元数据（新增）。
  void registerMeta(ComponentMeta meta) {
    _metas.putIfAbsent(meta.domain.name, () => {});
    _metas[meta.domain.name]![meta.kind] = meta;
  }

  /// 通用创建入口 — 自动判断是硬编码还是配置驱动。
  IExperimentComponent? createGeneric(
    String domain,
    String kind, {
    required String id,
    required Map<String, dynamic> props,
    ComponentAnchor? anchor,
  }) {
    // 1. 优先尝试硬编码 factory
    final hardcoded = _tryCreateHardcoded(domain, kind,
        id: id, props: props, anchor: anchor);
    if (hardcoded != null) return hardcoded;

    // 2.  fallback 到配置驱动
    final meta = _metas[domain]?[kind];
    if (meta != null) {
      return ConfigComponent(
        id: id,
        kind: kind,
        domain: ComponentDomain.values.byName(domain),
        props: props,
        anchor: anchor,
        meta: meta,
      );
    }

    return null;
  }

  /// 获取元件的元数据（无论硬编码还是配置）。
  ComponentMeta? getMeta(String domain, String kind) {
    return _metas[domain]?[kind] ?? _buildMetaFromHardcoded(domain, kind);
  }
}
```

**设计决策**: `createGeneric` 是单一入口，调用者不需要知道元件是硬编码还是配置驱动的。这满足"向后兼容"要求——旧代码调用方式不变，新功能自动可用。

### 5. ComponentConfigSchema & Loader

```dart
// lib/core/config/schema.dart

/// 元件配置 schema（用于校验 + AI prompt）。
class ComponentConfigSchema {
  static Map<String, dynamic> get schema => {
    '\$schema': 'http://json-schema.org/draft-07/schema#',
    'title': 'ComponentConfig',
    'type': 'object',
    'required': ['kind', 'domain', 'stamp', 'view'],
    'properties': {
      'kind': {'type': 'string', 'description': 'Unique component type identifier'},
      'domain': {
        'type': 'string',
        'enum': ['circuit', 'chemistry', 'mechanics', 'optics', 'biology'],
        'description': 'Scientific domain this component belongs to',
      },
      'ports': {
        'type': 'array',
        'items': {
          'type': 'object',
          'required': ['key'],
          'properties': {
            'key': {'type': 'string'},
            'direction': {'enum': ['input', 'output', 'bidirectional']},
          },
        },
      },
      'properties': {
        'type': 'array',
        'items': {
          'type': 'object',
          'required': ['key', 'type'],
          'properties': {
            'key': {'type': 'string'},
            'type': {'enum': ['number', 'boolean', 'string', 'enum']},
            'default': {}, // any type
            'min': {'type': 'number'},
            'max': {'type': 'number'},
            'enumValues': {'type': 'array', 'items': {'type': 'string'}},
            'description': {'type': 'string'},
          },
        },
      },
      'stamp': {
        'type': 'object',
        'required': ['type', 'params'],
        'properties': {
          'type': {'enum': ['voltageSource', 'currentSource', 'resistor', 'custom']},
          'params': {'type': 'object'},
        },
      },
      'view': {
        'type': 'object',
        'required': ['shape'],
        'properties': {
          'shape': {'enum': ['rectangle', 'circle', 'triangle', 'custom']},
          'icon': {'type': 'string'},
          'primaryColor': {'type': 'string'},
          'width': {'type': 'number', 'default': 64},
          'height': {'type': 'number', 'default': 64},
        },
      },
      'behaviors': {
        'type': 'array',
        'items': {
          'type': 'object',
          'properties': {
            'trigger': {'enum': ['onMessage', 'onOverload', 'onTick']},
            'action': {'enum': ['emitEvent', 'mutateSelf', 'sendMessage']},
            'params': {'type': 'object'},
          },
        },
      },
    },
  };
}

// lib/core/config/loader.dart

class YamlConfigLoader {
  final ComponentConfigSchema _schema = ComponentConfigSchema();

  /// 从目录批量加载所有 `.component.yaml` 文件。
  List<ComponentMeta> loadDirectory(String path) {
    final metas = <ComponentMeta>[];
    // TODO: 使用 dart:io 读取文件系统
    // 伪代码：
    // for (final file in Directory(path).listSync()) {
    //   if (file.path.endsWith('.component.yaml')) {
    //     metas.add(_loadFile(file.path));
    //   }
    // }
    return metas;
  }

  /// 从 YAML 字符串加载单个配置。
  ComponentMeta loadYaml(String yamlString) {
    final doc = loadYaml(yamlString);
    // TODO: 校验 _schema.validate(doc)
    return ComponentMeta.fromJson(doc as Map<String, dynamic>);
  }
}
```

### 6. AI Prompt Template

```yaml
# .workflow/prompts/component-generation.yaml

system: |
  You are an expert physics lab component designer.
  Your task is to generate a valid component configuration
  based on the user's natural language description.

  Rules:
  1. Output ONLY valid YAML matching the schema below.
  2. Use descriptive property descriptions (these appear in the UI).
  3. Choose appropriate stamp types for the component's physics behavior.
  4. Use standard Material icon names for the view.icon field.
  5. Min/max constraints must be physically reasonable.

schema:
  ${ComponentConfigSchema.schema}

examples:
  - description: "A standard 9V battery"
    output: |
      kind: battery
      domain: circuit
      ports:
        - key: positive
          direction: output
        - key: negative
          direction: output
      properties:
        - key: voltage
          type: number
          default: 9.0
          min: 0
          max: 1000
          description: Electromotive force in volts
        - key: internalResistance
          type: number
          default: 0.5
          min: 0
          max: 100
          description: Internal resistance in ohms
      stamp:
        type: voltageSource
        params:
          voltage: "\${voltage}"
          resistance: "\${internalResistance ?? 0}"
      view:
        shape: rectangle
        icon: battery_full
        primaryColor: amber
        width: 64
        height: 64

user: |
  请根据以下描述生成一个元件配置：
  ${description}
```

### 7. ComponentViewRegistry — 动态视图注册

```dart
// lib/widgets/component_view_registry.dart

/// 将 kind → Widget builder，支持运行时注册新视图。
class ComponentViewRegistry {
  final Map<String, WidgetBuilder> _builders = {};

  void register(String kind, WidgetBuilder builder) {
    _builders[kind] = builder;
  }

  Widget build(BuildContext context, String kind, {
    required IExperimentComponent component,
    required ComponentMeta meta,
    CircuitSolvedValues? solvedValues,
    VoidCallback? onTap,
  }) {
    // 1. 优先使用自定义 builder
    final custom = _builders[kind];
    if (custom != null) {
      return custom(context, component, meta, solvedValues, onTap);
    }

    // 2. fallback 到基于 ViewMeta 的通用渲染
    return _GenericComponentView(
      component: component,
      meta: meta,
      solvedValues: solvedValues,
      onTap: onTap,
    );
  }
}

/// 通用元件视图 — 基于 ViewMeta 纯数据渲染。
class _GenericComponentView extends StatelessWidget {
  final IExperimentComponent component;
  final ComponentMeta meta;
  final CircuitSolvedValues? solvedValues;
  final VoidCallback? onTap;

  const _GenericComponentView({
    required this.component,
    required this.meta,
    this.solvedValues,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final view = meta.view;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: view.width,
        height: view.height,
        decoration: BoxDecoration(
          color: _resolveColor(view.primaryColor),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.black45, width: 2),
        ),
        child: Center(
          child: view.icon != null
            ? Icon(_resolveIcon(view.icon!), size: 32)
            : const SizedBox.shrink(),
        ),
      ),
    );
  }

  Color _resolveColor(String? name) => switch (name) {
    'amber' => Colors.amber.shade100,
    'blue' => Colors.blue.shade100,
    'green' => Colors.green.shade100,
    'red' => Colors.red.shade100,
    'yellow' => Colors.yellow.shade100,
    'grey' => Colors.grey.shade300,
    'purple' => Colors.purple.shade100,
    'teal' => Colors.teal.shade100,
    'brown' => Colors.brown.shade100,
    _ => Colors.grey.shade200,
  };

  IconData _resolveIcon(String name) => switch (name) {
    'battery_full' => Icons.battery_full,
    'toggle_on' => Icons.toggle_on,
    'toggle_off' => Icons.toggle_off,
    'lightbulb' => Icons.lightbulb,
    'lightbulb_outline' => Icons.lightbulb_outline,
    'linear_scale' => Icons.linear_scale,
    'electrical_services' => Icons.electrical_services,
    _ => Icons.question_mark,
  };
}
```

**设计决策**:
- `_GenericComponentView` 用纯数据驱动渲染，零硬编码 `if/else`。
- 如果某个元件需要特殊渲染（如 Switch 的动画），可以注册自定义 `WidgetBuilder` 覆盖通用渲染。
- 这实现了"默认可用，特殊可覆盖"的灵活策略。

---

## 🔄 迁移策略 (Migration Path)

```mermaid
sequenceDiagram
    participant Dev as Developer
    participant Old as components.dart
    participant New as components/battery/
    participant Reg as ComponentRegistry

    Dev->>Old: 1. 保持现有代码（不动）
    Dev->>New: 2. 创建 battery/ 目录
    Dev->>New: 3. 编写 battery.component.yaml
    Dev->>New: 4. 拆分 battery_model.dart
    Dev->>New: 5. 拆分 battery_logic.dart
    Dev->>New: 6. 拆分 battery_view.dart
    Dev->>Reg: 7. 注册 meta (自动从 yaml 加载)
    Reg->>Old: 8. 硬编码 factory 仍可用
    Reg->>New: 9. 配置驱动 factory 也可用
    Note over Old,New: 两者共存，逐步迁移
```

### 硬编码 → Config 的桥接

```dart
// lib/domains/circuit/components/battery/battery_meta.dart

/// 硬编码 Battery 类自动生成 ComponentMeta。
/// 这是迁移期间的临时文件；全部迁移完成后可删除。
ComponentMeta get batteryMeta => ComponentMeta(
  kind: 'battery',
  domain: ComponentDomain.circuit,
  ports: [
    PortMeta('positive', direction: PortDirection.output),
    PortMeta('negative', direction: PortDirection.output),
  ],
  props: [
    PropMeta('voltage', type: PropType.number, defaultValue: 9.0,
        min: 0, max: 1000, description: '电动势 (V)'),
    PropMeta('internalResistance', type: PropType.number, defaultValue: 0.5,
        min: 0, max: 100, description: '内阻 (Ω)'),
  ],
  stamp: const StampMeta(
    type: StampType.voltageSource,
    params: {'voltage': r'${voltage}', 'resistance': r'${internalResistance ?? 0}'},
  ),
  view: const ViewMeta(
    shape: 'rectangle',
    icon: 'battery_full',
    primaryColor: 'amber',
    width: 64,
    height: 64,
  ),
);
```

每个硬编码元件配一个 `*_meta.dart` 文件，这样 `ComponentRegistry.getMeta()` 即使在配置未加载时也能返回正确的元数据。

---

## 📊 Architecture Scorecard

| 维度 | 评估 | 说明 |
|------|------|------|
| **可扩展性** | ✅ PASS | 新元件 = 新目录 + YAML，不改现有代码 |
| **关注点分离** | ✅ PASS | Model/Logic/View 物理隔离；Meta 纯数据 |
| **类型安全** | ✅ PASS | 仅 Registry 边界用 dynamic；内部全泛型 |
| **性能** | ✅ PASS | YAML 解析一次缓存；运行时零反射 |
| **向后兼容** | ✅ PASS | 硬编码类保留，混用无感 |
| **AI 友好** | ✅ PASS | Schema 自描述 + prompt 模板 + 示例 |
| **可测试性** | ✅ PASS | 每层可独立单元测试 |
| **复杂度** | ⚠️ MED | 新增 6 个文件 + 1 个目录结构变化，但概念统一 |

---

## 🔍 Architecture Self-Review

| ID | Category | Sev | Check | Result |
|----|----------|-----|-------|--------|
| ARCH-001 | Decision Justification | HIGH | 每个技术选型有 WHY | ✅ PASS |
| ARCH-002 | Trade-offs | MED | 承认方案的取舍 | ✅ PASS (混合策略的利弊已说明) |
| ARCH-004 | Scalability | HIGH | 水平扩展策略 | N/A (单机 Flutter 应用) |
| ARCH-007 | Reliability | HIGH | 无单点故障 | N/A |
| ARCH-008 | Reliability | HIGH | 数据持久化 | N/A |
| ARCH-009 | Reliability | MED | 故障恢复 | N/A |
| ARCH-010 | Security | HIGH | 认证/授权 | N/A (本地实验工具) |
| ARCH-011 | Security | HIGH | 敏感数据处理 | N/A |
| ARCH-012 | Security | MED | 最小攻击面 | ✅ PASS (无网络暴露，无脚本注入) |
| ARCH-013 | Observability | MED | 日志策略 | ⚠️ PARTIAL (需补充 ComponentMessageBus 的 debug 日志) |
| ARCH-015 | Requirements | HIGH | 覆盖所有 NFR | ✅ PASS |
| ARCH-016 | Requirements | HIGH | 满足功能需求 | ✅ PASS |
| ARCH-017 | Consistency | HIGH | 内部无矛盾 | ✅ PASS |
| ARCH-018 | Consistency | MED | 图表一致性 | ✅ PASS |

---

## 🛣️ 与现有架构的关系

本次升级**不替换**现有架构，而是**在其上叠加**新能力：

| 现有模块 | 变化 | 兼容方式 |
|----------|------|----------|
| `IExperimentComponent` | 添加 `copyWith` | 已在修复中完成 |
| `AbstractComponent` | 无变化 | 硬编码类继续 extend |
| `ComponentRegistry` | 增加 `registerMeta()` + `createGeneric()` | 旧 `register()` / `create()` 保留 |
| `EventBus<T>` | 无变化 | `ComponentMessageBus` 独立存在 |
| `InteractionEngine` | 扩展 tick 循环，支持消息处理 | 旧 tick 逻辑不变 |
| `ComponentWidget` | 重构为基于 `ComponentViewRegistry` | 旧 if/else 逻辑迁移到 battery_view.dart 等 |
| `components.dart` | 拆分为 `components/*/model.dart` + `logic.dart` + `view.dart` | 保留原文件作为 barrel export |

---

## 📝 下一步 (PLAN 阶段输入)

ARCHITECT 完成。PLAN 阶段需产出：
1. **任务分解表** — 每个元件(atom)的拆分任务
2. **依赖图** — 哪些任务可以并行
3. **验收标准** — AC-1 ~ AC-8 的验证方式
4. **回滚策略** — 如果 migration 失败如何恢复

📍 **Workflow Progress: 3/7 stages completed**
- ✅ 1. INIT — Project initialized
- ✅ 2. ANALYSE — Requirements decomposed (7 requirements, 8 ACs)
- ✅ 3. ARCHITECT — Architecture designed (6 new modules, hybrid strategy)
- 🔄 4. PLAN — Waiting for review gate
- ⬜ 5. CODE
- ⬜ 6. TEST
- ⬜ 7. FINISHED
