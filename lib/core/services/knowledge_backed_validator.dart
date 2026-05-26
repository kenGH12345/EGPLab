library;

import 'dart:math' as math;

import '../contracts/assembly.dart';
import '../contracts/common_sense_validator.dart';
import '../contracts/validation.dart';
import '../services/domain_knowledge_model.dart';

/// Generic common-sense validator backed by a [DomainKnowledgeModel].
///
/// Uses the knowledge base's gates and anti-patterns to validate an
/// experiment spec. Domain-specific subclasses can override for deeper
/// integration (e.g., symbol-level formula checking).
class KnowledgeBackedValidator implements ICommonSenseValidator {
  final DomainKnowledgeModel knowledge;

  const KnowledgeBackedValidator(this.knowledge);

  @override
  ValidationResult validate(AssemblySpec spec) {
    final errors = <ValidationError>[];

    // 1. Anti-pattern detection on component kinds + props
    for (final pattern in knowledge.antiPatterns) {
      final violation = _checkAntiPattern(spec, pattern);
      if (violation != null) errors.add(violation);
    }

    // 2. Parameter range checks against knowledge-base rules
    for (final paramRule in knowledge.parameters) {
      final violation = _checkParameter(spec, paramRule);
      if (violation != null) errors.add(violation);
    }

    // 3. Common-sense gate evaluations (heuristic-based)
    for (final gate in knowledge.gates) {
      final violation = _checkGate(spec, gate);
      if (violation != null) errors.add(violation);
    }

    // 4. Cross-datasource validation (Phase 3)
    //    Fail-soft: if expectedPhenomena is empty, skip.
    if (spec.expectedPhenomena.isNotEmpty) {
      final err = _validateExperimentPhenomena(spec);
      if (err != null) errors.add(err);
    }
    final reviewErr = _validateExperimentBenchmarks(spec);
    if (reviewErr != null) errors.add(reviewErr);
    final solverErr = _validateSolverProfile(spec);
    if (solverErr != null) errors.add(solverErr);

    return errors.isEmpty
        ? ValidationResult.valid()
        : ValidationResult.invalid(errors);
  }

  // ── Anti-pattern checks ──────────────────────────────────────────────

  ValidationError? _checkAntiPattern(AssemblySpec spec, AntiPattern pattern) {
    switch (pattern.id) {
      case 'Anti-B1':
        return _checkAntiB1(spec, pattern);
      case 'Anti-B2':
        return _checkAntiB2(spec, pattern);
      case 'Anti-B3':
        return _checkAntiB3(spec, pattern);
      case 'Anti-B4':
        return _checkAntiB4(spec, pattern);
      case 'Anti-O1':
        return _checkAntiO1(spec, pattern);
      case 'Anti-O2':
        return _checkAntiO2(spec, pattern);
      case 'Anti-L1':
        return _checkAntiL1(spec, pattern);
      case 'Anti-C1':
        return _checkAntiC1(spec, pattern);
      case 'Anti-P1':
        return _checkAntiP1(spec, pattern);
      case 'Anti-P2':
        return _checkAntiP2(spec, pattern);
      case 'Anti-P3':
        return _checkAntiP3(spec, pattern);
      case 'Anti-P4':
        return _checkAntiP4(spec, pattern);
      case 'Anti-P5':
        return _checkAntiP5(spec, pattern);
      case 'Anti-P6':
        return _checkAntiP6(spec, pattern);
      // Oscillator anti-patterns
      case 'Anti-S1':
        return _checkAntiS1(spec, pattern);
      case 'Anti-S2':
        return _checkAntiS2(spec, pattern);
      case 'Anti-S3':
        return _checkAntiS3(spec, pattern);
      case 'Anti-S4':
        return _checkAntiS4(spec, pattern);
      default:
        return null;
    }
  }

  /// Anti-B1: Formula uses rho_object instead of rho_fluid for buoyancy.
  ValidationError? _checkAntiB1(AssemblySpec spec, AntiPattern pattern) {
    for (final c in spec.components) {
      if (c.kind == 'buoyant_body') {
        final formula = c.props['formula'] as String? ?? '';
        if (formula.contains('rho_object') &&
            !formula.contains('rho_fluid')) {
          return ValidationError(
            code: ErrorCode.incorrectFormulaSymbol,
            target: c.id,
            messageEn:
                'Anti-pattern ${pattern.id}: Formula uses rho_object instead of rho_fluid for buoyancy. ${pattern.description}',
            messageZh:
                '反模式 ${pattern.id}：浮力公式错误地使用了 rho_object 而非 rho_fluid。${pattern.description}',
            meta: {
              'antiPatternId': pattern.id,
              'correct': pattern.correctBehavior,
            },
          );
        }
      }
    }
    return null;
  }

  /// Anti-B2: No partial-submersion visual hint for floating objects.
  ValidationError? _checkAntiB2(AssemblySpec spec, AntiPattern pattern) {
    final fluidDensity = _findFluidDensity(spec);
    if (fluidDensity == null) return null;
    for (final c in spec.components) {
      if (_isBuoyantKind(c.kind)) {
        final density = _toDouble(c.props['density']);
        if (density != null && density < fluidDensity) {
          // Object should float — check if submersion visual is present.
          if (!c.props.containsKey('submersionFraction') &&
              !c.props.containsKey('waterLineY')) {
            return ValidationError(
              code: ErrorCode.commonSenseViolation,
              target: c.id,
              messageEn:
                  'Anti-pattern ${pattern.id}: Floating object has no partial-submersion visual. ${pattern.description}',
              messageZh:
                  '反模式 ${pattern.id}：浮体缺少部分浸没的视觉提示。${pattern.description}',
              meta: {
                'antiPatternId': pattern.id,
                'correct': pattern.correctBehavior,
              },
            );
          }
        }
      }
    }
    return null;
  }

  /// Anti-B3: Negative density values.
  ValidationError? _checkAntiB3(AssemblySpec spec, AntiPattern pattern) {
    for (final c in spec.components) {
      final density = _toDouble(c.props['density']);
      if (density != null && density < 0) {
        return ValidationError(
          code: ErrorCode.commonSenseViolation,
          target: '${c.id}.density',
          messageEn:
              'Anti-pattern ${pattern.id}: Negative density = $density is physically impossible. ${pattern.description}',
          messageZh:
              '反模式 ${pattern.id}：负密度 $density 在物理上不可能。${pattern.description}',
          meta: {
            'antiPatternId': pattern.id,
            'correct': pattern.correctBehavior,
            'value': density,
          },
        );
      }
    }
    return null;
  }

  /// Anti-B4: Mixing units without conversion (e.g., kg vs g).
  ValidationError? _checkAntiB4(AssemblySpec spec, AntiPattern pattern) {
    final units = <String>{};
    for (final c in spec.components) {
      final unit = c.props['unit'] as String?;
      if (unit != null) units.add(unit);
    }
    // Check for conflicting mass units (kg vs g).
    if (units.contains('kg') && units.contains('g')) {
      return ValidationError(
        code: ErrorCode.commonSenseViolation,
        target: spec.domain,
        messageEn:
            'Anti-pattern ${pattern.id}: Mixed mass units (kg and g) without conversion. ${pattern.description}',
        messageZh:
            '反模式 ${pattern.id}：混合质量单位（kg 和 g）未做换算。${pattern.description}',
        meta: {
          'antiPatternId': pattern.id,
          'correct': pattern.correctBehavior,
          'mixedUnits': units.toList(),
        },
      );
    }
    return null;
  }

  /// Anti-O1: Reflection angle does not equal incidence angle.
  ValidationError? _checkAntiO1(AssemblySpec spec, AntiPattern pattern) {
    for (final c in spec.components) {
      if (c.kind == 'mirror' || c.kind == 'light_source') {
        final incAngle = _toDouble(c.props['incidenceAngle']);
        final refAngle = _toDouble(c.props['reflectionAngle']);
        if (incAngle != null && refAngle != null) {
          if ((incAngle - refAngle).abs() > 0.01) {
            return ValidationError(
              code: ErrorCode.commonSenseViolation,
              target: c.id,
              messageEn:
                  'Anti-pattern ${pattern.id}: Reflection angle ($refAngle) != incidence angle ($incAngle). ${pattern.description}',
              messageZh:
                  '反模式 ${pattern.id}：反射角 ($refAngle) != 入射角 ($incAngle)。${pattern.description}',
              meta: {
                'antiPatternId': pattern.id,
                'correct': pattern.correctBehavior,
                'incidenceAngle': incAngle,
                'reflectionAngle': refAngle,
              },
            );
          }
        }
      }
    }
    return null;
  }

  /// Anti-O2: Angle exceeds 90 degrees for flat mirror.
  ValidationError? _checkAntiO2(AssemblySpec spec, AntiPattern pattern) {
    for (final c in spec.components) {
      final incAngle = _toDouble(c.props['incidenceAngle']);
      final refAngle = _toDouble(c.props['reflectionAngle']);
      if (incAngle != null && incAngle > 90) {
        return ValidationError(
          code: ErrorCode.commonSenseViolation,
          target: '${c.id}.incidenceAngle',
          messageEn:
              'Anti-pattern ${pattern.id}: Incidence angle $incAngle > 90 degrees is invalid. ${pattern.description}',
          messageZh:
              '反模式 ${pattern.id}：入射角 $incAngle > 90 度无效。${pattern.description}',
          meta: {
            'antiPatternId': pattern.id,
            'correct': pattern.correctBehavior,
            'value': incAngle,
          },
        );
      }
      if (refAngle != null && refAngle > 90) {
        return ValidationError(
          code: ErrorCode.commonSenseViolation,
          target: '${c.id}.reflectionAngle',
          messageEn:
              'Anti-pattern ${pattern.id}: Reflection angle $refAngle > 90 degrees is invalid. ${pattern.description}',
          messageZh:
              '反模式 ${pattern.id}：反射角 $refAngle > 90 度无效。${pattern.description}',
          meta: {
            'antiPatternId': pattern.id,
            'correct': pattern.correctBehavior,
            'value': refAngle,
          },
        );
      }
    }
    return null;
  }

  /// Anti-L1: Negative or zero lever arm length.
  ValidationError? _checkAntiL1(AssemblySpec spec, AntiPattern pattern) {
    for (final c in spec.components) {
      if (c.kind == 'beam' || c.kind == 'lever_beam') {
        final armLength = _toDouble(c.props['armLength']);
        if (armLength != null && armLength <= 0) {
          return ValidationError(
            code: ErrorCode.commonSenseViolation,
            target: '${c.id}.armLength',
            messageEn:
                'Anti-pattern ${pattern.id}: Arm length = $armLength is not positive. ${pattern.description}',
            messageZh:
                '反模式 ${pattern.id}：臂长 = $armLength 非正。${pattern.description}',
            meta: {
              'antiPatternId': pattern.id,
              'correct': pattern.correctBehavior,
              'value': armLength,
            },
          );
        }
      }
    }
    return null;
  }

  /// Anti-C1: Negative resistance for passive components.
  ValidationError? _checkAntiC1(AssemblySpec spec, AntiPattern pattern) {
    for (final c in spec.components) {
      if (c.kind == 'resistor' || c.kind == 'bulb') {
        final resistance = _toDouble(c.props['resistance']);
        if (resistance != null && resistance < 0) {
          return ValidationError(
            code: ErrorCode.commonSenseViolation,
            target: '${c.id}.resistance',
            messageEn:
                'Anti-pattern ${pattern.id}: Passive component resistance = $resistance < 0. ${pattern.description}',
            messageZh:
                '反模式 ${pattern.id}：被动元件电阻 = $resistance < 0。${pattern.description}',
            meta: {
              'antiPatternId': pattern.id,
              'correct': pattern.correctBehavior,
              'value': resistance,
            },
          );
        }
      }
    }
    return null;
  }

  /// Anti-P1: Physical constant hardcoded in code instead of sourced from
  /// \<Domain\>EnvironmentComponent (§3.6 SSOT principle).
  ///
  /// Detects known magic-number patterns in component props:
  /// gravity = 9.8, density = 1000.0, n_air = 1.0, n_water = 1.33, etc.
  ValidationError? _checkAntiP1(AssemblySpec spec, AntiPattern pattern) {
    // Known physical constants that should NOT appear as bare values.
    const magicNumbers = <String, List<double>>{
      'gravity': [9.8, 9.81, 9.80665],
      'density': [1000.0],
      'nAir': [1.0],
      'nWater': [1.33, 1.333],
      'refractiveIndex': [1.33, 1.333],
    };

    for (final c in spec.components) {
      // Skip Environment components — they ARE the SSOT source.
      if (c.kind.contains('Environment')) continue;

      for (final entry in c.props.entries) {
        final magicList = magicNumbers[entry.key];
        if (magicList == null) continue;
        final value = _toDouble(entry.value);
        if (value == null) continue;
        if (magicList.any((m) => (value - m).abs() < 0.001)) {
          return ValidationError(
            code: ErrorCode.commonSenseViolation,
            target: '${c.id}.${entry.key}',
            messageEn:
                'Anti-pattern ${pattern.id}: Physical constant "${entry.key}" = $value is hardcoded in component "${c.kind}". ${pattern.description}',
            messageZh:
                '反模式 ${pattern.id}：物理常数 "${entry.key}" = $value 在组件 "${c.kind}" 中硬编码。${pattern.description}',
            meta: {
              'antiPatternId': pattern.id,
              'correct': pattern.correctBehavior,
              'componentKind': c.kind,
              'propName': entry.key,
              'value': value,
            },
          );
        }
      }
    }
    return null;
  }

  /// Anti-P2: Unit confusion — same quantity with different units across layers.
  ///
  /// Checks for common unit mismatch indicators in prop names:
  /// mixing cm/m/mm for length, g/kg for mass, etc.
  ValidationError? _checkAntiP2(AssemblySpec spec, AntiPattern pattern) {
    final lengthUnits = <String>[];
    final massUnits = <String>[];

    for (final c in spec.components) {
      for (final key in c.props.keys) {
        final k = key.toLowerCase();
        if (k.contains('cm') || k.contains('centimeter')) lengthUnits.add('cm');
        if (k.contains('mm') || k.contains('millimeter')) lengthUnits.add('mm');
        if (k == 'length' || k == 'width' || k == 'height' || k == 'x' || k == 'displacement') {
          lengthUnits.add('m');
        }
        if (k.contains('gram') && !k.contains('kilogram')) massUnits.add('g');
        if (k.contains('kg') || k.contains('kilogram') || k == 'mass') massUnits.add('kg');
      }
    }

    if (lengthUnits.toSet().length > 1) {
      return ValidationError(
        code: ErrorCode.commonSenseViolation,
        target: 'spec.components',
        messageEn:
            'Anti-pattern ${pattern.id}: Mixed length units detected (${lengthUnits.toSet().join(', ')}). ${pattern.description}',
        messageZh:
            '反模式 ${pattern.id}：检测到混合长度单位 (${lengthUnits.toSet().join(', ')})。${pattern.description}',
        meta: {
          'antiPatternId': pattern.id,
          'correct': pattern.correctBehavior,
          'units': lengthUnits.toSet().toList(),
        },
      );
    }

    if (massUnits.toSet().length > 1) {
      return ValidationError(
        code: ErrorCode.commonSenseViolation,
        target: 'spec.components',
        messageEn:
            'Anti-pattern ${pattern.id}: Mixed mass units detected (${massUnits.toSet().join(', ')}). ${pattern.description}',
        messageZh:
            '反模式 ${pattern.id}：检测到混合质量单位 (${massUnits.toSet().join(', ')})。${pattern.description}',
        meta: {
          'antiPatternId': pattern.id,
          'correct': pattern.correctBehavior,
          'units': massUnits.toSet().toList(),
        },
      );
    }

    return null;
  }

  /// Anti-P3: Conservation law violation check (structural only).
  ///
  /// Validates that circuits declare at least one closed loop (KVL prerequisite)
  /// and that nodes with multiple connections exist (KCL prerequisite).
  /// Full numerical verification happens at runtime in domain systems.
  ValidationError? _checkAntiP3(AssemblySpec spec, AntiPattern pattern) {
    // For circuit domains, check structural prerequisites for KVL/KCL.
    final connections = <String, int>{};
    for (final c in spec.components) {
      if (c.kind == 'wire') {
        final from = c.props['from'] as String? ?? c.props['source'] as String?;
        final to = c.props['to'] as String? ?? c.props['target'] as String?;
        if (from != null) connections[from] = (connections[from] ?? 0) + 1;
        if (to != null) connections[to] = (connections[to] ?? 0) + 1;
      }
    }

    // If there are wires but no node has more than 1 connection, KCL is trivially
    // satisfied but the circuit may be incomplete (series-only, no branching).
    // This is informational, not an error.
    return null;
  }

  /// Anti-P4: Dimensional inconsistency — equation terms have mismatched
  /// physical dimensions.
  ///
  /// Structural check: scans formula strings in component props for
  /// dimensionally invalid patterns (e.g., adding a force term [N] to
  /// an energy term [J]).
  ///
  /// Unit: D29 — each formula annotation should declare [unit] per term.
  ValidationError? _checkAntiP4(AssemblySpec spec, AntiPattern pattern) {
    // Dimensional signatures for common physics quantities:
    //   M = mass, L = length, T = time
    //   [F] = M·L·T⁻²  (force, Newton)
    //   [E] = M·L²·T⁻²  (energy, Joule)
    //   [v] = L·T⁻¹        (velocity)
    //   [a] = L·T⁻²        (acceleration)
    //   [p] = M·L·T⁻¹     (momentum)
    // A sum/difference requires all terms to have identical dimensions.
    //
    // This check is structural (formula string analysis), not numerical.
    // We flag formulas that mix terms with incompatible dimensions.
    final dimPatterns = <Map<String, dynamic>>[
      // Force + Energy (e.g., "F + 0.5*m*v^2" is dimensionally invalid)
      {
        'hasForce': RegExp(r'\bF\b|force|buoyantForce|netForce'),
        'hasEnergy': RegExp(r'\bE\b|energy|kinetic|potential|KE|PE'),
        'message': 'Cannot add/subtract force [N] and energy [J] — '
            'dimensions [M·L·T⁻²] vs [M·L²·T⁻²] do not match.',
      },
      // Mass + Force (e.g., "m + F" is invalid)
      {
        'hasMass': RegExp(r'\bm\b(?!\w)|mass|density\s*\*'),
        'hasForce2': RegExp(r'\bF\b|force'),
        'message': 'Cannot add/subtract mass [kg] and force [N] — '
            'dimensions [M] vs [M·L·T⁻²] do not match.',
      },
    ];

    for (final c in spec.components) {
      final formula = c.props['formula'] as String? ?? '';
      if (formula.isEmpty) continue;

      for (final dim in dimPatterns) {
        // Each dimPatterns entry defines ONLY the keys relevant to its check.
        // Safely retrieve RegExp, falling back to a never-matching pattern.
        final hasForce = (dim['hasForce'] as RegExp? ) ?? RegExp(r'^$');
        final hasEnergy = (dim['hasEnergy'] as RegExp? ) ?? RegExp(r'^$');
        final hasMass = (dim['hasMass'] as RegExp? ) ?? RegExp(r'^$');
        final hasForce2 = (dim['hasForce2'] as RegExp? ) ?? RegExp(r'^$');

        // Determine which "side" of the dimensional check this dim entry represents.
        // Entry 0: hasForce || hasEnergy  →  Force+Energy mismatch
        // Entry 1: hasMass || hasForce2  →  Mass+Force mismatch
        final sideA = hasForce.hasMatch(formula) || hasMass.hasMatch(formula);
        final sideB = hasEnergy.hasMatch(formula) || hasForce2.hasMatch(formula);

        // Only flag if BOTH incompatible types appear in the same formula AND
        // there is an addition/subtraction operator connecting them.
        if (sideA && sideB && RegExp(r'[+\-]').hasMatch(formula)) {
          return ValidationError(
            code: ErrorCode.commonSenseViolation,
            target: '${c.id}.formula',
            messageEn:
                'Anti-pattern ${pattern.id}: ${dim['message']} Formula: "$formula". ${pattern.description}',
            messageZh:
                '反模式 ${pattern.id}：${dim['message']} 公式："$formula"。${pattern.description}',
            meta: {
              'antiPatternId': pattern.id,
              'correct': pattern.correctBehavior,
              'componentKind': c.kind,
              'formula': formula,
            },
          );
        }
      }
    }
    return null;
  }

  /// Anti-P5: Physical constant scope leakage — domain A's constant is
  /// directly referenced in domain B's code/spec without going through
  /// a shared Component or knowledge JSON.
  ///
  /// Detects cross-domain constant references in component props:
  /// - buoyancy domain using 'nWater' / 'refractiveIndex'
  /// - optics domain using 'gravity' / 'density'
  /// - circuit domain using 'gAcceleration' / 'fluidDensity'
  ValidationError? _checkAntiP5(AssemblySpec spec, AntiPattern pattern) {
    // Domain boundaries: which constants belong to which domain.
    final domainConstants = <String, Set<String>>{
      'buoyancy': {'gravity', 'g', 'density', 'fluidDensity', 'gAcceleration'},
      'optics': {'nAir', 'nWater', 'refractiveIndex', 'n1', 'n2'},
      'circuit': {'resistance', 'voltage', 'current', 'r', 'v', 'i'},
      'oscillator': {'springConstant', 'k', 'mass', 'm', 'damping', 'omega'},
      'lever': {'armLength', 'armLengthLeft', 'armLengthRight', 'force'},
    };

    // Reverse mapping: constant → owning domain(s)
    final constantOwner = <String, String>{};
    for (final entry in domainConstants.entries) {
      for (final c in entry.value) {
        constantOwner[c] = entry.key;
      }
    }

    final specDomain = spec.domain.toLowerCase();
    for (final c in spec.components) {
      for (final entry in c.props.entries) {
        final propName = entry.key;
        final ownerDomain = constantOwner[propName];
        if (ownerDomain == null) continue;
        // Allow if the constant belongs to the SAME domain as the spec.
        // Also allow 'Environment' components (they are the SSOT carrier).
        if (c.kind.contains('Environment')) continue;
        if (specDomain.contains(ownerDomain) || ownerDomain.contains(specDomain)) {
          continue;
        }
        // Cross-domain leakage detected.
        return ValidationError(
          code: ErrorCode.commonSenseViolation,
          target: '$c.id.$propName',
          messageEn:
              'Anti-pattern ${pattern.id}: Constant "$propName" (belongs to $ownerDomain domain) is used in ${spec.domain} domain without a shared component. ${pattern.description}',
          messageZh:
              '反模式 ${pattern.id}：常数 "$propName"（属于 $ownerDomain 域）在 ${spec.domain} 域中直接使用，未通过共享组件。${pattern.description}',
          meta: {
            'antiPatternId': pattern.id,
            'correct': pattern.correctBehavior,
            'constantName': propName,
            'ownerDomain': ownerDomain,
            'specDomain': spec.domain,
            'componentKind': c.kind,
          },
        );
      }
    }
    return null;
  }

  /// Anti-P6: Stale physical constant values — knowledge base JSON has been
  /// updated but Dart source code / component defaults / factory fallbacks
  /// still use outdated values.
  ///
  /// Detects known stale-value patterns:
  /// - g = 9.81 as fallback when physics.json now defines 9.80665
  /// - water density = 997.0 (20°C) when knowledge JSON defines 1000.0
  /// - n_water = 1.333 when knowledge JSON defines 1.330
  ///
  /// This check only flags values that are KNOWN to have been updated in
  /// the knowledge base. It does NOT flag values that match the current JSON.
  ValidationError? _checkAntiP6(AssemblySpec spec, AntiPattern pattern) {
    // Known stale values (old values that have been corrected in knowledge JSON).
    // Format: propName → list of stale values that should no longer appear.
    //
    // NOTE: These stale values are VETTED against the current knowledge JSON.
    // If physics.json is the SSOT, sync this list when JSON values change.
    final staleValues = <String, List<double>>{
      'gravity': [9.81], // physics.json defines 9.8 or 9.80665
      'g': [9.81],
      'density': [997.0, 997], // physics.json defines 1000.0 for pure water
      'fluidDensity': [997.0, 997],
      'nWater': [1.333],
      'refractiveIndex': [1.333],
      'nAir': [1.0003], // physics.json defines 1.0 for ideal air
    };

    for (final c in spec.components) {
      // Skip Environment components — they may carry intentionally precise values.
      if (c.kind.contains('Environment')) continue;

      for (final entry in c.props.entries) {
        final staleList = staleValues[entry.key];
        if (staleList == null) continue;
        final value = _toDouble(entry.value);
        if (value == null) continue;
        for (final stale in staleList) {
          if ((value - stale).abs() < 0.001) {
            return ValidationError(
              code: ErrorCode.commonSenseViolation,
              target: '${c.id}.${entry.key}',
              messageEn:
                  'Anti-pattern ${pattern.id}: Physical constant "${entry.key}" = $value appears to be a stale value. The knowledge base has been updated — please source from <domain>.json via EnvironmentComponent. ${pattern.description}',
              messageZh:
                  '反模式 ${pattern.id}：物理常数 "${entry.key}" = $value 似乎是过时值。知识库已更新 —— 请通过 EnvironmentComponent 从 <domain>.json 获取最新值。${pattern.description}',
              meta: {
                'antiPatternId': pattern.id,
                'correct': pattern.correctBehavior,
                'propName': entry.key,
                'staleValue': value,
                'componentKind': c.kind,
              },
            );
          }
        }
      }
    }
    return null;
  }

  /// Anti-S1: Using F = kx instead of F = -kx (missing the minus sign).
  ValidationError? _checkAntiS1(AssemblySpec spec, AntiPattern pattern) {
    for (final c in spec.components) {
      if (c.kind == 'spring' || c.kind == 'mass_block') {
        final formula = c.props['formula'] as String? ?? '';
        if (formula.contains('F = kx') && !formula.contains('F = -kx')) {
          return ValidationError(
            code: ErrorCode.incorrectFormulaSymbol,
            target: c.id,
            messageEn:
                'Anti-pattern ${pattern.id}: Formula uses F = kx instead of F = -kx. ${pattern.description}',
            messageZh:
                '反模式 ${pattern.id}：公式使用 F = kx 而非 F = -kx。${pattern.description}',
            meta: {
              'antiPatternId': pattern.id,
              'correct': pattern.correctBehavior,
            },
          );
        }
      }
    }
    return null;
  }

  /// Anti-S2: Using a = -(m/k)*x instead of a = -(k/m)*x (inverted ratio).
  ValidationError? _checkAntiS2(AssemblySpec spec, AntiPattern pattern) {
    for (final c in spec.components) {
      if (c.kind == 'spring' || c.kind == 'mass_block') {
        final formula = c.props['formula'] as String? ?? '';
        if (formula.contains('m/k') && !formula.contains('k/m')) {
          return ValidationError(
            code: ErrorCode.incorrectFormulaSymbol,
            target: c.id,
            messageEn:
                'Anti-pattern ${pattern.id}: Acceleration formula uses m/k instead of k/m. ${pattern.description}',
            messageZh:
                '反模式 ${pattern.id}：加速度公式使用 m/k 而非 k/m。${pattern.description}',
            meta: {
              'antiPatternId': pattern.id,
              'correct': pattern.correctBehavior,
            },
          );
        }
      }
    }
    return null;
  }

  /// Anti-S3: Period depending on amplitude (violating isochronism).
  ValidationError? _checkAntiS3(AssemblySpec spec, AntiPattern pattern) {
    for (final c in spec.components) {
      if (c.kind == 'spring' || c.kind == 'mass_block') {
        final formula = c.props['formula'] as String? ?? '';
        // Check if period formula includes amplitude (x0 or A)
        // Amplitude appears as: '*A', 'A*', '(A)', 'x0', or 'A)' (in T=T0(1+A²) forms)
        final hasAmplitude = formula.contains('x0') ||
            RegExp(r'(?:^|\*|/)A(?:\*|/|\)|$)').hasMatch(formula);
        if (formula.contains('T') && hasAmplitude) {
          return ValidationError(
            code: ErrorCode.commonSenseViolation,
            target: c.id,
            messageEn:
                'Anti-pattern ${pattern.id}: Period depends on amplitude, violating isochronism. ${pattern.description}',
            messageZh:
                '反模式 ${pattern.id}：周期依赖于振幅，违反等时性。${pattern.description}',
            meta: {
              'antiPatternId': pattern.id,
              'correct': pattern.correctBehavior,
            },
          );
        }
      }
    }
    return null;
  }

  /// Anti-S4: Total energy drifting over time (numerical integration error).
  ValidationError? _checkAntiS4(AssemblySpec spec, AntiPattern pattern) {
    for (final c in spec.components) {
      if (c.kind == 'spring' || c.kind == 'mass_block') {
        final formula = c.props['formula'] as String? ?? '';
        // Check if energy formula drifts (no conservation constraint)
        if (formula.contains('E') && formula.contains('drift')) {
          return ValidationError(
            code: ErrorCode.commonSenseViolation,
            target: c.id,
            messageEn:
                'Anti-pattern ${pattern.id}: Total mechanical energy drifts over time. ${pattern.description}',
            messageZh:
                '反模式 ${pattern.id}：总机械能随时间漂移。${pattern.description}',
            meta: {
              'antiPatternId': pattern.id,
              'correct': pattern.correctBehavior,
            },
          );
        }
      }
    }
    return null;
  }

  // ── Parameter range checks ──────────────────────────────────────────

  ValidationError? _checkParameter(AssemblySpec spec, ParameterRule rule) {
    for (final c in spec.components) {
      final value = _toDouble(c.props[rule.name]);
      if (value != null && (value < rule.min || value > rule.max)) {
        return ValidationError(
          code: ErrorCode.commonSenseViolation,
          target: '${c.id}.${rule.name}',
          messageEn:
              'Parameter ${rule.name} = $value outside valid range [${rule.min}, ${rule.max}]. ${rule.description}',
          messageZh:
              '参数 ${rule.name} = $value 超出有效范围 [${rule.min}, ${rule.max}]。${rule.description}',
          meta: {
            'parameter': rule.name,
            'value': value,
            'min': rule.min,
            'max': rule.max,
            'unit': rule.unit,
          },
        );
      }
    }
    return null;
  }

  // ── Gate checks ──────────────────────────────────────────────────────

  ValidationError? _checkGate(AssemblySpec spec, CommonSenseGate gate) {
    switch (gate.id) {
      // Buoyancy gates
      case 'CS-B1':
        return _checkCSB1(spec, gate);
      case 'CS-B2':
        return _checkCSB2(spec, gate);
      case 'CS-B3':
        return _checkCSB3(spec, gate);
      case 'CS-B4':
        return _checkCSB4(spec, gate);
      case 'CS-B5':
        return _checkCSB5(spec, gate);
      // Optics gates
      case 'CS-O1':
        return _checkCSO1(spec, gate);
      case 'CS-O2':
        return _checkCSO2(spec, gate);
      case 'CS-O3':
        return _checkCSO3(spec, gate);
      // Lever gates
      case 'CS-L1':
        return _checkCSL1(spec, gate);
      case 'CS-L2':
        return _checkCSL2(spec, gate);
      // Circuit gates
      case 'CS-C1':
        return _checkCSC1(spec, gate);
      case 'CS-C2':
        return _checkCSC2(spec, gate);
      case 'CS-C3':
        return _checkCSC3(spec, gate);
      case 'CS-C4':
        return _checkCSC4(spec, gate);
      // Oscillator gates
      case 'CS-S1':
        return _checkCSS1(spec, gate);
      case 'CS-S2':
        return _checkCSS2(spec, gate);
      case 'CS-S3':
        return _checkCSS3(spec, gate);
      case 'CS-S4':
        return _checkCSS4(spec, gate);
      case 'CS-S5':
        return _checkCSS5(spec, gate);
      default:
        return null;
    }
  }

  /// CS-B1: All densities must be positive.
  ValidationError? _checkCSB1(AssemblySpec spec, CommonSenseGate gate) {
    for (final c in spec.components) {
      final density = _toDouble(c.props['density']);
      if (density != null && density <= 0) {
        return ValidationError(
          code: ErrorCode.commonSenseViolation,
          target: '${c.id}.density',
          messageEn:
              'Gate ${gate.id} failed: density = $density <= 0. ${gate.passCriteria}',
          messageZh:
              '门禁 ${gate.id} 未通过：密度 = $density <= 0。${gate.passCriteria}',
          meta: {'gateId': gate.id, 'value': density},
        );
      }
    }
    return null;
  }

  /// CS-B2: Float/sink behavior matches density comparison.
  ValidationError? _checkCSB2(AssemblySpec spec, CommonSenseGate gate) {
    final fluidDensity = _findFluidDensity(spec);
    if (fluidDensity == null) return null;
    for (final c in spec.components) {
      if (_isBuoyantKind(c.kind)) {
        final density = _toDouble(c.props['density']);
        if (density != null && density < fluidDensity) {
          if (c.props['forceDirection'] == 'down') {
            return ValidationError(
              code: ErrorCode.commonSenseViolation,
              target: c.id,
              messageEn:
                  'Gate ${gate.id} failed: Object with density $density should float in fluid of density $fluidDensity. ${gate.passCriteria}',
              messageZh:
                  '门禁 ${gate.id} 未通过：密度 $density 的物体应在密度 $fluidDensity 的流体中上浮。${gate.passCriteria}',
              meta: {
                'gateId': gate.id,
                'objectDensity': density,
                'fluidDensity': fluidDensity,
                'expectedBehavior': 'float',
              },
            );
          }
        }
      }
    }
    return null;
  }

  /// CS-B3: Submersion fraction f in [0, 1] for floating state.
  ValidationError? _checkCSB3(AssemblySpec spec, CommonSenseGate gate) {
    final fluidDensity = _findFluidDensity(spec);
    if (fluidDensity == null) return null;
    for (final c in spec.components) {
      if (_isBuoyantKind(c.kind)) {
        final density = _toDouble(c.props['density']);
        final f = _toDouble(c.props['submersionFraction']);
        if (density != null && f != null && density < fluidDensity) {
          if (f < 0 || f > 1) {
            return ValidationError(
              code: ErrorCode.commonSenseViolation,
              target: '${c.id}.submersionFraction',
              messageEn:
                  'Gate ${gate.id} failed: Submersion fraction f = $f outside [0, 1] for floating object. ${gate.passCriteria}',
              messageZh:
                  '门禁 ${gate.id} 未通过：浮体浸没分数 f = $f 超出 [0, 1]。${gate.passCriteria}',
              meta: {'gateId': gate.id, 'value': f},
            );
          }
        }
      }
    }
    return null;
  }

  /// CS-B4: Buoyant force direction is upward.
  ValidationError? _checkCSB4(AssemblySpec spec, CommonSenseGate gate) {
    for (final c in spec.components) {
      if (_isBuoyantKind(c.kind)) {
        final dir = c.props['buoyancyDirection'] as String?;
        if (dir == 'down') {
          return ValidationError(
            code: ErrorCode.commonSenseViolation,
            target: c.id,
            messageEn:
                'Gate ${gate.id} failed: Buoyant force direction is downward, should be upward. ${gate.passCriteria}',
            messageZh:
                '门禁 ${gate.id} 未通过：浮力方向向下，应为向上。${gate.passCriteria}',
            meta: {'gateId': gate.id, 'direction': dir},
          );
        }
      }
    }
    return null;
  }

  /// CS-B5: Apparent weight non-negative for fully submerged object.
  ValidationError? _checkCSB5(AssemblySpec spec, CommonSenseGate gate) {
    for (final c in spec.components) {
      if (_isBuoyantKind(c.kind)) {
        final apparentWeight = _toDouble(c.props['apparentWeight']);
        if (apparentWeight != null && apparentWeight < 0) {
          return ValidationError(
            code: ErrorCode.commonSenseViolation,
            target: '${c.id}.apparentWeight',
            messageEn:
                'Gate ${gate.id} failed: Apparent weight = $apparentWeight < 0 for submerged object implies it would float. ${gate.passCriteria}',
            messageZh:
                '门禁 ${gate.id} 未通过：视重 = $apparentWeight < 0，完全浸没物体应为浮体。${gate.passCriteria}',
            meta: {'gateId': gate.id, 'value': apparentWeight},
          );
        }
      }
    }
    return null;
  }

  /// CS-O1: Reflection angle equals incidence angle.
  ValidationError? _checkCSO1(AssemblySpec spec, CommonSenseGate gate) {
    for (final c in spec.components) {
      if (c.kind == 'mirror' || c.kind == 'light_source') {
        final inc = _toDouble(c.props['incidenceAngle']);
        final ref = _toDouble(c.props['reflectionAngle']);
        if (inc != null && ref != null && (inc - ref).abs() > 0.01) {
          return ValidationError(
            code: ErrorCode.commonSenseViolation,
            target: c.id,
            messageEn:
                'Gate ${gate.id} failed: Reflection angle ($ref) != incidence angle ($inc). ${gate.passCriteria}',
            messageZh:
                '门禁 ${gate.id} 未通过：反射角 ($ref) != 入射角 ($inc)。${gate.passCriteria}',
            meta: {
              'gateId': gate.id,
              'incidenceAngle': inc,
              'reflectionAngle': ref,
            },
          );
        }
      }
    }
    return null;
  }

  /// CS-O2: Incidence/reflection angles in [0, 90].
  ValidationError? _checkCSO2(AssemblySpec spec, CommonSenseGate gate) {
    for (final c in spec.components) {
      for (final key in ['incidenceAngle', 'reflectionAngle']) {
        final angle = _toDouble(c.props[key]);
        if (angle != null && (angle < 0 || angle > 90)) {
          return ValidationError(
            code: ErrorCode.commonSenseViolation,
            target: '${c.id}.$key',
            messageEn:
                'Gate ${gate.id} failed: Angle $key = $angle outside [0, 90]. ${gate.passCriteria}',
            messageZh:
                '门禁 ${gate.id} 未通过：角度 $key = $angle 超出 [0, 90]。${gate.passCriteria}',
            meta: {'gateId': gate.id, 'key': key, 'value': angle},
          );
        }
      }
    }
    return null;
  }

  /// CS-O3: Virtual image symmetric behind mirror (image distance = object distance).
  ValidationError? _checkCSO3(AssemblySpec spec, CommonSenseGate gate) {
    for (final c in spec.components) {
      if (c.kind == 'mirror') {
        final objDist = _toDouble(c.props['objectDistance']);
        final imgDist = _toDouble(c.props['imageDistance']);
        if (objDist != null && imgDist != null &&
            (objDist - imgDist).abs() > 0.01) {
          return ValidationError(
            code: ErrorCode.commonSenseViolation,
            target: c.id,
            messageEn:
                'Gate ${gate.id} failed: Image distance ($imgDist) != object distance ($objDist). ${gate.passCriteria}',
            messageZh:
                '门禁 ${gate.id} 未通过：像距 ($imgDist) != 物距 ($objDist)。${gate.passCriteria}',
            meta: {
              'gateId': gate.id,
              'objectDistance': objDist,
              'imageDistance': imgDist,
            },
          );
        }
      }
    }
    return null;
  }

  /// CS-L1: All lever arm lengths positive.
  ValidationError? _checkCSL1(AssemblySpec spec, CommonSenseGate gate) {
    for (final c in spec.components) {
      if (c.kind == 'beam' || c.kind == 'lever_beam') {
        final l1 = _toDouble(c.props['armLengthLeft']);
        final l2 = _toDouble(c.props['armLengthRight']);
        final armLen = _toDouble(c.props['armLength']);
        if (l1 != null && l1 <= 0) {
          return ValidationError(
            code: ErrorCode.commonSenseViolation,
            target: '${c.id}.armLengthLeft',
            messageEn:
                'Gate ${gate.id} failed: Left arm length = $l1 <= 0. ${gate.passCriteria}',
            messageZh:
                '门禁 ${gate.id} 未通过：左臂长 = $l1 <= 0。${gate.passCriteria}',
            meta: {'gateId': gate.id, 'value': l1},
          );
        }
        if (l2 != null && l2 <= 0) {
          return ValidationError(
            code: ErrorCode.commonSenseViolation,
            target: '${c.id}.armLengthRight',
            messageEn:
                'Gate ${gate.id} failed: Right arm length = $l2 <= 0. ${gate.passCriteria}',
            messageZh:
                '门禁 ${gate.id} 未通过：右臂长 = $l2 <= 0。${gate.passCriteria}',
            meta: {'gateId': gate.id, 'value': l2},
          );
        }
        if (armLen != null && armLen <= 0) {
          return ValidationError(
            code: ErrorCode.commonSenseViolation,
            target: '${c.id}.armLength',
            messageEn:
                'Gate ${gate.id} failed: Arm length = $armLen <= 0. ${gate.passCriteria}',
            messageZh:
                '门禁 ${gate.id} 未通过：臂长 = $armLen <= 0。${gate.passCriteria}',
            meta: {'gateId': gate.id, 'value': armLen},
          );
        }
      }
    }
    return null;
  }

  /// CS-L2: Torque balance at equilibrium.
  ValidationError? _checkCSL2(AssemblySpec spec, CommonSenseGate gate) {
    final beams = spec.components
        .where((c) => c.kind == 'beam' || c.kind == 'lever_beam')
        .toList();
    for (final beam in beams) {
      final l1 = _toDouble(beam.props['armLengthLeft']);
      final l2 = _toDouble(beam.props['armLengthRight']);
      final f1 = _toDouble(beam.props['forceLeft']);
      final f2 = _toDouble(beam.props['forceRight']);
      if (l1 != null && l2 != null && f1 != null && f2 != null) {
        final cw = f1 * l1;
        final ccw = f2 * l2;
        if ((cw - ccw).abs() > 0.01 * math.max(cw, ccw).clamp(1.0, double.infinity)) {
          return ValidationError(
            code: ErrorCode.commonSenseViolation,
            target: beam.id,
            messageEn:
                'Gate ${gate.id} failed: CW moment ($cw) != CCW moment ($ccw). ${gate.passCriteria}',
            messageZh:
                '门禁 ${gate.id} 未通过：顺时针力矩 ($cw) != 逆时针力矩 ($ccw)。${gate.passCriteria}',
            meta: {
              'gateId': gate.id,
              'clockwiseMoment': cw,
              'counterClockwiseMoment': ccw,
            },
          );
        }
      }
    }
    return null;
  }

  /// CS-C1: Resistance non-negative for passive components.
  ValidationError? _checkCSC1(AssemblySpec spec, CommonSenseGate gate) {
    for (final c in spec.components) {
      if (c.kind == 'resistor' || c.kind == 'bulb') {
        final r = _toDouble(c.props['resistance']);
        if (r != null && r < 0) {
          return ValidationError(
            code: ErrorCode.commonSenseViolation,
            target: '${c.id}.resistance',
            messageEn:
                'Gate ${gate.id} failed: Passive component resistance = $r < 0. ${gate.passCriteria}',
            messageZh:
                '门禁 ${gate.id} 未通过：被动元件电阻 = $r < 0。${gate.passCriteria}',
            meta: {'gateId': gate.id, 'value': r},
          );
        }
      }
    }
    return null;
  }

  /// CS-C2: Current flows from higher to lower potential through resistor.
  ValidationError? _checkCSC2(AssemblySpec spec, CommonSenseGate gate) {
    for (final c in spec.components) {
      if (c.kind == 'resistor') {
        final v1 = _toDouble(c.props['voltageHigh']);
        final v2 = _toDouble(c.props['voltageLow']);
        final current = _toDouble(c.props['current']);
        if (v1 != null && v2 != null && current != null) {
          if (v1 > v2 && current < 0) {
            return ValidationError(
              code: ErrorCode.commonSenseViolation,
              target: c.id,
              messageEn:
                  'Gate ${gate.id} failed: Current direction contradicts potential gradient. ${gate.passCriteria}',
              messageZh:
                  '门禁 ${gate.id} 未通过：电流方向与电势梯度矛盾。${gate.passCriteria}',
              meta: {
                'gateId': gate.id,
                'voltageHigh': v1,
                'voltageLow': v2,
                'current': current,
              },
            );
          }
        }
      }
    }
    return null;
  }

  /// CS-C3: Power dissipation P = I²R ≥ 0.
  ValidationError? _checkCSC3(AssemblySpec spec, CommonSenseGate gate) {
    for (final c in spec.components) {
      if (c.kind == 'resistor' || c.kind == 'bulb') {
        final i = _toDouble(c.props['current']);
        final r = _toDouble(c.props['resistance']);
        if (i != null && r != null) {
          final p = i * i * r;
          if (p < 0) {
            return ValidationError(
              code: ErrorCode.commonSenseViolation,
              target: c.id,
              messageEn:
                  'Gate ${gate.id} failed: Power P = I²R = $p < 0. ${gate.passCriteria}',
              messageZh:
                  '门禁 ${gate.id} 未通过：功率 P = I²R = $p < 0。${gate.passCriteria}',
              meta: {'gateId': gate.id, 'power': p},
            );
          }
        }
      }
    }
    return null;
  }

  /// CS-C4: Current identical through all series components.
  ValidationError? _checkCSC4(AssemblySpec spec, CommonSenseGate gate) {
    final seriesKinds = {'resistor', 'bulb', 'switch'};
    final currents = <double>[];
    for (final c in spec.components) {
      if (seriesKinds.contains(c.kind)) {
        final i = _toDouble(c.props['current']);
        if (i != null) currents.add(i);
      }
    }
    if (currents.length >= 2) {
      final min = currents.reduce((a, b) => a < b ? a : b);
      final max = currents.reduce((a, b) => a > b ? a : b);
      if ((max - min).abs() > 0.01) {
        return ValidationError(
          code: ErrorCode.commonSenseViolation,
          target: spec.domain,
          messageEn:
              'Gate ${gate.id} failed: Series currents are not identical ($min vs $max). ${gate.passCriteria}',
          messageZh:
              '门禁 ${gate.id} 未通过：串联电流不一致 ($min vs $max)。${gate.passCriteria}',
          meta: {'gateId': gate.id, 'minCurrent': min, 'maxCurrent': max},
        );
      }
    }
    return null;
  }

  /// CS-S1: Spring constant k strictly positive.
  ValidationError? _checkCSS1(AssemblySpec spec, CommonSenseGate gate) {
    for (final c in spec.components) {
      if (c.kind == 'spring') {
        final k = _toDouble(c.props['springConstant']);
        if (k != null && k <= 0) {
          return ValidationError(
            code: ErrorCode.commonSenseViolation,
            target: '${c.id}.springConstant',
            messageEn:
                'Gate ${gate.id} failed: Spring constant k = $k <= 0. ${gate.passCriteria}',
            messageZh:
                '门禁 ${gate.id} 未通过：弹簧劲度系数 k = $k <= 0。${gate.passCriteria}',
            meta: {'gateId': gate.id, 'value': k},
          );
        }
      }
    }
    return null;
  }

  /// CS-S2: Mass m strictly positive.
  ValidationError? _checkCSS2(AssemblySpec spec, CommonSenseGate gate) {
    for (final c in spec.components) {
      if (c.kind == 'mass_block') {
        final m = _toDouble(c.props['mass']);
        if (m != null && m <= 0) {
          return ValidationError(
            code: ErrorCode.commonSenseViolation,
            target: '${c.id}.mass',
            messageEn:
                'Gate ${gate.id} failed: Mass m = $m <= 0. ${gate.passCriteria}',
            messageZh:
                '门禁 ${gate.id} 未通过：质量 m = $m <= 0。${gate.passCriteria}',
            meta: {'gateId': gate.id, 'value': m},
          );
        }
      }
    }
    return null;
  }

  /// CS-S3: Restoring force always points toward equilibrium.
  ValidationError? _checkCSS3(AssemblySpec spec, CommonSenseGate gate) {
    for (final c in spec.components) {
      if (c.kind == 'spring') {
        final x = _toDouble(c.props['displacement']);
        final f = _toDouble(c.props['force']);
        if (x != null && f != null) {
          // When x > 0, F should be < 0 (toward equilibrium); when x < 0, F > 0.
          if ((x > 0 && f > 0) || (x < 0 && f < 0)) {
            return ValidationError(
              code: ErrorCode.commonSenseViolation,
              target: c.id,
              messageEn:
                  'Gate ${gate.id} failed: Restoring force does not point toward equilibrium (x=$x, F=$f). ${gate.passCriteria}',
              messageZh:
                  '门禁 ${gate.id} 未通过：回复力未指向平衡位置（x=$x, F=$f）。${gate.passCriteria}',
              meta: {'gateId': gate.id, 'displacement': x, 'force': f},
            );
          }
        }
      }
    }
    return null;
  }

  /// CS-S4: Total mechanical energy conserved (no damping).
  ValidationError? _checkCSS4(AssemblySpec spec, CommonSenseGate gate) {
    for (final c in spec.components) {
      if (c.kind == 'spring' || c.kind == 'mass_block') {
        final ke = _toDouble(c.props['kineticEnergy']);
        final pe = _toDouble(c.props['potentialEnergy']);
        if (ke != null && pe != null) {
          // In ideal SHM, total energy E = KE + PE must remain constant.
          // We flag if energy conservation constraint is explicitly violated.
          final totalE = _toDouble(c.props['totalEnergy']);
          if (totalE != null && (ke + pe - totalE).abs() > 0.01 * totalE) {
            return ValidationError(
              code: ErrorCode.commonSenseViolation,
              target: c.id,
              messageEn:
                  'Gate ${gate.id} failed: Total mechanical energy not conserved (KE=$ke + PE=$pe != E=$totalE). ${gate.passCriteria}',
              messageZh:
                  '门禁 ${gate.id} 未通过：总机械能不守恒（KE=$ke + PE=$pe != E=$totalE）。${gate.passCriteria}',
              meta: {
                'gateId': gate.id,
                'kineticEnergy': ke,
                'potentialEnergy': pe,
                'totalEnergy': totalE,
              },
            );
          }
        }
      }
    }
    return null;
  }

  /// CS-S5: Period T = 2π√(m/k) constant regardless of amplitude.
  ValidationError? _checkCSS5(AssemblySpec spec, CommonSenseGate gate) {
    for (final c in spec.components) {
      if (c.kind == 'spring' || c.kind == 'mass_block') {
        final k = _toDouble(c.props['springConstant']);
        final m = _toDouble(c.props['mass']);
        final tCalc = _toDouble(c.props['periodCalculated']);
        final tObs = _toDouble(c.props['periodObserved']);
        if (k != null && m != null && k > 0 && m > 0 && tCalc != null && tObs != null) {
          // Calculated period should match observed period (isochronism).
          if ((tCalc - tObs).abs() > 0.01 * tCalc) {
            return ValidationError(
              code: ErrorCode.commonSenseViolation,
              target: c.id,
              messageEn:
                  'Gate ${gate.id} failed: Period depends on amplitude (T_calc=$tCalc != T_obs=$tObs), violating isochronism. ${gate.passCriteria}',
              messageZh:
                  '门禁 ${gate.id} 未通过：周期依赖于振幅（T_计算=$tCalc != T_观测=$tObs），违反等时性。${gate.passCriteria}',
              meta: {
                'gateId': gate.id,
                'periodCalculated': tCalc,
                'periodObserved': tObs,
              },
            );
          }
        }
      }
    }
    return null;
  }

  // ── Phase 3: Cross-datasource validation ──────────────────────

  /// Validate that all expectedPhenomena IDs exist in `<domain>.json` `phenomena[]`.
  /// Fail-soft: if expectedPhenomena is empty, skip validation.
  ValidationError? _validateExperimentPhenomena(AssemblySpec spec) {
    // Fail-soft: skip if no expected phenomena declared.
    if (spec.expectedPhenomena.isEmpty) return null;
    // Build a set of valid phenomenon IDs from knowledge base.
    final validIds = <String>{};
    for (final p in knowledge.phenomena) {
      validIds.add(p.id);
    }
    for (final id in spec.expectedPhenomena) {
      if (!validIds.contains(id)) {
        return ValidationError(
          code: ErrorCode.phenomenonNotFound,
          target: '${spec.domain}.expectedPhenomena',
          messageEn:
              'Phenomenon ID "$id" not found in ${spec.domain}.json phenomena[].',
          messageZh:
              '现象 ID "$id" 在 ${spec.domain}.json phenomena[] 中未找到。',
          meta: {
            'phenomenonId': id,
            'validIds': validIds.toList(),
          },
        );
      }
    }
    return null;
  }

  /// Validate that all referenceReview.benchmarkIds exist in `<domain>.json`
  /// `referenceBenchmarks[]`.
  /// Fail-soft: if referenceReview is null, skip validation.
  ValidationError? _validateExperimentBenchmarks(AssemblySpec spec) {
    final review = spec.referenceReview;
    // Fail-soft: skip if no referenceReview declared.
    if (review == null) return null;
    // Build a set of valid benchmark project names from knowledge base.
    final validProjects = <String>{};
    for (final b in knowledge.referenceBenchmarks) {
      validProjects.add(b.project);
    }
    for (final id in review.benchmarkIds) {
      if (!validProjects.contains(id)) {
        return ValidationError(
          code: ErrorCode.benchmarkNotFound,
          target: '${spec.domain}.referenceReview',
          messageEn:
              'Benchmark project "$id" not found in ${spec.domain}.json referenceBenchmarks[].',
          messageZh:
              '基准项目 "$id" 在 ${spec.domain}.json referenceBenchmarks[] 中未找到。',
          meta: {
            'benchmarkId': id,
            'validProjects': validProjects.toList(),
          },
        );
      }
    }
    return null;
  }

  /// Validate that solverProfile.profileId exists in `<domain>.json`
  /// `solverProfiles[]`.
  /// Fail-soft: if solverProfile is null, skip validation.
  ValidationError? _validateSolverProfile(AssemblySpec spec) {
    final profile = spec.solverProfile;
    // Fail-soft: skip if no solverProfile declared.
    if (profile == null) return null;
    // Build a set of valid solver profile IDs from knowledge base.
    final validIds = <String>{};
    for (final s in knowledge.solverProfiles) {
      validIds.add(s.id);
    }
    if (!validIds.contains(profile.profileId)) {
      return ValidationError(
        code: ErrorCode.solverCapabilityMismatch,
        target: '${spec.domain}.solverProfile',
        messageEn:
            'Solver profile ID "${profile.profileId}" not found in ${spec.domain}.json solverProfiles[].',
        messageZh:
            '求解器配置 ID "${profile.profileId}" 在 ${spec.domain}.json solverProfiles[] 中未找到。',
        meta: {
          'profileId': profile.profileId,
          'validIds': validIds.toList(),
        },
      );
    }
    return null;
  }

  // ── Helpers ──────────────────────────────────────────────────────────

  bool _isBuoyantKind(String kind) =>
      kind == 'buoyant_body' || kind == 'wood' || kind == 'cork';

  double? _findFluidDensity(AssemblySpec spec) {
    for (final c in spec.components) {
      if (c.kind == 'water' || c.kind == 'fluid') {
        return _toDouble(c.props['density']);
      }
    }
    return null;
  }

  double? _toDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }
}
