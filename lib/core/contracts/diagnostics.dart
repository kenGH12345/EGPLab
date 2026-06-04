/// Diagnostics value types — domain-agnostic envelope for post-solve reports.
///
/// A [DiagnosticReport] is what an [IDomainAnalyzer] emits per detected issue
/// or status. Keep this purely descriptive; do not embed UI logic here.
library;

/// Severity levels for [DiagnosticReport].
///
/// `info`    — neutral status (e.g. bulb at normal brightness)
/// `warning` — recoverable anomaly (e.g. bulb above 110% rated power)
/// `error`   — circuit failure or destructive event (e.g. burnt bulb)
enum Severity { info, warning, error }

/// Stable identifiers for diagnostic categories.
///
/// Kept as enum (not strings) so consumers can do exhaustive switch and
/// localised UIs can map each code to translated text.
enum DiagnosticCode {
  // Bulb-state reports (domain: circuit)
  bulbDim,
  bulbNormal,
  bulbOverload,
  bulbBurnt,
  // Anomaly reports (domain: circuit)
  shortCircuit,
  openCircuit,
  overloadBurnout,
  isolatedComponent,
  // Structural pre-solve reports (domain-agnostic, shared by every
  // closed-connection experiment; messageZh is customised per domain)
  openLoop, // source not sitting on a closed loop (distinct from electrical openCircuit)
  danglingTerminal, // a node/terminal left unwired
  wireCrossesComponent, // wire segment passes through unrelated component (layout DRC)
}

/// One line of post-solve diagnostic output.
///
/// `referencedEntityIds` enables UI highlighting; `data` carries numeric
/// payload (e.g. measured power, current) for tooltips and AI feedback.
class DiagnosticReport {
  final DiagnosticCode code;
  final Severity severity;
  final String messageEn;
  final String messageZh;
  final List<int> referencedEntityIds;
  final Map<String, dynamic> data;

  const DiagnosticReport({
    required this.code,
    required this.severity,
    required this.messageEn,
    required this.messageZh,
    this.referencedEntityIds = const [],
    this.data = const {},
  });

  Map<String, dynamic> toJson() => {
    'code': code.name,
    'severity': severity.name,
    'messageEn': messageEn,
    'messageZh': messageZh,
    if (referencedEntityIds.isNotEmpty)
      'referencedEntityIds': referencedEntityIds,
    if (data.isNotEmpty) 'data': data,
  };

  @override
  String toString() =>
      'DiagnosticReport(${code.name}, ${severity.name}: $messageEn)';
}
