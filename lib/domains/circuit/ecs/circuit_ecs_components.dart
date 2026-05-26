import '../../../core/ecs/ecs_component.dart';
import '../../../core/contracts/port.dart' show PortDirection;

// PositionComponent and VisualComponent are domain-agnostic and now live
// in core/ecs/core_ecs_components.dart. Re-exported here for backward compat
// with existing circuit-internal imports.
export '../../../core/ecs/core_ecs_components.dart'
    show PositionComponent, VisualComponent;

/// 电压源组件 —— 提供电动势和内阻。
///
/// 适用实体：电池、发电机、太阳能板等任何提供电压的元件。
/// 在 MNA 求解中贡献电压源 stamp。
class VoltageSourceComponent extends IEcsComponent {
  /// 电动势（开路电压），单位伏特（V）。
  final double voltage;

  /// 电源内阻，单位欧姆（Ω）。
  /// 较小的内阻使电源更接近理想电压源。
  final double internalResistance;

  const VoltageSourceComponent({
    required this.voltage,
    this.internalResistance = 0.001,
  });
}

/// 电阻组件 —— 欧姆特性。
///
/// 适用实体：电阻器、灯泡、导线、开关（闭合状态）等任何具有电阻特性的元件。
/// 在 MNA 求解中贡献电导 stamp（G = 1/R）。
class ResistanceComponent extends IEcsComponent {
  /// 电阻值，单位欧姆（Ω）。
  /// 必须为正值；零电阻（超导体）和无穷大电阻（开路）需要特殊处理。
  final double resistance;

  const ResistanceComponent({required this.resistance});
}

/// 开关状态组件。
///
/// 适用实体：开关、继电器、断路器等。
/// 当 isOpen 为 true 时，等效电阻为无穷大（开路）。
class SwitchComponent extends IEcsComponent {
  /// 是否处于断开状态。
  /// true = 开路（电流无法通过）；
  /// false = 闭合（电流正常通过，电阻由 ResistanceComponent 决定）。
  final bool isOpen;

  const SwitchComponent({this.isOpen = true});

  SwitchComponent copyWith({bool? isOpen}) {
    return SwitchComponent(isOpen: isOpen ?? this.isOpen);
  }
}

/// 烧损状态组件。
///
/// 适用实体：灯泡、保险丝、电阻器等可能因过载而损坏的元件。
/// 当 destroyed 为 true 时，等效电阻变为无穷大。
class BurnoutComponent extends IEcsComponent {
  /// 是否已烧毁。
  final bool destroyed;

  /// 导致烧毁时的实际功率（仅用于调试和显示），单位瓦特（W）。
  final double? actualPower;

  const BurnoutComponent({this.destroyed = false, this.actualPower});

  BurnoutComponent copyWith({bool? destroyed, double? actualPower}) {
    return BurnoutComponent(
      destroyed: destroyed ?? this.destroyed,
      actualPower: actualPower ?? this.actualPower,
    );
  }
}

/// 额定功率组件 —— 过载检测阈值。
///
/// 适用实体：灯泡、电阻器、电机等。
/// 实际功率超过 1.5 倍额定功率时触发 OverloadCheckSystem 烧毁判定。
class RatedPowerComponent extends IEcsComponent {
  /// 额定功率（最大安全工作功率），单位瓦特（W）。
  final double ratedPower;

  const RatedPowerComponent({required this.ratedPower});
}

/// 端口组件 —— 电路连接拓扑。
///
/// 每个实体可包含多个 PortComponent（通过不同 key 区分）。
/// 端口定义了元件在电路图中的连接点，也是 MNA 矩阵的节点基础。
class PortComponent extends IEcsComponent {
  /// 端口标识符（如 positive / negative / a / b）。
  /// 在同一实体内必须唯一。
  final String key;

  /// 端口方向 —— 决定电流/信号的允许流向。
  final PortDirection direction;

  const PortComponent({
    required this.key,
    this.direction = PortDirection.bidirectional,
  });
}
