library;

import '../contracts/assembly.dart';
import '../contracts/validation.dart';

/// Per-domain common-sense validator interface.
///
/// Each domain (buoyancy, optics, lever, circuit, chemistry, ...) implements
/// this to validate that an experiment spec makes scientific sense before
/// it gets rendered or simulated.
///
/// Checked AFTER SpecValidator (structural) and BEFORE systems tick.
/// Decoupled from [SpecValidator] to keep concerns separate (DEC-2026-05-G).
abstract interface class ICommonSenseValidator {
  /// Validate [spec] against domain physics / chemistry / biology rules.
  /// Returns an aggregate [ValidationResult] (may be valid with zero errors).
  ValidationResult validate(AssemblySpec spec);
}
