/// 电路诊断阈值集中常量。
///
/// 集中放置便于教学场景调参（不同年级可以替换成不同教材的阈值）。
library;

class CircuitThresholds {
  /// 灯泡 dim → normal 边界（实际功率 / 额定功率）。
  static const double bulbDimMaxRatio = 0.30;

  /// 灯泡 normal → overload 边界。
  static const double bulbNormalMaxRatio = 1.10;

  /// 短路检测：电流大于此值 + 总回路低阻 → 视为短路。
  static const double shortCircuitCurrent = 100.0;

  /// 短路检测：总回路电阻低于此值 + 大电流 → 视为短路。
  static const double shortCircuitResistance = 0.01;

  CircuitThresholds._();
}
