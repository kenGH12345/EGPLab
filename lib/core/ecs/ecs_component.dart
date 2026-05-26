/// ECS 组件基类 —— 纯数据，零逻辑。
///
/// 任何继承此类的子类都必须满足：
/// 1. 所有字段为 final（不可变）
/// 2. 不含业务逻辑方法（只有数据转换）
/// 3. 可被 const 构造函数创建
abstract class IEcsComponent {
  const IEcsComponent();

  /// 组件类型 —— 使用运行时类型作为唯一标识。
  /// 用于 World 中按类型索引和查询。
  Type get componentType => runtimeType;
}

// PortDirection is defined in core/contracts/port.dart (merged from port_direction.dart).
