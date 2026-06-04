// Declarative specification for building an ECS circuit world.
///
/// No runtime dependencies — pure data structures for YAML loading.
library;

import '../services/spec_metadata.dart';

/// Full experiment specification.
class AssemblySpec {
  final String domain;
  final List<ComponentDecl> components;
  final List<ConnectionDecl> connections;

  /// Optional UI/AI metadata. May be null if the experiment does not use metadata.
  final SpecMetadata? metadata;

  // ── Phase 3: Cross-datasource reference/phenomenon validation ──
  /// Expected phenomenon IDs referenced from <domain>.json `phenomena[]`.
  /// Populated at spec design time (Q8 from §4.6).
  final List<String> expectedPhenomena;

  /// Reference benchmark review info (Q6/Q7 from §4.6).
  final ReferenceReview? referenceReview;

  /// Solver profile reference for computing physical equilibrium.
  final ExperimentSolverProfile? solverProfile;

  const AssemblySpec({
    required this.domain,
    required this.components,
    required this.connections,
    this.metadata,
    this.expectedPhenomena = const [],
    this.referenceReview,
    this.solverProfile,
  });

  /// Convenience getter: experiment objectives (Q6 from §4.6).
  ExperimentObjectives? get objectives => metadata?.objectives;

  /// Convenience getter: experiment procedure steps (Q7 from §4.6).
  List<ProcedureStep> get procedure => metadata?.procedure ?? const [];

  Map<String, dynamic> toJson() => {
    'domain': domain,
    if (metadata != null) 'metadata': metadata!.toJson(),
    if (expectedPhenomena.isNotEmpty) 'expectedPhenomena': expectedPhenomena,
    if (referenceReview != null) 'referenceReview': referenceReview!.toJson(),
    if (solverProfile != null) 'solverProfile': solverProfile!.toJson(),
    'components': components.map((c) => c.toJson()).toList(),
    'connections': connections.map((c) => c.toJson()).toList(),
  };

  factory AssemblySpec.fromJson(Map<String, dynamic> json) => AssemblySpec(
    domain: json['domain'] as String,
    metadata: json['metadata'] != null
        ? SpecMetadata.fromJson(
            Map<String, dynamic>.from(json['metadata'] as Map),
          )
        : null,
    expectedPhenomena: (json['expectedPhenomena'] as List? ?? const [])
        .cast<String>(),
    referenceReview: json['referenceReview'] != null
        ? ReferenceReview.fromJson(
            Map<String, dynamic>.from(json['referenceReview'] as Map),
          )
        : null,
    solverProfile: json['solverProfile'] != null
        ? ExperimentSolverProfile.fromJson(
            Map<String, dynamic>.from(json['solverProfile'] as Map),
          )
        : null,
    components: (json['components'] as List)
        .map((e) => ComponentDecl.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    connections: (json['connections'] as List)
        .map(
          (e) => ConnectionDecl.fromJson(Map<String, dynamic>.from(e as Map)),
        )
        .toList(),
  );
}

/// Declarative component declaration.
class ComponentDecl {
  final String id;
  final String kind;
  final Map<String, dynamic> props;
  final ComponentAnchor? anchor;

  const ComponentDecl({
    required this.id,
    required this.kind,
    required this.props,
    this.anchor,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind,
    'props': props,
    if (anchor != null) 'anchor': anchor!.toJson(),
  };

  factory ComponentDecl.fromJson(Map<String, dynamic> json) => ComponentDecl(
    id: json['id'] as String,
    kind: json['kind'] as String,
    props: Map<String, dynamic>.from(json['props'] as Map),
    anchor: json['anchor'] != null
        ? ComponentAnchor.fromJson(
            Map<String, dynamic>.from(json['anchor'] as Map),
          )
        : null,
  );
}

/// Declarative connection declaration.
class ConnectionDecl {
  /// Source port reference in "componentId/portKey" format.
  final String from;

  /// Target port reference in "componentId/portKey" format.
  final String to;

  /// Preferred wiring axis. When set, the layout DRC validates that the
  /// generated wire follows this axis and does not cross unrelated components.
  ///
  /// - "horizontal": wire primarily runs left↔right (series connections)
  /// - "vertical":   wire primarily runs up↔down (parallel branch / return)
  ///
  /// Null means no axis constraint (legacy, DRC still checks collisions).
  final String? axis;

  const ConnectionDecl({required this.from, required this.to, this.axis});

  Map<String, dynamic> toJson() => {
    'from': from,
    'to': to,
    if (axis != null) 'axis': axis,
  };

  factory ConnectionDecl.fromJson(Map<String, dynamic> json) =>
      ConnectionDecl(
        from: json['from'] as String,
        to: json['to'] as String,
        axis: json['axis'] as String?,
      );
}

/// Simple anchor for component position in 2D canvas.
class ComponentAnchor {
  final double x;
  final double y;

  const ComponentAnchor({required this.x, required this.y});

  Map<String, dynamic> toJson() => {'x': x, 'y': y};

  factory ComponentAnchor.fromJson(Map<String, dynamic> json) =>
      ComponentAnchor(
        x: (json['x'] as num).toDouble(),
        y: (json['y'] as num).toDouble(),
      );
}

/// Reference benchmark review info (Q6/Q7 from §4.6).
///
/// Links an experiment to authoritative references in <domain>.json
/// `referenceBenchmarks[]` and records a human-readable review note.
class ReferenceReview {
  /// Benchmark project names referenced from <domain>.json
  /// `referenceBenchmarks[].project`.
  final List<String> benchmarkIds;

  /// Human-readable review note (zh-CN) explaining the reference choice.
  final String reviewNoteZh;

  const ReferenceReview({
    required this.benchmarkIds,
    required this.reviewNoteZh,
  });

  Map<String, dynamic> toJson() => {
    'benchmarkIds': benchmarkIds,
    'reviewNoteZh': reviewNoteZh,
  };

  factory ReferenceReview.fromJson(Map<String, dynamic> json) => ReferenceReview(
    benchmarkIds: (json['benchmarkIds'] as List? ?? const []).cast<String>(),
    reviewNoteZh: json['reviewNoteZh'] as String? ?? '',
  );
}

/// Solver profile reference for computing physical equilibrium.
///
/// Links an experiment to a solver profile in <domain>.json
/// `solverProfiles[]` and allows per-experiment parameter overrides.
class ExperimentSolverProfile {
  /// Solver profile ID referenced from <domain>.json `solverProfiles[].id`.
  final String profileId;

  /// Per-experiment parameter overrides (key = parameter name, value = override).
  final Map<String, double> overrideParams;

  const ExperimentSolverProfile({
    required this.profileId,
    this.overrideParams = const {},
  });

  Map<String, dynamic> toJson() => {
    'profileId': profileId,
    if (overrideParams.isNotEmpty) 'overrideParams': overrideParams,
  };

  factory ExperimentSolverProfile.fromJson(Map<String, dynamic> json) => ExperimentSolverProfile(
    profileId: json['profileId'] as String? ?? '',
    overrideParams: json['overrideParams'] != null
        ? Map<String, double>.from(
            (json['overrideParams'] as Map).map(
              (k, v) => MapEntry(k as String, (v as num).toDouble()),
            ),
          )
        : const {},
  );
}
