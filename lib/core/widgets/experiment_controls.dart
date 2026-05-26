/// Reusable atomic interaction controls for experiment panels.
///
/// Provides styled, domain-agnostic widgets that maintain visual consistency
/// across all experiment domains (buoyancy, lever, optics, circuit).
///
/// Current controls:
/// - [ExperimentSlider]: Professional slider with label, value, formula, unit
///
/// Future controls (when 3+ domains need them):
/// - ExperimentSwitch, ExperimentDropdown
library;

import 'package:flutter/material.dart';

/// A professional-styled slider control for experiment parameters.
///
/// Renders a card with:
/// - Color-coded left bar indicator
/// - Parameter label and current value display
/// - Optional formula annotation
/// - Themed slider track and thumb
/// - Min/max range labels
///
/// Usage:
/// ```dart
/// ExperimentSlider(
///   label: '物体密度 ρ物',
///   unit: 'kg/m³',
///   value: 500,
///   min: 100,
///   max: 3000,
///   divisions: 58,
///   color: Colors.orange,
///   displayScale: 1.0,
///   displayDecimals: 3,
///   formula: 'ρ物 = m / V',
///   onChanged: (v) => setState(() => _density = v),
///   onChangeEnd: (v) => provider.commit(v),
/// )
/// ```
class ExperimentSlider extends StatelessWidget {
  final String label;
  final String unit;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final Color color;
  final double displayScale;
  final int displayDecimals;
  final String? formula;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeEnd;

  const ExperimentSlider({
    super.key,
    required this.label,
    required this.unit,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    this.color = Colors.blue,
    this.displayScale = 1.0,
    this.displayDecimals = 3,
    this.formula,
    this.onChanged,
    this.onChangeEnd,
  });

  @override
  Widget build(BuildContext context) {
    final displayValue = (value * displayScale).toStringAsFixed(displayDecimals);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.25), width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 4,
                height: 16,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade800,
                  ),
                ),
              ),
              Text(
                '$displayValue $unit',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Color.lerp(color, Colors.black, 0.35)!,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          if (formula != null)
            Padding(
              padding: const EdgeInsets.only(left: 12, top: 2),
              child: Text(
                formula!,
                style: TextStyle(
                  fontSize: 9,
                  color: Colors.grey.shade500,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          const SizedBox(height: 6),
          SliderTheme(
            data: SliderThemeData(
              activeTrackColor: color.withValues(alpha: 0.7),
              thumbColor: color,
              inactiveTrackColor: color.withValues(alpha: 0.15),
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
            ),
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              divisions: divisions,
              onChanged: onChanged,
              onChangeEnd: onChangeEnd,
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                (min * displayScale).toStringAsFixed(displayDecimals),
                style: TextStyle(fontSize: 9, color: Colors.grey.shade400),
              ),
              Text(
                (max * displayScale).toStringAsFixed(displayDecimals),
                style: TextStyle(fontSize: 9, color: Colors.grey.shade400),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
