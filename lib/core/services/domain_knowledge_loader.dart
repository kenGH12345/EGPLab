library;

import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;

import 'domain_knowledge_model.dart';

/// Loads domain knowledge JSON files from `assets/knowledge/`.
///
/// A JSON file may be either:
/// - A **bare domain object** with top-level keys like `domain`, `version`,
///   `formulas`, etc., OR
/// - A **multi-domain wrapper** with a top-level `domains` map keyed by
///   domain name (e.g. `physics.json` bundles buoyancy, optics_reflection,
///   lever, circuit_series under one roof).
///
/// The loader caches results per app lifecycle so repeated calls are cheap.
class DomainKnowledgeLoader {
  static final Map<String, DomainKnowledgeModel> _cache = {};

  /// Load knowledge for a single [domain] (e.g. 'buoyancy').
  ///
  /// First checks the in-memory cache. On cache miss, scans known asset
  /// files for the domain. Currently only `physics.json` is supported as
  /// a multi-domain source.
  static Future<DomainKnowledgeModel> load(String domain) async {
    if (_cache.containsKey(domain)) return _cache[domain]!;

    // Try the multi-domain physics file first.
    await _loadFile('physics');

    if (_cache.containsKey(domain)) return _cache[domain]!;

    // Fall back to a dedicated `<domain>.json` file.
    await _loadFile(domain);

    if (_cache.containsKey(domain)) return _cache[domain]!;

    throw StateError(
      'Domain "$domain" not found in any knowledge file. Cached domains: '
      '${_cache.keys.join(', ')}',
    );
  }

  /// Load all domains bundled in `assets/knowledge/<fileName>.json`.
  ///
  /// - If the file has a top-level `domains` map, every entry is parsed
  ///   and cached under its key.
  /// - If the file is a bare domain object, it is cached under [fileName].
  static Future<void> loadAllFromFile(String fileName) async {
    if (_loadedFiles.contains(fileName)) return;
    await _loadFile(fileName);
  }

  /// All domain names currently in cache.
  static Iterable<String> get loadedDomains => _cache.keys;

  /// Reset cache (useful for tests).
  static void clearCache() {
    _cache.clear();
    _loadedFiles.clear();
  }

  /// Whether a knowledge model exists for [domain].
  static bool hasKnowledge(String domain) => _cache.containsKey(domain);

  // ── internals ──

  /// Tracks which asset files have already been read, to avoid re-parsing.
  static final Set<String> _loadedFiles = {};

  static Future<void> _loadFile(String fileName) async {
    if (_loadedFiles.contains(fileName)) return;

    final path = 'assets/knowledge/$fileName.json';
    final raw = await rootBundle.loadString(path);
    final json = jsonDecode(raw) as Map<String, dynamic>;

    // Extract cross-domain anti-patterns (§3.6) before splitting into sub-domains.
    final crossDomainAntiPatterns = (json['crossDomainAntiPatterns'] as List? ?? [])
        .map((e) => AntiPattern.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();

    if (json.containsKey('domains')) {
      final domains = json['domains'] as Map<String, dynamic>;
      for (final entry in domains.entries) {
        final domainKey = entry.key;
        final domainJson =
            Map<String, dynamic>.from(entry.value);
        domainJson['domain'] ??= domainKey;
        final model = DomainKnowledgeModel.fromJson(domainJson);
        // Merge cross-domain anti-patterns into each sub-domain's list (§3.6).
        if (crossDomainAntiPatterns.isNotEmpty) {
          _cache[domainKey] = DomainKnowledgeModel(
            domain: model.domain,
            version: model.version,
            formulas: model.formulas,
            constants: model.constants,
            parameters: model.parameters,
            gates: model.gates,
            antiPatterns: [...model.antiPatterns, ...crossDomainAntiPatterns],
            verifiedSources: model.verifiedSources,
            limitations: model.limitations,
            canvasConfig: model.canvasConfig,
            conceptualAids: model.conceptualAids,
            aidsAbsenceNote: model.aidsAbsenceNote,
            referenceBenchmarks: model.referenceBenchmarks,
            phenomena: model.phenomena,
            invariants: model.invariants,
            solverProfiles: model.solverProfiles,
          );
        } else {
          _cache[domainKey] = model;
        }
      }
    } else {
      final domainJson = json;
      domainJson['domain'] ??= fileName;
      final model = DomainKnowledgeModel.fromJson(domainJson);
      if (crossDomainAntiPatterns.isNotEmpty) {
        _cache[fileName] = DomainKnowledgeModel(
          domain: model.domain,
          version: model.version,
          formulas: model.formulas,
          constants: model.constants,
          parameters: model.parameters,
          gates: model.gates,
          antiPatterns: [...model.antiPatterns, ...crossDomainAntiPatterns],
          verifiedSources: model.verifiedSources,
          limitations: model.limitations,
          canvasConfig: model.canvasConfig,
          conceptualAids: model.conceptualAids,
          aidsAbsenceNote: model.aidsAbsenceNote,
          referenceBenchmarks: model.referenceBenchmarks,
          phenomena: model.phenomena,
          invariants: model.invariants,
          solverProfiles: model.solverProfiles,
        );
      } else {
        _cache[fileName] = model;
      }
    }

    _loadedFiles.add(fileName);
  }
}
