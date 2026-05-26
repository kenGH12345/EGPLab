/// Domain-capability mixin: a domain opts in to "connection resolution"
/// by mixing this in. ExperimentProvider then checks
/// `if (domain is IConnectionConsumer)` and forwards resolved port pairs.
///
/// This avoids Provider depending on a concrete domain class
/// (e.g. CircuitDomain.connectionSystem.setConnections).
///
/// Contract:
/// - Called exactly once per `loadAssembly`, after entities are spawned
///   and BEFORE the first tick.
/// - Pairs are `(fromPortId, toPortId)` with fully resolved entity IDs
///   (e.g. `'1/positive'`). Domain must accept zero-length lists.
library;

mixin IConnectionConsumer {
  /// Receive resolved connection pairs from ExperimentProvider.
  ///
  /// Implementations typically forward to a domain-internal system
  /// (e.g. circuit's ConnectionSystem.setConnections).
  void onConnectionsResolved(List<(String, String)> connections);
}
