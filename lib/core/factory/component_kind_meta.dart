/// 元件类型元数据 —— 由 YAML 派生，喂给 SpecValidator 做端口/属性合法性校验。
///
/// 不存 builder 本身，只存"扁平索引"（端口名集合 + 可覆盖字段集合），
/// 体积比 builder 小一个数量级，便于内联在 [ComponentTypeRegistry] 中。
library;

class ComponentKindMeta {
  /// 此 kind 声明的端口名（来自所有 PortComponent.props.key）。
  final Set<String> portKeys;

  /// 此 kind 允许运行时覆盖的属性字段（YAML overrides 列表）。
  final Set<String> overridableProps;

  const ComponentKindMeta({
    required this.portKeys,
    required this.overridableProps,
  });

  /// 空元数据 —— 在 kind 缺失元数据时由 metaOf 返回，避免空指针。
  static const ComponentKindMeta empty = ComponentKindMeta(
    portKeys: <String>{},
    overridableProps: <String>{},
  );

  Map<String, dynamic> toJson() => {
    'portKeys': portKeys.toList()..sort(),
    'overridableProps': overridableProps.toList()..sort(),
  };
}
