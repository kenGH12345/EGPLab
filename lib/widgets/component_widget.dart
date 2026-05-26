import 'package:flutter/material.dart';
import '../core/ecs/ecs_index.dart';
import '../domains/circuit/ecs/lighting_state_component.dart';

/// Domain-agnostic widget that renders a single ECS entity using its
/// [VisualComponent].
///
/// Domain-specific decoration (e.g. circuit voltage-source amber border) is
/// supplied by the caller through [borderColor] — the widget itself does NOT
/// inspect domain components.
class ComponentWidget extends StatelessWidget {
  final VoidCallback? onTap;

  /// Entity to render. Must carry a [VisualComponent] or nothing renders.
  final EcsEntity entity;

  /// Border color override; null falls back to a neutral grey.
  final Color? borderColor;

  const ComponentWidget({
    super.key,
    required this.entity,
    this.onTap,
    this.borderColor,
  });

  /// Backwards-compatible factory used by older callers.
  factory ComponentWidget.fromEntity({
    required EcsEntity entity,
    VoidCallback? onTap,
    Color? borderColor,
  }) {
    return ComponentWidget(
      entity: entity,
      onTap: onTap,
      borderColor: borderColor,
    );
  }

  @override
  Widget build(BuildContext context) {
    final visual = entity.get<VisualComponent>();
    if (visual == null) return const SizedBox.shrink();

    // K-3 / DEC-2026-05-K-2：电路域灯泡读 LightingStateComponent 决定视觉态。
    // 非电路域实体（浮力/光学/杠杆）不会有此组件 → null check 保护跨域。
    final lighting = entity.get<LightingStateComponent>();
    final effectiveBorderColor =
        _borderForLighting(lighting) ?? borderColor ?? Colors.black45;
    final iconOpacity = _iconOpacityForLighting(lighting);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: visual.width,
        height: visual.height,
        decoration: BoxDecoration(
          color: _resolveColor(visual.primaryColor),
          borderRadius: _resolveBorderRadius(visual.shape, visual.width),
          border: Border.all(color: effectiveBorderColor, width: 2),
        ),
        child: Stack(
          children: [
            if (visual.icon != null)
              Center(
                child: Opacity(
                  opacity: iconOpacity,
                  child: Icon(
                    _resolveIcon(visual.icon!),
                    size: 32,
                    color: Colors.black87,
                  ),
                ),
              ),
            if (visual.icon != null)
              Positioned(
                top: 2,
                left: 2,
                child: Text(
                  entity.id.toString(),
                  style: const TextStyle(fontSize: 8, color: Colors.grey),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// K-3：把 LightingState 翻译为边框颜色。null → 维持上游传入的 borderColor。
  static Color? _borderForLighting(LightingStateComponent? lighting) {
    if (lighting == null) return null;
    switch (lighting.state) {
      case LightingState.off:
        return Colors.grey.shade400;
      case LightingState.normal:
        return Colors.amber;
      case LightingState.overload:
        return Colors.red;
      case LightingState.destroyed:
        return Colors.grey.shade700;
    }
  }

  /// K-3：把 LightingState 翻译为图标透明度（destroyed 半透明，其余满）。
  static double _iconOpacityForLighting(LightingStateComponent? lighting) {
    if (lighting == null) return 1.0;
    return lighting.state == LightingState.destroyed ? 0.4 : 1.0;
  }

  static Color _resolveColor(String? name) => switch (name) {
    'amber' => Colors.amber.shade100,
    'blue' => Colors.blue.shade100,
    'green' => Colors.green.shade100,
    'red' => Colors.red.shade100,
    'yellow' => Colors.yellow.shade100,
    'grey' => Colors.grey.shade300,
    'purple' => Colors.purple.shade100,
    'teal' => Colors.teal.shade100,
    'brown' => Colors.brown.shade100,
    'orange' => Colors.orange.shade100,
    'deepOrange' => Colors.deepOrange.shade200,
    'blueGrey' => Colors.blueGrey.shade300,
    _ => Colors.grey.shade200,
  };

  /// K-5 / DEC-2026-05-K-5: yaml icon 名 → IconData 映射表。
  ///
  /// 暴露为 @visibleForTesting 供 [icon_registry_drift_test] 防漂移检测。
  /// 21 个 yaml 元件 icon 字段全部命中显式分支，question_mark 仅作为最后的防御兜底。
  ///
  /// 历史：battery_full 在 Windows desktop Flutter 某些版本退化为字符兜底渲染，
  /// 改映射到 battery_charging_full（codepoint 0xe1a3，相邻位但渲染稳定）。
  @visibleForTesting
  static IconData resolveIconForTest(String name) => _resolveIcon(name);

  static IconData _resolveIcon(String name) => switch (name) {
    // === 电路域 ===
    'battery_full' => Icons.battery_charging_full,
    'toggle_on' => Icons.toggle_on,
    'toggle_off' => Icons.toggle_off,
    'lightbulb' => Icons.lightbulb,
    'lightbulb_outline' => Icons.lightbulb_outline,
    'linear_scale' => Icons.linear_scale,
    'electrical_services' => Icons.electrical_services,
    'bolt' => Icons.bolt,
    'highlight' => Icons.highlight,
    // === 浮力域 ===
    'spa' => Icons.spa,
    'square' => Icons.square,
    'terrain' => Icons.terrain,
    'water_drop' => Icons.water_drop,
    'park' => Icons.park,
    // === 杠杆域 ===
    'horizontal_rule' => Icons.horizontal_rule,
    // === 杠杆域扩展（固定墙/质量块） ===
    'crop_portrait' => Icons.crop_portrait,
    'crop_square' => Icons.crop_square,
    // === 光学域 ===
    'wb_sunny' => Icons.wb_sunny,
    'water' => Icons.water,
    'crop_landscape' => Icons.crop_landscape,
    // === 兜底防御 ===
    _ => Icons.question_mark,
  };

  static BorderRadius _resolveBorderRadius(String shape, double width) =>
      switch (shape) {
        'circle' => BorderRadius.circular(width / 2),
        'rectangle' => BorderRadius.circular(8),
        'triangle' => BorderRadius.zero,
        _ => BorderRadius.circular(4),
      };
}
