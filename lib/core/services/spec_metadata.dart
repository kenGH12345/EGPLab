/// SpecMetadata —— AssemblySpec 的可选元信息，用于 UI 列表展示与 AI 反馈。
///
/// 全部字段可选（向后兼容旧 spec），紧凑 toJson（不输出 null/空值）。
library;

import '../validation/text.dart';

/// Three-dimensional experiment objectives (Q6 data from §4.6).
class ExperimentObjectives {
  /// Knowledge objectives (知识目标): what students should understand.
  final List<String> knowledge;

  /// Ability objectives (能力目标): what students should be able to do.
  final List<String> ability;

  /// Literacy objectives (素养目标): scientific thinking and values.
  final List<String> literacy;

  const ExperimentObjectives({
    this.knowledge = const [],
    this.ability = const [],
    this.literacy = const [],
  });

  Map<String, dynamic> toJson() => {
    if (knowledge.isNotEmpty) 'knowledge': knowledge,
    if (ability.isNotEmpty) 'ability': ability,
    if (literacy.isNotEmpty) 'literacy': literacy,
  };

  factory ExperimentObjectives.fromJson(Map<String, dynamic> json) =>
      ExperimentObjectives(
        knowledge: (json['knowledge'] as List?)?.cast<String>() ?? const [],
        ability: (json['ability'] as List?)?.cast<String>() ?? const [],
        literacy: (json['literacy'] as List?)?.cast<String>() ?? const [],
      );
}

/// Single step in the experiment procedure (Q7 data from §4.6).
class ProcedureStep {
  /// Canonical phase: intro / hypothesis / explore / verify / conclude.
  final String phase;

  /// Short step title.
  final String title;

  /// Detailed instruction for this step.
  final String? description;

  /// Formula names from physics.json referenced by this step.
  final List<String> relatedFormulas;

  /// Component kinds from physics.json referenced by this step.
  final List<String> relatedComponents;

  /// Which objectives this step serves (e.g., "knowledge[0]").
  final List<String> objectivesServed;

  const ProcedureStep({
    required this.phase,
    required this.title,
    this.description,
    this.relatedFormulas = const [],
    this.relatedComponents = const [],
    this.objectivesServed = const [],
  });

  Map<String, dynamic> toJson() => {
    'phase': phase,
    'title': title,
    if (description != null) 'description': description,
    if (relatedFormulas.isNotEmpty) 'relatedFormulas': relatedFormulas,
    if (relatedComponents.isNotEmpty) 'relatedComponents': relatedComponents,
    if (objectivesServed.isNotEmpty) 'objectivesServed': objectivesServed,
  };

  factory ProcedureStep.fromJson(Map<String, dynamic> json) => ProcedureStep(
    phase: json['phase'] as String,
    title: json['title'] as String,
    description: json['description'] as String?,
    relatedFormulas:
        (json['relatedFormulas'] as List?)?.cast<String>() ?? const [],
    relatedComponents:
        (json['relatedComponents'] as List?)?.cast<String>() ?? const [],
    objectivesServed:
        (json['objectivesServed'] as List?)?.cast<String>() ?? const [],
  );
}

class SpecMetadata {
  /// 实验名称，例如 "串联灯泡入门"。
  final String? title;

  /// 一句话描述实验目的。
  final String? description;

  /// 难度标签：beginner / intermediate / advanced（自由字符串，UI 自行解释）。
  final String? difficulty;

  /// 自由 tag 列表（年级、章节、技能点等）。
  final List<String> tags;

  /// Experiment objectives (Q6): knowledge, ability, literacy dimensions.
  final ExperimentObjectives? objectives;

  /// Experiment procedure (Q7): ordered steps with phase/title/refs.
  final List<ProcedureStep> procedure;

  /// Structured experiment text for scientific verification (Q6-Q10).
  final ExperimentText? experimentText;

  const SpecMetadata({
    this.title,
    this.description,
    this.difficulty,
    this.tags = const [],
    this.objectives,
    this.procedure = const [],
    this.experimentText,
  });

  Map<String, dynamic> toJson() => {
    if (title != null) 'title': title,
    if (description != null) 'description': description,
    if (difficulty != null) 'difficulty': difficulty,
    if (tags.isNotEmpty) 'tags': tags,
    if (objectives != null) 'objectives': objectives!.toJson(),
    if (procedure.isNotEmpty) 'procedure': procedure.map((s) => s.toJson()).toList(),
    if (experimentText != null) 'experimentText': experimentText!.toJson(),
  };

  factory SpecMetadata.fromJson(Map<String, dynamic> json) => SpecMetadata(
    title: json['title'] as String?,
    description: json['description'] as String?,
    difficulty: json['difficulty'] as String?,
    tags: (json['tags'] as List?)?.cast<String>() ?? const [],
    objectives: json['objectives'] != null
        ? ExperimentObjectives.fromJson(
            Map<String, dynamic>.from(json['objectives'] as Map),
          )
        : null,
    procedure: (json['procedure'] as List?)
            ?.map(
              (e) => ProcedureStep.fromJson(
                Map<String, dynamic>.from(e as Map),
              ),
            )
            .toList() ??
        const [],
    experimentText: json['experimentText'] != null
        ? ExperimentText.fromJson(
            Map<String, dynamic>.from(json['experimentText'] as Map),
          )
        : null,
  );

  /// 显示用 fallback：title 缺失时回退到 [defaultTitle]。
  String displayTitle({required String fallback}) => title ?? fallback;
}

/// Extension to integrate ExperimentText with SpecMetadata.
extension SpecMetadataWithText on SpecMetadata {
  /// Returns the structured experiment text if present, null otherwise.
  ExperimentText? get experimentText => this.experimentText;
}
