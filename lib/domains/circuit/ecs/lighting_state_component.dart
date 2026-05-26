import '../../../core/ecs/ecs_component.dart';

/// 灯泡视觉发光状态枚举。
///
/// K-2 / DEC-2026-05-K-3：把"功率与额定值的比值"转译为人类视觉可识别的离散态，
/// 让 [ComponentWidget] 能根据状态切换边框颜色和图标透明度。
enum LightingState {
  /// 未通电（电流 ≈ 0 或 SolveResult 缺失）。
  off,

  /// 正常发光（功率 ≤ 额定值 1.0×）。
  normal,

  /// 过载警示（额定值 1.0× ~ 1.5×），尚未烧毁。
  overload,

  /// 已烧毁（[BurnoutComponent.destroyed] = true）。
  destroyed,
}

/// 灯泡发光态视觉组件。
///
/// 由 [LightingStateSystem] 在 postProcess 阶段写入，
/// 由 [ComponentWidget] 渲染时读取以决定颜色/亮度。
///
/// 仅挂载于具备 [RatedPowerComponent] 的实体（典型：灯泡、LED）。
/// 非电路域实体（浮力浮体、光学反射镜、杠杆砝码）永不获得此组件，
/// ComponentWidget 通过 null 检查保护跨域渲染。
class LightingStateComponent extends IEcsComponent {
  /// 当前发光状态。
  final LightingState state;

  /// 归一化亮度（0..1）。off=0, normal=1.0, overload=1.2(过曝), destroyed=0.4(余晖)。
  /// 仅供视觉渲染，不参与物理求解。
  final double brightness;

  const LightingStateComponent({
    this.state = LightingState.off,
    this.brightness = 0.0,
  });

  LightingStateComponent copyWith({LightingState? state, double? brightness}) {
    return LightingStateComponent(
      state: state ?? this.state,
      brightness: brightness ?? this.brightness,
    );
  }
}
