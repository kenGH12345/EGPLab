library;

import '../contracts/common_sense_validator.dart';
import '../services/domain_knowledge_loader.dart';
import '../services/knowledge_backed_validator.dart';

/// Central registry for per-domain common-sense validators.
///
/// Validators must be [register]ed or [preloadFromAssets] loaded **before**
/// any experiment is assembled. This keeps [ExperimentProvider.loadAssembly]
/// synchronous and avoids rootBundle access during test or runtime.
///
/// Usage in app startup (e.g., main.dart):
///   await CommonSenseValidatorRegistry.preloadFromAssets('physics');
///
/// Usage in tests (skip asset loading):
///   CommonSenseValidatorRegistry.register('physics', MyTestValidator());
class CommonSenseValidatorRegistry {
  static final Map<String, ICommonSenseValidator> _validators = {};

  /// Register a custom Dart validator for [domain].
  static void register(String domain, ICommonSenseValidator validator) {
    _validators[domain] = validator;
  }

  /// Pre-load a JSON knowledge base from `assets/knowledge/<fileName>.json`
  /// and register a [KnowledgeBackedValidator] for every sub-domain found.
  ///
  /// For a multi-domain wrapper (e.g. `physics.json` with `domains` map),
  /// a validator is registered under each sub-domain key (buoyancy, lever,
  /// optics_reflection, circuit_series). For a bare domain object, a single
  /// validator is registered under [fileName].
  ///
  /// Call once during app initialization.
  static Future<void> preloadFromAssets(String fileName) async {
    await DomainKnowledgeLoader.loadAllFromFile(fileName);

    for (final domain in DomainKnowledgeLoader.loadedDomains) {
      if (!_validators.containsKey(domain)) {
        final knowledge = await DomainKnowledgeLoader.load(domain);
        register(domain, KnowledgeBackedValidator(knowledge));
      }
    }
  }

  /// Synchronous lookup. Returns `null` if no validator was registered.
  static ICommonSenseValidator? resolve(String domain) => _validators[domain];

  /// Whether a validator exists for [domain].
  static bool hasValidator(String domain) => _validators.containsKey(domain);

  /// Reset (test-only).
  static void clear() => _validators.clear();
}
