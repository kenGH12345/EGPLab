/// Reusable formula overlay widget for experiment canvases.
///
/// Provides a consistent, professional-styled overlay that displays:
/// - Experiment title with domain accent color
/// - Core physics formula in bold
/// - Condition rule chips (e.g. "F浮≥G→上浮")
/// - Optional metric entries (e.g. "F浮=2.5 N")
///
/// All four domains (buoyancy, lever, optics, circuit) use this widget
/// with different [FormulaOverlayConfig] data, eliminating per-domain
/// duplication of _XxxFormulaOverlay and _ConditionChip private classes.
library;

import 'package:flutter/material.dart';

// ── Data Models ──

/// Configuration for [ExperimentFormulaOverlay].
///
/// Domain canvases construct this config with their specific title, formula,
/// accent color, condition rules, and live metrics.
class FormulaOverlayConfig {
  final String title;
  final String formula;
  final Color accentColor;
  final List<ConditionRule> conditions;
  final List<MetricEntry> metrics;

  const FormulaOverlayConfig({
    required this.title,
    required this.formula,
    required this.accentColor,
    this.conditions = const [],
    this.metrics = const [],
  });
}

/// A single condition rule chip (e.g. "F浮≥G→上浮" in green).
class ConditionRule {
  final String text;
  final Color color;

  const ConditionRule(this.text, this.color);
}

/// A live metric entry displayed as "label=value unit".
class MetricEntry {
  final String label;
  final String value;
  final Color? valueColor;

  const MetricEntry({
    required this.label,
    required this.value,
    this.valueColor,
  });
}

// ── Widgets ──

/// Professional formula overlay for experiment canvases.
///
/// Positioned at canvas top-left, shows the experiment title, core formula,
/// condition rule chips, and live metrics.
///
/// Usage:
/// ```dart
/// Positioned(
///   left: 12, top: 8,
///   child: ExperimentFormulaOverlay(
///     config: FormulaOverlayConfig(
///       title: '浮力（阿基米德原理）',
///       formula: 'F浮 = ρ液 · g · V排',
///       accentColor: Colors.blue,
///       conditions: [
///         ConditionRule('F浮≥G→上浮', Colors.green),
///         ConditionRule('F浮=G→漂浮', Colors.blue),
///         ConditionRule('F浮<G→下沉', Colors.red),
///       ],
///       metrics: [
///         MetricEntry(label: 'F浮=', value: '2.5 N', valueColor: Colors.blue),
///       ],
///     ),
///   ),
/// )
/// ```
class ExperimentFormulaOverlay extends StatelessWidget {
  final FormulaOverlayConfig config;

  const ExperimentFormulaOverlay({super.key, required this.config});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: config.accentColor.withValues(alpha: 0.3),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            config.title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: _titleColor,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            config.formula,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: _formulaColor,
            ),
          ),
          if (config.conditions.isNotEmpty) ...[
            const SizedBox(height: 2),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < config.conditions.length; i++) ...[
                  if (i > 0) const SizedBox(width: 4),
                  _ConditionChip(rule: config.conditions[i]),
                ],
              ],
            ),
          ],
          if (config.metrics.isNotEmpty) ...[
            const SizedBox(height: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < config.metrics.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  _buildMetric(config.metrics[i]),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  Color get _titleColor =>
      Color.lerp(config.accentColor, Colors.black, 0.35)!;

  Color get _formulaColor =>
      Color.lerp(config.accentColor, Colors.black, 0.2)!;

  Widget _buildMetric(MetricEntry m) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          m.label,
          style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
        ),
        Text(
          m.value,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: m.valueColor ?? Colors.grey.shade800,
          ),
        ),
      ],
    );
  }
}

/// A small chip widget displaying a condition rule with color coding.
///
/// Used internally by [ExperimentFormulaOverlay] and also available
/// for standalone use if needed.
class _ConditionChip extends StatelessWidget {
  final ConditionRule rule;

  const _ConditionChip({required this.rule});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: rule.color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(3),
        border: Border.all(
          color: rule.color.withValues(alpha: 0.3),
          width: 0.5,
        ),
      ),
      child: Text(
        rule.text,
        style: TextStyle(
          fontSize: 8,
          fontWeight: FontWeight.w600,
          color: rule.color,
        ),
      ),
    );
  }
}
