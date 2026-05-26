/// Global domain router — single source of truth for domain lookup.
///
/// Apps register their domains at startup (after factories warm up) and the
/// rest of the codebase resolves by name. Single instance is intentional
/// (DEC-2026-05-E): per-test reset goes through [clear].
library;

import '../contracts/domain.dart';

/// Domain registry + name → instance lookup.
class DomainRouter {
  /// Process-wide singleton.
  static final DomainRouter instance = DomainRouter._();

  final Map<String, IDomain> _domains = <String, IDomain>{};

  DomainRouter._();

  /// Register [domain]. Throws [StateError] if a domain with the same name
  /// is already registered (re-registration is almost always a bug — caller
  /// should call [clear] first if intentional).
  void register(IDomain domain) {
    if (_domains.containsKey(domain.name)) {
      throw StateError(
        'DomainRouter: domain "${domain.name}" is already registered.',
      );
    }
    _domains[domain.name] = domain;
  }

  /// Resolve [name] strictly. Throws [DomainNotRegisteredError] if missing.
  IDomain resolve(String name) {
    final found = _domains[name];
    if (found == null) {
      throw DomainNotRegisteredError(name, registeredDomains);
    }
    return found;
  }

  /// Soft resolve: returns null if [name] is not registered.
  ///
  /// Use this in callers that want to surface a friendly validation error
  /// instead of crashing (e.g. ExperimentProvider.loadAssembly).
  IDomain? tryResolve(String name) => _domains[name];

  /// Snapshot of registered domain names (insertion order).
  List<String> get registeredDomains =>
      List.unmodifiable(_domains.keys.toList(growable: false));

  /// Test-only: drop all registrations. Production code never calls this.
  void clear() => _domains.clear();
}
