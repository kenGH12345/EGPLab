// Startup-time schema validator for conceptualAids declarations.
//
// Architecture-principles.md §4.5.7 mandates that every domain in
// physics.json declares either a populated `conceptualAids[]` (all five
// required fields + valid category + derivedFrom referencing existing
// components) OR an empty `conceptualAids: []` accompanied by a textbook-
// evidenced `_aidsNote` exit declaration.
//
// This boot-time validator is the §4.5.7.6 fail-fast guard: detect schema
// drift the moment the app starts, BEFORE any experiment is rendered, so
// reviewers can never ship a release that silently violates the principle.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'domain_knowledge_loader.dart';
import 'domain_knowledge_model.dart';

/// Severity of a single boot-validation finding.
enum BootViolationSeverity { critical, high, info }

/// One finding produced by [KnowledgeBootValidator].
class BootViolation {
  final String domain;
  final String code;
  final BootViolationSeverity severity;
  final String messageEn;
  final String messageZh;

  const BootViolation({
    required this.domain,
    required this.code,
    required this.severity,
    required this.messageEn,
    required this.messageZh,
  });

  @override
  String toString() =>
      '[${severity.name.toUpperCase()}] $domain · $code · $messageZh';
}

/// Aggregated report from a single boot validation pass.
class BootValidationReport {
  final List<BootViolation> violations;

  const BootValidationReport(this.violations);

  bool get isClean => violations.isEmpty;

  Iterable<BootViolation> get critical =>
      violations.where((v) => v.severity == BootViolationSeverity.critical);

  Iterable<BootViolation> get high =>
      violations.where((v) => v.severity == BootViolationSeverity.high);

  String render() {
    if (isClean) return '[KnowledgeBootValidator] ✅ all conceptualAids schemas pass';
    final buf = StringBuffer()
      ..writeln('[KnowledgeBootValidator] ❌ ${violations.length} violation(s):');
    for (final v in violations) {
      buf.writeln('  $v');
    }
    return buf.toString();
  }
}

/// Validates `conceptualAids` schema across every domain loaded by
/// [DomainKnowledgeLoader]. Run once during app boot AFTER
/// `CommonSenseValidatorRegistry.preloadFromAssets('physics')`.
///
/// In debug mode, any CRITICAL or HIGH violation throws [StateError] so the
/// app fails to start. In release mode, violations are logged via
/// [debugPrint] but startup is allowed to continue (defence in depth: the
/// in-domain spec validator will catch downstream issues).
class KnowledgeBootValidator {
  /// Vague citations rejected by the sourceRef strictness check.
  static const _vagueSourceRefs = <String>{
    '物理教材',
    '一般物理教材',
    'general physics',
    'physics textbook',
    '光学教材',
  };

  /// Validates every domain currently in [DomainKnowledgeLoader] cache.
  /// `physicsAssetPath` is the multi-domain JSON used to recover
  /// `components[].kind` sets required for derivedFrom validation.
  static Future<BootValidationReport> validateAll({
    String physicsAssetPath = 'assets/knowledge/physics.json',
  }) async {
    final componentKinds = await _loadComponentKindsByDomain(physicsAssetPath);
    final violations = <BootViolation>[];

    for (final domainName in DomainKnowledgeLoader.loadedDomains) {
      final knowledge = await DomainKnowledgeLoader.load(domainName);
      final kinds = componentKinds[domainName] ?? const <String>{};
      _validateDomain(domainName, knowledge, kinds, violations);
    }

    return BootValidationReport(List.unmodifiable(violations));
  }

  /// Convenience: validate then enforce. In debug, throws on any
  /// CRITICAL/HIGH violation; in release, logs and returns the report.
  static Future<BootValidationReport> validateAllAndEnforce({
    String physicsAssetPath = 'assets/knowledge/physics.json',
  }) async {
    final report = await validateAll(physicsAssetPath: physicsAssetPath);
    if (report.isClean) {
      debugPrint(report.render());
      return report;
    }
    debugPrint(report.render());
    final blocking =
        report.critical.isNotEmpty || report.high.isNotEmpty;
    if (blocking && kDebugMode) {
      throw StateError(
        'KnowledgeBootValidator detected ${report.critical.length} CRITICAL '
        'and ${report.high.length} HIGH violation(s) on startup. See log '
        'above. Architecture-principles.md §4.5.7 requires schema integrity.',
      );
    }
    return report;
  }

  // ── per-domain validation ──────────────────────────────────────────

  static void _validateDomain(
    String domainName,
    DomainKnowledgeModel knowledge,
    Set<String> componentKinds,
    List<BootViolation> out,
  ) {
    final aids = knowledge.conceptualAids;

    // Rule 1 (§4.5.7.5): empty aids list MUST carry a non-empty exit note.
    if (aids.isEmpty) {
      final note = knowledge.aidsAbsenceNote;
      if (note == null || note.trim().isEmpty) {
        out.add(BootViolation(
          domain: domainName,
          code: 'AID-EXIT-MISSING',
          severity: BootViolationSeverity.critical,
          messageEn:
              'Domain has empty conceptualAids[] but no _aidsNote exit '
              'declaration. Anti-pattern §4.6.6 \u201cSkipping Q1.B\u201d.',
          messageZh:
              '域 conceptualAids 为空但缺少 _aidsNote 退出声明，违反 §4.6.6'
              ' 反模式「跳过 Q1.B」。',
        ));
      }
      return;
    }

    // Rule 2 (§4.5.7.4): each aid must have all 5 required fields populated.
    final seenKinds = <String>{};
    for (final aid in aids) {
      _validateAidFields(domainName, aid, seenKinds, componentKinds, out);
    }

    // ── Phase 2: referenceBenchmarks & invariants validation (§4.6) ──

    // Rule 3 (§4.6): referenceBenchmarks[] validation.
    _validateReferenceBenchmarks(domainName, knowledge, out);

    // Rule 4 (§4.6): invariants[] validation.
    _validateInvariants(domainName, knowledge, out);
  }

  // ── Phase 2: referenceBenchmarks validation (§4.6) ──

  static void _validateReferenceBenchmarks(
    String domainName,
    DomainKnowledgeModel knowledge,
    List<BootViolation> out,
  ) {
    final benchmarks = knowledge.referenceBenchmarks;

    // Rule 3a: each benchmark must have non-empty project and feature.
    for (final bm in benchmarks) {
      if (bm.project.trim().isEmpty) {
        out.add(_high(
          domain: domainName,
          code: 'REFBENCH-PROJECT-EMPTY',
          en: 'ReferenceBenchmark has empty project.',
          zh: '参考基准项目名称为空。',
        ));
      }
      if (bm.feature.trim().isEmpty) {
        out.add(_high(
          domain: domainName,
          code: 'REFBENCH-FEATURE-EMPTY',
          en: 'ReferenceBenchmark has empty feature.',
          zh: '参考基准特性描述为空。',
        ));
      }
      // Rule 3b: knowledgePoints must be non-empty.
      if (bm.knowledgePoints.isEmpty) {
        out.add(_high(
          domain: domainName,
          code: 'REFBENCH-KEYPOINTS-EMPTY',
          en: 'ReferenceBenchmark "${bm.project}" has empty knowledgePoints.',
          zh: '参考基准 "${bm.project}" 对应知识点为空。',
        ));
      }
    }
  }

  // ── Phase 2: invariants validation (§4.6) ──

  static void _validateInvariants(
    String domainName,
    DomainKnowledgeModel knowledge,
    List<BootViolation> out,
  ) {
    final invariants = knowledge.invariants;

    // Rule 4a: each invariant must have non-empty id, description, and expression.
    for (final inv in invariants) {
      if (inv.id.trim().isEmpty) {
        out.add(_critical(
          domain: domainName,
          code: 'INV-ID-EMPTY',
          en: 'Invariant has empty id.',
          zh: '不变量 id 为空。',
        ));
      }
      if (inv.description.trim().isEmpty) {
        out.add(_high(
          domain: domainName,
          code: 'INV-DESC-EMPTY',
          en: 'Invariant "${inv.id}" has empty description.',
          zh: '不变量 "${inv.id}" 描述为空。',
        ));
      }
      if (inv.expression.trim().isEmpty) {
        out.add(_critical(
          domain: domainName,
          code: 'INV-EXPR-EMPTY',
          en: 'Invariant "${inv.id}" has empty expression.',
          zh: '不变量 "${inv.id}" 表达式为空。',
        ));
      }
      // Rule 4b: severity must be one of CRITICAL/HIGH/INFO.
      final sev = inv.severity.toUpperCase();
      if (sev != 'CRITICAL' && sev != 'HIGH' && sev != 'INFO') {
        out.add(_high(
          domain: domainName,
          code: 'INV-SEVERITY-INVALID',
          en: 'Invariant "${inv.id}" severity "$sev" not in [CRITICAL, HIGH, INFO].',
          zh: '不变量 "${inv.id}" 严重级别 "$sev" 不在 [CRITICAL, HIGH, INFO] 中。',
        ));
      }
    }
  }

  static void _validateAidFields(
    String domainName,
    ConceptualAid aid,
    Set<String> seenKinds,
    Set<String> componentKinds,
    List<BootViolation> out,
  ) {
    final kind = aid.kind;

    // 2a. kind: non-empty + globally unique within the domain.
    if (kind.isEmpty) {
      out.add(_critical(
        domain: domainName,
        code: 'AID-KIND-EMPTY',
        en: 'Conceptual aid has empty kind.',
        zh: '辅助概念元件 kind 为空。',
      ));
      return;
    }
    if (!seenKinds.add(kind)) {
      out.add(_critical(
        domain: domainName,
        code: 'AID-KIND-DUPLICATE',
        en: 'Duplicate aid kind "$kind" within domain $domainName.',
        zh: '域 $domainName 内 aid kind "$kind" 重复。',
      ));
    }

    // 2b. labelZh: non-empty.
    if (aid.labelZh.trim().isEmpty) {
      out.add(_critical(
        domain: domainName,
        code: 'AID-LABEL-EMPTY',
        en: 'Aid "$kind" has empty labelZh.',
        zh: 'aid "$kind" labelZh 为空。',
      ));
    }

    // 2c. category: enum already enforced at fromJson; defensive recheck.
    if (!ConceptualAidCategory.values.contains(aid.category)) {
      out.add(_critical(
        domain: domainName,
        code: 'AID-CATEGORY-INVALID',
        en: 'Aid "$kind" has invalid category.',
        zh: 'aid "$kind" 的 category 非法。',
      ));
    }

    // 2d. derivedFrom: non-empty + every referenced kind exists in domain
    //     components. Empty componentKinds set means we couldn't recover the
    //     raw JSON, so we downgrade this check to a warning.
    if (aid.derivedFrom.isEmpty) {
      out.add(_critical(
        domain: domainName,
        code: 'AID-DERIVEDFROM-EMPTY',
        en: 'Aid "$kind" has empty derivedFrom.',
        zh: 'aid "$kind" derivedFrom 为空。',
      ));
    } else if (componentKinds.isNotEmpty) {
      for (final ref in aid.derivedFrom) {
        if (!componentKinds.contains(ref)) {
          out.add(_high(
            domain: domainName,
            code: 'AID-DERIVEDFROM-UNKNOWN',
            en: 'Aid "$kind" derivedFrom "$ref" not found in '
                'components[].kind. Available: ${componentKinds.join(", ")}.',
            zh: 'aid "$kind" derivedFrom "$ref" 不在 components[].kind '
                '集合中。可选：${componentKinds.join("、")}。',
          ));
        }
      }
    }

    // 2e. sourceRef: non-empty + not vague.
    final src = aid.sourceRef.trim();
    if (src.isEmpty) {
      out.add(_critical(
        domain: domainName,
        code: 'AID-SOURCEREF-EMPTY',
        en: 'Aid "$kind" has empty sourceRef.',
        zh: 'aid "$kind" sourceRef 为空。',
      ));
    } else {
      final lower = src.toLowerCase();
      for (final vague in _vagueSourceRefs) {
        if (lower.contains(vague.toLowerCase())) {
          out.add(_high(
            domain: domainName,
            code: 'AID-SOURCEREF-VAGUE',
            en: 'Aid "$kind" sourceRef "$src" is too vague. '
                'Use publisher+grade+chapter+figure (e.g. 人教版八年级上册 §4.2 图 4.2-3).',
            zh: 'aid "$kind" sourceRef "$src" 表述模糊。请使用'
                '出版社+年级+章节+图号格式（如：人教版八年级上册 §4.2 图 4.2-3）。',
          ));
          break;
        }
      }
    }
  }

  // ── helpers ────────────────────────────────────────────────────────

  static BootViolation _critical({
    required String domain,
    required String code,
    required String en,
    required String zh,
  }) =>
      BootViolation(
        domain: domain,
        code: code,
        severity: BootViolationSeverity.critical,
        messageEn: en,
        messageZh: zh,
      );

  static BootViolation _high({
    required String domain,
    required String code,
    required String en,
    required String zh,
  }) =>
      BootViolation(
        domain: domain,
        code: code,
        severity: BootViolationSeverity.high,
        messageEn: en,
        messageZh: zh,
      );

  /// Recovers `components[].kind` set per domain from the multi-domain
  /// physics JSON. Used to validate `conceptualAids[].derivedFrom`.
  static Future<Map<String, Set<String>>> _loadComponentKindsByDomain(
    String assetPath,
  ) async {
    try {
      final raw = await rootBundle.loadString(assetPath);
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final result = <String, Set<String>>{};
      final domains = json['domains'];
      if (domains is Map<String, dynamic>) {
        for (final entry in domains.entries) {
          final domainKey = entry.key;
          final domainJson = entry.value;
          if (domainJson is Map<String, dynamic>) {
            final comps = domainJson['components'];
            if (comps is List) {
              result[domainKey] = comps
                  .whereType<Map>()
                  .map((c) => c['kind']?.toString() ?? '')
                  .where((k) => k.isNotEmpty)
                  .toSet();
            }
          }
        }
      }
      return result;
    } catch (e) {
      debugPrint(
        '[KnowledgeBootValidator] could not load $assetPath for derivedFrom '
        'validation: $e — derivedFrom checks will be skipped.',
      );
      return const {};
    }
  }
}
