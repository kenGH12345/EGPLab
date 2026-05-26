/// Reusable base class for experiment parameter control panels.
///
/// Professional right-side panel design with:
/// - Card-based parameter groups with color-coded labels
/// - Vertical slider layout (label above, value below)
/// - Physics formula annotations
/// - Derived quantity display
///
/// Subclasses implement [buildParameterSliders] to declare their parameters
/// and [onCommit] to apply the value to the ECS world.
library;

import 'package:flutter/material.dart';

import '../../providers/experiment_provider.dart';
import '../widgets/experiment_controls.dart';

/// Describes a single slider parameter for the professional panel.
class ParameterSliderConfig {
  final String label;
  final String unit;
  final double min;
  final double max;
  final int divisions;
  final double initialValue;
  final double displayScale;
  final int displayDecimals;
  final ValueChanged<double> onCommit;
  final Color color;
  final String? formula;

  const ParameterSliderConfig({
    required this.label,
    required this.unit,
    required this.min,
    required this.max,
    required this.divisions,
    required this.initialValue,
    this.displayScale = 1.0,
    this.displayDecimals = 3,
    required this.onCommit,
    this.color = Colors.blue,
    this.formula,
  });
}

/// Describes a derived (read-only) quantity to display in the panel.
class DerivedQuantityConfig {
  final String label;
  final String unit;
  final String value;
  final Color color;
  final String? formula;

  const DerivedQuantityConfig({
    required this.label,
    required this.unit,
    required this.value,
    this.color = Colors.black87,
    this.formula,
  });
}

/// Abstract base for experiment control panels.
///
/// Override [buildParameterSliders] to define the domain-specific sliders.
/// Override [buildDerivedQuantities] to show computed physics results.
/// Override [panelTitle] for the panel header.
/// The base [build] method renders them in a professional right-side panel.
abstract class ExperimentControlPanel extends StatefulWidget {
  final ExperimentProvider provider;

  const ExperimentControlPanel({super.key, required this.provider});

  @override
  ExperimentControlPanelState createState();
}

abstract class ExperimentControlPanelState<T extends ExperimentControlPanel>
    extends State<T> {
  /// Panel title shown at the top.
  String get panelTitle => '实验参数';

  /// Panel accent color.
  Color get accentColor => Colors.blue;

  /// Core principle formula shown below the header (e.g. 'F浮 = ρ液gV排').
  String? get principleFormula => null;

  /// Brief description of the principle.
  String? get principleDescription => null;

  /// Condition rules shown in a highlighted box (e.g. 'F浮 ≥ G → 上浮').
  List<String> get conditionRules => const [];

  /// Subclasses return their slider configurations here.
  List<ParameterSliderConfig> buildParameterSliders();

  /// Subclasses return derived (computed) quantities to display.
  List<DerivedQuantityConfig> buildDerivedQuantities() => const [];

  late List<double> _values;

  @override
  void initState() {
    super.initState();
    final sliders = buildParameterSliders();
    _values = sliders.map((s) => s.initialValue).toList();
  }

  @override
  Widget build(BuildContext context) {
    final sliders = buildParameterSliders();
    // Always sync _values with current slider initialValues on each build.
    // This fixes the desync bug: after onCommit triggers tick() → notifyListeners(),
    // the widget rebuilds with new initialValues from the ECS world,
    // but _values still holds stale values from the previous build.
    if (_values.length != sliders.length) {
      _values = sliders.map((s) => s.initialValue).toList();
    } else {
      for (var i = 0; i < sliders.length; i++) {
        _values[i] = sliders[i].initialValue;
      }
    }
    final derived = buildDerivedQuantities();

    return Container(
      width: 280,
      decoration: BoxDecoration(
        color: const Color(0xFFF8F9FA),
        border: Border(left: BorderSide(color: accentColor.withValues(alpha: 0.3), width: 1)),
      ),
      child: Column(
        children: [
          _buildHeader(),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              children: [
                if (principleFormula != null) ...[
                  _buildPrincipleSection(),
                  const SizedBox(height: 8),
                ],
                ...List.generate(sliders.length, (i) => _buildSliderCard(sliders[i], i)),
                if (derived.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _buildDerivedSection(derived),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: 0.08),
        border: Border(bottom: BorderSide(color: accentColor.withValues(alpha: 0.2), width: 1)),
      ),
      child: Text(
        panelTitle,
        style: TextStyle(
          color: Color.lerp(accentColor, Colors.black, 0.35)!,
          fontSize: 14,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _buildPrincipleSection() {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: accentColor.withValues(alpha: 0.2), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (principleDescription != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                principleDescription!,
                style: TextStyle(fontSize: 9, color: Colors.grey.shade600, height: 1.3),
              ),
            ),
          Text(
            principleFormula!,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: Color.lerp(accentColor, Colors.black, 0.2)!,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (conditionRules.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 3,
              children: conditionRules.map((r) => Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: accentColor.withValues(alpha: 0.15), width: 0.5),
                ),
                child: Text(
                  r,
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade700,
                  ),
                ),
              )).toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSliderCard(ParameterSliderConfig cfg, int index) {
    return ExperimentSlider(
      label: cfg.label,
      unit: cfg.unit,
      value: _values[index].clamp(cfg.min, cfg.max),
      min: cfg.min,
      max: cfg.max,
      divisions: cfg.divisions,
      color: cfg.color,
      displayScale: cfg.displayScale,
      displayDecimals: cfg.displayDecimals,
      formula: cfg.formula,
      onChanged: (v) {
        setState(() => _values[index] = v);
        cfg.onCommit(v);
      },
    );
  }

  Widget _buildDerivedSection(List<DerivedQuantityConfig> derived) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade200, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.calculate_outlined, size: 14, color: Colors.grey.shade600),
              const SizedBox(width: 6),
              Text(
                '计算结果',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey.shade700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...derived.map((d) => _buildDerivedRow(d)),
        ],
      ),
    );
  }

  Widget _buildDerivedRow(DerivedQuantityConfig d) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 12,
            decoration: BoxDecoration(
              color: d.color,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  d.label,
                  style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
                ),
                if (d.formula != null)
                  Text(
                    d.formula!,
                    style: TextStyle(
                      fontSize: 8,
                      color: Colors.grey.shade400,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
              ],
            ),
          ),
          Text(
            '${d.value} ${d.unit}',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: d.color is MaterialColor ? (d.color as MaterialColor).shade800 : d.color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
