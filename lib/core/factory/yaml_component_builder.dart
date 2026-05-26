import 'package:yaml/yaml.dart';
import '../ecs/ecs_component.dart' show IEcsComponent;
import 'component_kind_meta.dart';
import 'component_constructor_registry.dart';

/// 声明式 YAML 元件构建器。
///
/// 把一份 YAML 元件 schema（`kind` + `components` + `overrides` + `aliases`）
/// 转换为运行时 [ComponentBuilder]：输入 props，输出组件列表。
///
/// schema 示例：
/// ```yaml
/// kind: battery
/// aliases: []
/// overrides: [voltage, internalResistance]
/// components:
///   - type: VoltageSourceComponent
///     props:
///       voltage: 9.0
///       internalResistance: 0.001
///   - type: ResistanceComponent
///     props:
///       resistance: 0.001
///   - type: PortComponent
///     props: { key: positive, direction: output }
/// ```
///
/// 语义：
/// - `overrides`：运行时 props 中，命中此列表的 key 会覆盖同名字段到所有 component 的 props 中。
/// - 未在 `overrides` 中的 props 会被忽略，避免误污染。
class YamlComponentBuilder {
  /// 元件 kind（battery/resistor/...）。
  final String kind;

  /// 别名列表（同一个 builder 可以绑定多个 kind，如 burnt_bulb + burnt-bulb）。
  final List<String> aliases;

  /// 运行时 props 允许覆盖的字段白名单。
  final Set<String> overrides;

  /// 解析后的组件声明列表。
  final List<_ComponentSpec> _specs;

  YamlComponentBuilder._({
    required this.kind,
    required this.aliases,
    required this.overrides,
    required List<_ComponentSpec> specs,
  }) : _specs = specs;

  /// 从 YAML 文本构建。文本格式错误时抛异常。
  factory YamlComponentBuilder.fromYamlString(String text) {
    final doc = loadYaml(text);
    if (doc is! YamlMap) {
      throw FormatException('YAML 根节点必须是 Map，实际是 ${doc.runtimeType}');
    }
    return YamlComponentBuilder.fromMap(
      _deepToDart(doc) as Map<String, dynamic>,
    );
  }

  /// 从已转换的 Dart Map 构建。
  factory YamlComponentBuilder.fromMap(Map<String, dynamic> map) {
    final kind = map['kind']?.toString();
    if (kind == null || kind.isEmpty) {
      throw FormatException('YAML 缺少 kind 字段');
    }

    final aliases =
        (map['aliases'] as List?)?.map((e) => e.toString()).toList() ??
        <String>[];
    final overrides = ((map['overrides'] as List?) ?? const [])
        .map((e) => e.toString())
        .toSet();

    final rawComponents = map['components'] as List?;
    if (rawComponents == null || rawComponents.isEmpty) {
      throw FormatException('YAML[$kind] 缺少 components 列表');
    }

    final specs = <_ComponentSpec>[];
    for (final raw in rawComponents) {
      if (raw is! Map) {
        throw FormatException('YAML[$kind] components 中存在非 Map 项: $raw');
      }
      final m = raw.cast<String, dynamic>();
      final type = m['type']?.toString();
      if (type == null || type.isEmpty) {
        throw FormatException('YAML[$kind] 某个 component 缺少 type 字段');
      }
      final props =
          (m['props'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{};
      specs.add(_ComponentSpec(type: type, defaultProps: props));
    }

    return YamlComponentBuilder._(
      kind: kind,
      aliases: aliases,
      overrides: overrides,
      specs: specs,
    );
  }

  /// 在给定运行时 props 下构建组件列表。
  ///
  /// [runtimeProps] 来自 [AssemblySpec.components.props]（用户选择/AI 生成的值）。
  /// 仅 [overrides] 列表中声明的字段会被注入，避免意外覆盖。
  List<IEcsComponent> build(
    Map<String, dynamic> runtimeProps, {
    ComponentConstructorRegistry? registry,
  }) {
    final ctorRegistry = registry ?? ComponentConstructorRegistry.instance;
    final result = <IEcsComponent>[];
    for (final spec in _specs) {
      final merged = <String, dynamic>{...spec.defaultProps};
      for (final key in overrides) {
        if (runtimeProps.containsKey(key) && _specAcceptsOverride(spec, key)) {
          merged[key] = runtimeProps[key];
        }
      }
      result.add(ctorRegistry.construct(spec.type, merged));
    }
    return result;
  }

  /// 某个 override 是否应该下发到这个 component —— 当前采用宽松策略：
  /// 只要该 component 默认 props 中有同名字段就覆盖。
  /// 若无该字段（例如 PortComponent 不含 voltage），则跳过以避免污染。
  bool _specAcceptsOverride(_ComponentSpec spec, String key) {
    return spec.defaultProps.containsKey(key);
  }

  /// 派生此 builder 的扁平元数据（喂给 SpecValidator）。
  ///
  /// portKeys 来自所有 PortComponent.props.key；overridableProps 即 [overrides]。
  ComponentKindMeta get metadata {
    final ports = <String>{};
    for (final spec in _specs) {
      if (spec.type == 'PortComponent') {
        final key = spec.defaultProps['key'];
        if (key is String && key.isNotEmpty) ports.add(key);
      }
    }
    return ComponentKindMeta(
      portKeys: Set.unmodifiable(ports),
      overridableProps: Set.unmodifiable(overrides),
    );
  }
}

/// 单个组件声明（类型名 + 默认 props）。
class _ComponentSpec {
  final String type;
  final Map<String, dynamic> defaultProps;

  _ComponentSpec({required this.type, required this.defaultProps});
}

/// 递归将 [YamlMap]/[YamlList] 转换为 Dart 原生 [Map]/[List]。
///
/// yaml 包默认返回的 [YamlMap] 无法通过 `as Map<String, dynamic>` 直接转换，
/// 且嵌套结构需要完整下钻。
dynamic _deepToDart(dynamic v) {
  if (v is YamlMap) {
    final result = <String, dynamic>{};
    v.forEach((key, value) {
      result[key.toString()] = _deepToDart(value);
    });
    return result;
  }
  if (v is YamlList) {
    return v.map(_deepToDart).toList();
  }
  return v;
}
