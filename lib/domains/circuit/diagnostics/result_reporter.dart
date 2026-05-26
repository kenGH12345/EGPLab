/// ResultReporter —— 把求解后的灯泡功率状态翻译成语义化 DiagnosticReport。
///
/// 规则（DEC：教学语义优先于电气语义）：
/// - actualPower < 30% rated → BULB_DIM        (info)
/// - 30%~110% rated         → BULB_NORMAL     (info)
/// - >110% 且未烧毁         → BULB_OVERLOAD   (warning)
/// - destroyed == true      → BULB_BURNT      (error)
library;

import '../../../core/contracts/diagnostics.dart';
import '../../../core/contracts/domain.dart';
import '../../../core/ecs/ecs_world.dart';
import '../ecs/circuit_ecs_components.dart';
import 'thresholds.dart';

class ResultReporter implements IDomainAnalyzer {
  const ResultReporter();

  @override
  List<DiagnosticReport> analyze(EcsWorld world) {
    final reports = <DiagnosticReport>[];
    for (final (id, rated, burnout)
        in world.query2<RatedPowerComponent, BurnoutComponent>()) {
      reports.add(_classify(id, rated, burnout));
    }
    return reports;
  }

  DiagnosticReport _classify(
    int entityId,
    RatedPowerComponent rated,
    BurnoutComponent burnout,
  ) {
    if (burnout.destroyed) {
      return DiagnosticReport(
        code: DiagnosticCode.bulbBurnt,
        severity: Severity.error,
        messageEn: 'Bulb #$entityId burnt out.',
        messageZh: '灯泡 #$entityId 已烧毁。',
        referencedEntityIds: [entityId],
        data: {
          'ratedPower': rated.ratedPower,
          if (burnout.actualPower != null) 'actualPower': burnout.actualPower,
        },
      );
    }

    final actual = burnout.actualPower ?? 0.0;
    final ratio = rated.ratedPower <= 0 ? 0.0 : actual / rated.ratedPower;

    if (ratio < CircuitThresholds.bulbDimMaxRatio) {
      return DiagnosticReport(
        code: DiagnosticCode.bulbDim,
        severity: Severity.info,
        messageEn:
            'Bulb #$entityId is dim (${(ratio * 100).toStringAsFixed(1)}% rated).',
        messageZh:
            '灯泡 #$entityId 暗淡（${(ratio * 100).toStringAsFixed(1)}% 额定功率）。',
        referencedEntityIds: [entityId],
        data: {
          'ratedPower': rated.ratedPower,
          'actualPower': actual,
          'ratio': ratio,
        },
      );
    }
    if (ratio <= CircuitThresholds.bulbNormalMaxRatio) {
      return DiagnosticReport(
        code: DiagnosticCode.bulbNormal,
        severity: Severity.info,
        messageEn:
            'Bulb #$entityId at normal brightness (${(ratio * 100).toStringAsFixed(1)}% rated).',
        messageZh:
            '灯泡 #$entityId 正常亮度（${(ratio * 100).toStringAsFixed(1)}% 额定功率）。',
        referencedEntityIds: [entityId],
        data: {
          'ratedPower': rated.ratedPower,
          'actualPower': actual,
          'ratio': ratio,
        },
      );
    }
    return DiagnosticReport(
      code: DiagnosticCode.bulbOverload,
      severity: Severity.warning,
      messageEn:
          'Bulb #$entityId overloaded (${(ratio * 100).toStringAsFixed(1)}% rated).',
      messageZh: '灯泡 #$entityId 过载（${(ratio * 100).toStringAsFixed(1)}% 额定功率）。',
      referencedEntityIds: [entityId],
      data: {
        'ratedPower': rated.ratedPower,
        'actualPower': actual,
        'ratio': ratio,
      },
    );
  }
}
