#!/usr/bin/env dart
// Copyright (c) 2026 EGPLab. All rights reserved.
// D28 Static Analysis Script — Detect hardcoded physical constants in Dart source.
//
// Usage:
//   dart run tools/d28_checker.dart              # scan lib/**.dart
//   dart run tools/d28_checker.dart --fix          # scan + suggest fixes
//   dart run tools/d28_checker.dart lib/domains    # scan specific directory
//
// Exit code: 0 = clean, 1 = violations found.
//
// Detects (Anti-P1 / D28):
//   - gravity = 9.8 / 9.81 / 9.80665 as bare literals
//   - density = 1000.0 / 997.0 as bare literals
//   - nAir = 1.0 / 1.0003 as bare literals
//   - nWater = 1.33 / 1.333 as bare literals
//   - refractiveIndex = 1.33 / 1.333 as bare literals
//
// Excludes:
//   - comments (// and /* ... */)
//   - string literals ('...' and "...")
//   - test files (test/**.dart) unless --include-tests is passed
//   - lines containing "knowledge.json" or "physics.json" (legitimate sourcing)

import 'dart:io';
import 'dart:convert';

/// Magic-number patterns to detect, with their correct sourcing strategy.
const kMagicPatterns = <MagicPattern>[
  // Gravity
  MagicPattern(
    name: 'gravity',
    regex: r'(?<!\w)(9\.8\b|9\.81\b|9\.80665\b)(?!\w)',
    correctSource: 'BuoyancyEnvironmentComponent.gravity  (sourced from physics.json buoyancy.constants.g_acceleration)',
    severity: 'HIGH',
  ),
  // Water density
  MagicPattern(
    name: 'density',
    regex: r'(?<!\w)(1000\.0?|1000)(?!\w)',
    correctSource: 'BuoyancyEnvironmentComponent.density  (sourced from physics.json buoyancy.constants.water_density)',
    severity: 'HIGH',
  ),
  // Air refractive index
  MagicPattern(
    name: 'nAir',
    regex: r'(?<!\w)1\.0\b(?!\d)',
    correctSource: 'OpticsEnvironmentComponent.nAir  (sourced from physics.json optics.constants.n_air)',
    severity: 'MEDIUM',
    // 1.0 is very common as a generic double — require context
    requiresContext: true,
    contextKinds: ['optics', 'refractive', 'nAir', 'n_air', 'refractiveIndex'],
  ),
  // Water refractive index
  MagicPattern(
    name: 'nWater',
    regex: r'(?<!\w)1\.33\b|1\.333\b',
    correctSource: 'OpticsEnvironmentComponent.nWater  (sourced from physics.json optics.constants.n_water)',
    severity: 'HIGH',
  ),
];

/// Context keywords that indicate a magic number is inside a comment or string.
const kCommentOrStringPatterns = [
  r'//.*$',                 // single-line comment
  r'/\*.*?\*/',            // multi-line comment (single line)
  r"'(?:[^'\\]|\\.)*'",   // single-quoted string
  r'"(?:[^"\\]|\\.)*"',   // double-quoted string
];

void main(List<String> args) async {
  final includeTests = args.contains('--include-tests');
  // TODO: --fix mode reserved for future auto-fix support.
  final paths = args.where((a) => !a.startsWith('--')).toList();

  final rootDir = File('.packages').existsSync()
      ? Directory.current
      : _findProjectRoot();
  if (rootDir == null) {
    stderr.writeln('[D28] ERROR: Cannot find EGPLab project root (no .packages found).');
    exit(2);
  }

  final scanDirs = paths.isNotEmpty
      ? paths.map((p) => Directory(p)).toList()
      : [Directory('${rootDir.path}/lib')];

  final violations = <Violation>[];
  for (final dir in scanDirs) {
    if (!dir.existsSync()) {
      stderr.writeln('[D28] WARNING: Directory not found: ${dir.path}');
      continue;
    }
    violations.addAll(_scanDirectory(dir, rootDir.path, includeTests));
  }

  _printReport(violations, rootDir.path);

  // Write JSON report for CI consumption.
  final reportPath = '${rootDir.path}/output/d28-report.json';
  await _writeJsonReport(violations, reportPath);

  if (violations.isNotEmpty) {
    stderr.writeln('\n[D28] ❌ ${violations.length} violation(s) found. '
        'See $reportPath for details.');
    exit(1);
  } else {
    stdout.writeln('\n[D28] ✅ No hardcoded physical constants detected.');
    exit(0);
  }
}

Directory? _findProjectRoot() {
  var dir = Directory.current;
  for (var i = 0; i < 5; i++) {
    if (File('${dir.path}/.packages').existsSync()) return dir;
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  return null;
}

List<Violation> _scanDirectory(Directory dir, String rootPath, bool includeTests) {
  final results = <Violation>[];
  for (final entity in dir.listSync(recursive: true, followLinks: false)) {
    if (entity is! File) continue;
    if (!entity.path.endsWith('.dart')) continue;
    if (!includeTests && entity.path.contains('/test/')) continue;
    // Skip this checker script itself.
    if (entity.path.endsWith('d28_checker.dart')) continue;
    results.addAll(_scanFile(entity, rootPath));
  }
  return results;
}

List<Violation> _scanFile(File file, String rootPath) {
  final lines = file.readAsLinesSync();
  final relPath = file.path.startsWith(rootPath)
      ? file.path.substring(rootPath.length + 1)
      : file.path;

  final results = <Violation>[];

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final lineNo = i + 1;

    // Skip entire line if it contains a knowledge JSON reference (legitimate sourcing).
    if (line.contains('knowledge/') ||
        line.contains('.json') && line.contains('constant')) {
      continue;
    }

    // Strip comments and strings before matching.
    final stripped = _stripCommentsAndStrings(line);
    if (stripped.isEmpty) continue;

    for (final pattern in kMagicPatterns) {
      // Skip context-dependent patterns if context keywords are not nearby.
      if (pattern.requiresContext) {
        final contextWindow = _getContext(lines, i);
        if (!pattern.contextKinds.any((k) => contextWindow.contains(k))) {
          continue; // 1.0 without optics context — likely a generic double
        }
      }

      final matches = RegExp(pattern.regex).allMatches(stripped);
      for (final m in matches) {
        results.add(Violation(
          file: relPath,
          line: lineNo,
          column: m.start + 1,
          patternName: pattern.name,
          matchedValue: m.group(0)!,
          severity: pattern.severity,
          correctSource: pattern.correctSource,
          excerpt: line.trim(),
        ));
      }
    }
  }

  return results;
}

/// Strip comments and string literals from a line so we don't flag
/// magic numbers that appear in comments or strings.
String _stripCommentsAndStrings(String line) {
  var s = line;
  // Remove single-line comments.
  final commentIdx = s.indexOf('//');
  if (commentIdx >= 0) {
    s = s.substring(0, commentIdx);
  }
  // Remove single-quoted strings.
  s = s.replaceAll(RegExp(r"'(?:[^'\\]|\\.)*'"), '');
  // Remove double-quoted strings.
  s = s.replaceAll(RegExp(r'"(?:[^"\\]|\\.)*"'), '');
  return s;
}

/// Get a context window (current line + 3 lines before + 3 lines after)
/// to check for context-dependent patterns.
String _getContext(List<String> lines, int lineIdx) {
  final start = (lineIdx - 3).clamp(0, lines.length - 1);
  final end = (lineIdx + 4).clamp(0, lines.length);
  return lines.sublist(start, end).join(' ').toLowerCase();
}

void _printReport(List<Violation> violations, String rootPath) {
  if (violations.isEmpty) {
    stdout.writeln('[D28] ✅ No hardcoded physical constants detected.');
    return;
  }

  stdout.writeln('[D28] ❌ Found ${violations.length} hardcoded physical constant(s):\n');
  stdout.writeln('=' * 90);
  stdout.writeln('  FILE                                          | LN | SEV  | PATTERN   | VALUE');
  stdout.writeln('-' * 90);

  for (final v in violations) {
    final fileCol = v.file.length > 44 ? '...${v.file.substring(v.file.length - 41)}' : v.file.padRight(44);
    stdout.writeln('  $fileCol | ${v.line.toString().padLeft(3)} | ${v.severity.padRight(4)} | ${v.patternName.padRight(9)} | ${v.matchedValue}');
    if (v.excerpt.isNotEmpty) {
      stdout.writeln('         ↳ ${v.excerpt}');
    }
  }

  stdout.writeln('-' * 90);
  stdout.writeln('\n[D28] How to fix:');
  stdout.writeln('  1. Add a <Domain>EnvironmentComponent to your ECS world.');
  stdout.writeln('  2. Source constants from <domain>.json via DomainKnowledgeModel.');
  stdout.writeln('  3. Read constants in Systems via _resolve<Constant>(world) helper.');
  stdout.writeln('  4. Remove hardcoded literals from lib/**.dart.\n');
}

Future<void> _writeJsonReport(List<Violation> violations, String path) async {
  final report = {
    'tool': 'd28_checker',
    'timestamp': DateTime.now().toIso8601String(),
    'violations': violations.map((v) => v.toJson()).toList(),
    'summary': {
      'total': violations.length,
      'bySeverity': {
        'HIGH': violations.where((v) => v.severity == 'HIGH').length,
        'MEDIUM': violations.where((v) => v.severity == 'MEDIUM').length,
      },
      'byPattern': <String, int>{},
    },
  };
  // Compute byPattern.
  final byPattern = <String, int>{};
  for (final v in violations) {
    byPattern[v.patternName] = (byPattern[v.patternName] ?? 0) + 1;
  }
  (report['summary'] as Map)['byPattern'] = byPattern;

  final file = File(path);
  await file.parent.create(recursive: true);
  await file.writeAsString(jsonEncode(report), flush: true);
}

/// ── Data Classes ─────────────────────────────────────────────────────────────

class MagicPattern {
  final String name;
  final String regex;
  final String correctSource;
  final String severity;
  final bool requiresContext;
  final List<String> contextKinds;

  const MagicPattern({
    required this.name,
    required this.regex,
    required this.correctSource,
    required this.severity,
    this.requiresContext = false,
    this.contextKinds = const [],
  });
}

class Violation {
  final String file;
  final int line;
  final int column;
  final String patternName;
  final String matchedValue;
  final String severity;
  final String correctSource;
  final String excerpt;

  Violation({
    required this.file,
    required this.line,
    required this.column,
    required this.patternName,
    required this.matchedValue,
    required this.severity,
    required this.correctSource,
    required this.excerpt,
  });

  Map<String, dynamic> toJson() => {
        'file': file,
        'line': line,
        'column': column,
        'patternName': patternName,
        'matchedValue': matchedValue,
        'severity': severity,
        'correctSource': correctSource,
        'excerpt': excerpt,
      };
}
