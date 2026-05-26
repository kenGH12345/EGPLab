// Phase 3 validation helper — runs `flutter test test/phase3_validator_test.dart`.
//
// This file is a convenience wrapper. The real validation lives in:
//   test/phase3_validator_test.dart
//
// Usage (from project root):
//   dart run tools/validate_phase3.dart
//   -- or --
//   flutter test test/phase3_validator_test.dart

import 'dart:io';

void main() async {
  stdout.writeln('Running Phase 3 validation tests...');
  stdout.writeln('');

  final result = await Process.run(
    'flutter',
    ['test', 'test/phase3_validator_test.dart', '--no-pub'],
    workingDirectory: '.',
    runInShell: true,
  );

  // ignore: avoid_print
  stdout.write(result.stdout);
  // ignore: avoid_print
  stderr.write(result.stderr);

  exit(result.exitCode);
}
