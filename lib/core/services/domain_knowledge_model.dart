library;

import '../canvas/canvas_render_config.dart';
import '../validation/material_property_registry.dart';

/// Pure-data knowledge rule for a single physical/chemical/biological domain.
///
/// Loaded from `assets/knowledge/<domain>.json` at runtime so that new
/// science domains can be added without recompiling Dart code.
class DomainKnowledgeModel {
  final String domain;
  final String version;
  final List<FormulaRule> formulas;
  final List<ConstantRule> constants;
  final List<ParameterRule> parameters;
  final List<CommonSenseGate> gates;
  final List<AntiPattern> antiPatterns;
  final List<String> verifiedSources;
  final List<String> limitations;
  final CanvasRenderConfig? canvasConfig;

  /// Conceptual aid components recognised by the domain (architecture-principles
  /// §4.5.7). Examples: normal_line, gravity_arrow, force_arrow, lever-arm dashed.
  /// Empty list + populated [aidsAbsenceNote] means an explicit Q1.B exit
  /// declaration (introductory-level experiment that genuinely needs no aid).
  final List<ConceptualAid> conceptualAids;

  /// Textbook-evidenced reason recorded when [conceptualAids] is empty by
  /// design (Q1.B exit declaration). Required when [conceptualAids] is empty,
  /// otherwise null. Maps to physics.json `_aidsNote`.
  final String? aidsAbsenceNote;

  /// Reference benchmarks from industry/open-source projects.
  /// Maps to physics.json `referenceBenchmarks[]`.
  final List<ReferenceBenchmark> referenceBenchmarks;

  /// Structured phenomena declarations (what to expect when conditions are met).
  /// Maps to physics.json `phenomena[]` (extended structure).
  final List<Phenomenon> phenomena;

  /// Physical invariants that must hold true in any simulation.
  /// Maps to physics.json `invariants[]`.
  final List<Invariant> invariants;

  /// Solver profiles for computing physical equilibrium states.
  /// Maps to physics.json `solverProfiles[]`.
  final List<SolverProfile> solverProfiles;
  final List<MaterialProperty> materialProperties;

  const DomainKnowledgeModel({
    required this.domain,
    required this.version,
    this.formulas = const [],
    this.constants = const [],
    this.parameters = const [],
    this.gates = const [],
    this.antiPatterns = const [],
    this.verifiedSources = const [],
    this.limitations = const [],
    this.canvasConfig,
    this.conceptualAids = const [],
    this.aidsAbsenceNote,
    this.referenceBenchmarks = const [],
    this.phenomena = const [],
    this.invariants = const [],
    this.solverProfiles = const [],
    this.materialProperties = const [],
  });

  factory DomainKnowledgeModel.fromJson(Map<String, dynamic> json) =>
      DomainKnowledgeModel(
        domain: json['domain'] as String? ?? '',
        version: json['version'] as String? ?? json['schemaVersion'] as String? ?? '1.0.0',
        formulas: (json['formulas'] as List? ?? [])
            .map((e) => FormulaRule.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        constants: (json['constants'] as List? ?? [])
            .map((e) => ConstantRule.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        parameters: (json['parameters'] as List? ?? [])
            .map((e) => ParameterRule.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        gates: (json['gates'] as List? ?? [])
            .map((e) => CommonSenseGate.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        antiPatterns: (json['antiPatterns'] as List? ?? [])
            .map((e) => AntiPattern.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        verifiedSources: (json['verifiedSources'] as List? ?? []).cast<String>(),
        limitations: (json['limitations'] as List? ?? []).cast<String>(),
        canvasConfig: json['canvasConfig'] != null
            ? CanvasRenderConfig.fromJson(
                Map<String, dynamic>.from(json['canvasConfig'] as Map))
            : null,
        conceptualAids: (json['conceptualAids'] as List? ?? const [])
            .map((e) => ConceptualAid.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        aidsAbsenceNote: json['_aidsNote'] as String?,
        referenceBenchmarks: (json['referenceBenchmarks'] as List? ?? const [])
            .map((e) => ReferenceBenchmark.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        phenomena: (json['phenomena'] as List? ?? const [])
            .map((e) => Phenomenon.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        invariants: (json['invariants'] as List? ?? const [])
            .map((e) => Invariant.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        solverProfiles: (json['solverProfiles'] as List? ?? const [])
            .map((e) => SolverProfile.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        materialProperties: (json['materialProperties'] as List? ?? const [])
            .map((e) => MaterialProperty.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );

  Map<String, dynamic> toJson() => {
    'domain': domain,
    'version': version,
    'formulas': formulas.map((f) => f.toJson()).toList(),
    'constants': constants.map((c) => c.toJson()).toList(),
    'parameters': parameters.map((p) => p.toJson()).toList(),
    'gates': gates.map((g) => g.toJson()).toList(),
    'antiPatterns': antiPatterns.map((a) => a.toJson()).toList(),
    'verifiedSources': verifiedSources,
    'limitations': limitations,
    if (canvasConfig != null) 'canvasConfig': canvasConfig!.toJson(),
    if (conceptualAids.isNotEmpty)
      'conceptualAids': conceptualAids.map((a) => a.toJson()).toList(),
    if (aidsAbsenceNote != null) '_aidsNote': aidsAbsenceNote,
    if (referenceBenchmarks.isNotEmpty)
      'referenceBenchmarks': referenceBenchmarks.map((r) => r.toJson()).toList(),
    if (phenomena.isNotEmpty)
      'phenomena': phenomena.map((p) => p.toJson()).toList(),
    if (invariants.isNotEmpty)
      'invariants': invariants.map((i) => i.toJson()).toList(),
    if (solverProfiles.isNotEmpty)
      'solverProfiles': solverProfiles.map((s) => s.toJson()).toList(),
    if (materialProperties.isNotEmpty)
      'materialProperties': materialProperties.map((m) => m.toJson()).toList(),
  };
}

class FormulaRule {
  final String name;
  final String expression;
  final List<SymbolDef> symbols;
  final String source;
  final String? sourceUrl;
  final String description;

  const FormulaRule({
    required this.name,
    required this.expression,
    this.symbols = const [],
    this.source = '',
    this.sourceUrl,
    this.description = '',
  });

  factory FormulaRule.fromJson(Map<String, dynamic> json) => FormulaRule(
    name: json['name'] as String,
    expression: json['expression'] as String,
    symbols: (json['symbols'] as List? ?? [])
        .map((e) => SymbolDef.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    source: json['source'] as String? ?? '',
    sourceUrl: json['sourceUrl'] as String?,
    description: json['description'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'expression': expression,
    'symbols': symbols.map((s) => s.toJson()).toList(),
    'source': source,
    if (sourceUrl != null) 'sourceUrl': sourceUrl,
    'description': description,
  };
}

class SymbolDef {
  final String symbol;
  final String meaning;
  final String unit;

  const SymbolDef({
    required this.symbol,
    required this.meaning,
    required this.unit,
  });

  factory SymbolDef.fromJson(Map<String, dynamic> json) => SymbolDef(
    symbol: json['symbol'] as String,
    meaning: json['meaning'] as String,
    unit: json['unit'] as String,
  );

  Map<String, dynamic> toJson() => {
    'symbol': symbol,
    'meaning': meaning,
    'unit': unit,
  };
}

class ConstantRule {
  final String name;
  final double value;
  final String unit;
  final double min;
  final double max;
  final String source;

  const ConstantRule({
    required this.name,
    required this.value,
    required this.unit,
    required this.min,
    required this.max,
    this.source = '',
  });

  factory ConstantRule.fromJson(Map<String, dynamic> json) => ConstantRule(
    name: json['name'] as String,
    value: (json['value'] as num).toDouble(),
    unit: json['unit'] as String,
    min: (json['min'] as num).toDouble(),
    max: (json['max'] as num).toDouble(),
    source: json['source'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'value': value,
    'unit': unit,
    'min': min,
    'max': max,
    'source': source,
  };
}

class ParameterRule {
  final String name;
  final String unit;
  final double min;
  final double max;
  final String description;
  final List<String> constraints;

  const ParameterRule({
    required this.name,
    required this.unit,
    required this.min,
    required this.max,
    this.description = '',
    this.constraints = const [],
  });

  factory ParameterRule.fromJson(Map<String, dynamic> json) => ParameterRule(
    name: json['name'] as String,
    unit: json['unit'] as String,
    min: (json['min'] as num).toDouble(),
    max: (json['max'] as num).toDouble(),
    description: json['description'] as String? ?? '',
    constraints: (json['constraints'] as List? ?? []).cast<String>(),
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'unit': unit,
    'min': min,
    'max': max,
    'description': description,
    'constraints': constraints,
  };
}

class CommonSenseGate {
  final String id;
  final String question;
  final String passCriteria;
  final String? checkExpression;
  final String severity;

  const CommonSenseGate({
    required this.id,
    required this.question,
    required this.passCriteria,
    this.checkExpression,
    this.severity = 'MUST',
  });

  factory CommonSenseGate.fromJson(Map<String, dynamic> json) => CommonSenseGate(
    id: json['id'] as String,
    question: json['question'] as String,
    passCriteria: json['passCriteria'] as String,
    checkExpression: json['checkExpression'] as String?,
    severity: json['severity'] as String? ?? 'MUST',
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'question': question,
    'passCriteria': passCriteria,
    if (checkExpression != null) 'checkExpression': checkExpression,
    'severity': severity,
  };
}

class AntiPattern {
  final String id;
  final String description;
  final String correctBehavior;
  final String severity;

  const AntiPattern({
    required this.id,
    required this.description,
    required this.correctBehavior,
    this.severity = 'CRITICAL',
  });

  factory AntiPattern.fromJson(Map<String, dynamic> json) => AntiPattern(
    id: json['id'] as String,
    description: json['description'] as String,
    correctBehavior: json['correctBehavior'] as String,
    severity: json['severity'] as String? ?? 'CRITICAL',
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'description': description,
    'correctBehavior': correctBehavior,
    'severity': severity,
  };
}

/// Conceptual-aid component declared in `assets/knowledge/<domain>.json`
/// `conceptualAids[]`. See architecture-principles.md §4.5.7 for the four-
/// category schema and Q1.B mandatory-search SOP.
///
/// Conceptual aids are non-instrument visual elements that reveal physical
/// laws (normal lines, force arrows, lever-arm dashed lines, angle arcs,
/// field visualisations). They are first-class components for ECS purposes
/// but are sourced from teaching materials rather than from the apparatus
/// itself, hence the separate registration channel.
class ConceptualAid {
  /// snake_case globally unique kind identifier (e.g. `normal_line`,
  /// `gravity_arrow`, `arm_dashed_L1`).
  final String kind;

  /// Chinese display name (e.g. “法线”, “重力箭头 G”).
  final String labelZh;

  /// One of the four sanctioned categories (§4.5.7.3):
  /// `geometric_reference` | `vector_indicator` | `annotation` | `physical_quantity`.
  final ConceptualAidCategory category;

  /// kinds of physical components this aid is anchored to. Validates against
  /// `physics.json` `components[].kind` at startup time. Must be non-empty.
  final List<String> derivedFrom;

  /// Authoritative textbook citation in the form
  /// `人教版<年级> <章节> <图号>`. Vague citations like "物理教材" are rejected
  /// by [KnowledgeBootValidator].
  final String sourceRef;

  /// Optional render hint (color/stroke/label) consumed by Painters. Pure
  /// schema field — NOT a position or geometry calculation.
  final Map<String, dynamic> renderHint;

  const ConceptualAid({
    required this.kind,
    required this.labelZh,
    required this.category,
    required this.derivedFrom,
    required this.sourceRef,
    this.renderHint = const {},
  });

  factory ConceptualAid.fromJson(Map<String, dynamic> json) => ConceptualAid(
    kind: json['kind'] as String,
    labelZh: json['labelZh'] as String,
    category: ConceptualAidCategory.fromJson(json['category'] as String),
    derivedFrom: (json['derivedFrom'] as List? ?? const []).cast<String>(),
    sourceRef: json['sourceRef'] as String? ?? '',
    renderHint: json['renderHint'] != null
        ? Map<String, dynamic>.from(json['renderHint'] as Map)
        : const {},
  );

  Map<String, dynamic> toJson() => {
    'kind': kind,
    'labelZh': labelZh,
    'category': category.id,
    'derivedFrom': derivedFrom,
    'sourceRef': sourceRef,
    if (renderHint.isNotEmpty) 'renderHint': renderHint,
  };
}

/// Closed enum of the four sanctioned aid categories. Architecture-principles
/// §4.5.7.3 forbids inventing new categories in-domain; extension requires a
/// `/wf` governance task to update both the principle doc and this enum.
enum ConceptualAidCategory {
  /// Coordinate reference (vertical / horizontal / symmetry axis).
  /// Example: water_surface_line, normal_line.
  geometricReference('geometric_reference'),

  /// Direction + magnitude of a physical vector (force, current, field).
  /// Example: gravity_arrow, buoyancy_arrow, force_arrow_F1.
  vectorIndicator('vector_indicator'),

  /// Marks an angle, distance, arm, or labels a key location.
  /// Example: incidence_angle_arc, arm_dashed_L1, fulcrum_marker.
  annotation('annotation'),

  /// Visualises an invisible scalar/vector field via colour/contour/grid.
  /// Example: temperature color-scale, electric potential contour.
  physicalQuantity('physical_quantity');

  final String id;
  const ConceptualAidCategory(this.id);

  static ConceptualAidCategory fromJson(String raw) {
    for (final c in values) {
      if (c.id == raw) return c;
    }
    throw ArgumentError(
      'Unknown ConceptualAidCategory "$raw". Allowed: '
      '${values.map((c) => c.id).join(", ")}. '
      'Inventing new categories in-domain is forbidden by '
      'architecture-principles.md §4.5.7.3 — file a /wf task to extend the enum.',
    );
  }
}

/// Reference benchmark from industry/open-source projects.
/// Maps to physics.json `referenceBenchmarks[]`.
class ReferenceBenchmark {
  final String project;
  final String url;
  final String feature;
  final List<String> knowledgePoints;
  final List<String> borrowablePhenomena;
  final List<String> notToCopy;

  const ReferenceBenchmark({
    required this.project,
    required this.url,
    required this.feature,
    this.knowledgePoints = const [],
    this.borrowablePhenomena = const [],
    this.notToCopy = const [],
  });

  factory ReferenceBenchmark.fromJson(Map<String, dynamic> json) =>
      ReferenceBenchmark(
        project: json['project'] as String? ?? '',
        url: json['url'] as String? ?? '',
        feature: json['feature'] as String? ?? '',
        knowledgePoints: (json['knowledgePoints'] as List? ?? const []).cast<String>(),
        borrowablePhenomena: (json['borrowablePhenomena'] as List? ?? const []).cast<String>(),
        notToCopy: (json['notToCopy'] as List? ?? const []).cast<String>(),
      );

  Map<String, dynamic> toJson() => {
    'project': project,
    'url': url,
    'feature': feature,
    'knowledgePoints': knowledgePoints,
    'borrowablePhenomena': borrowablePhenomena,
    'notToCopy': notToCopy,
  };
}

/// Structured phenomenon declaration (what to expect when conditions are met).
/// Maps to physics.json `phenomena[]` (extended structure).
class Phenomenon {
  final String id;
  final String when;
  final String expectBehavior;
  final String expectBehaviorZh;
  final String expectVisual;
  final String expectVisualZh;
  final String expectTiming;
  final String expectException;
  final String severity;
  final String sourceRef;

  const Phenomenon({
    required this.id,
    required this.when,
    required this.expectBehavior,
    required this.expectBehaviorZh,
    required this.expectVisual,
    required this.expectVisualZh,
    required this.expectTiming,
    required this.expectException,
    required this.severity,
    required this.sourceRef,
  });

  factory Phenomenon.fromJson(Map<String, dynamic> json) => Phenomenon(
    id: json['id'] as String,
    when: json['when'] as String,
    expectBehavior: json['expectBehavior'] as String,
    expectBehaviorZh: json['expectBehaviorZh'] as String,
    expectVisual: json['expectVisual'] as String,
    expectVisualZh: json['expectVisualZh'] as String,
    expectTiming: json['expectTiming'] as String,
    expectException: json['expectException'] as String,
    severity: json['severity'] as String,
    sourceRef: json['sourceRef'] as String,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'when': when,
    'expectBehavior': expectBehavior,
    'expectBehaviorZh': expectBehaviorZh,
    'expectVisual': expectVisual,
    'expectVisualZh': expectVisualZh,
    'expectTiming': expectTiming,
    'expectException': expectException,
    'severity': severity,
    'sourceRef': sourceRef,
  };
}

/// Physical invariant that must hold true in any simulation.
/// Maps to physics.json `invariants[]`.
class Invariant {
  final String id;
  final String description;
  final String descriptionZh;
  final String expression;
  final String severity;

  const Invariant({
    required this.id,
    required this.description,
    required this.descriptionZh,
    required this.expression,
    required this.severity,
  });

  factory Invariant.fromJson(Map<String, dynamic> json) => Invariant(
    id: json['id'] as String,
    description: json['description'] as String,
    descriptionZh: json['descriptionZh'] as String,
    expression: json['expression'] as String,
    severity: json['severity'] as String,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'description': description,
    'descriptionZh': descriptionZh,
    'expression': expression,
    'severity': severity,
  };
}

/// Solver profile for computing physical equilibrium states.
/// Maps to physics.json `solverProfiles[]`.
class SolverProfile {
  final String id;
  final String name;
  final String descriptionZh;
  final String algorithm;
  final List<String> parameters;
  final String convergenceCriteria;

  const SolverProfile({
    required this.id,
    required this.name,
    required this.descriptionZh,
    required this.algorithm,
    this.parameters = const [],
    required this.convergenceCriteria,
  });

  factory SolverProfile.fromJson(Map<String, dynamic> json) => SolverProfile(
    id: json['id'] as String,
    name: json['name'] as String,
    descriptionZh: json['descriptionZh'] as String,
    algorithm: json['algorithm'] as String,
    parameters: (json['parameters'] as List? ?? const []).cast<String>(),
    convergenceCriteria: json['convergenceCriteria'] as String,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'descriptionZh': descriptionZh,
    'algorithm': algorithm,
    'parameters': parameters,
    'convergenceCriteria': convergenceCriteria,
  };
}
