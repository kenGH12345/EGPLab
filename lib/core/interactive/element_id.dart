import 'package:flutter/foundation.dart';

/// Immutable identifier for an interactive element within a specific domain.
/// [domain] must be unique globally (managed by DomainRegistry).
/// [localId] must be unique within the domain.
@immutable
class ElementId {
  final String domain;
  final String localId;

  const ElementId({required this.domain, required this.localId});

  String get fullId => '$domain:$localId';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ElementId &&
          runtimeType == other.runtimeType &&
          domain == other.domain &&
          localId == other.localId;

  @override
  int get hashCode => Object.hash(domain, localId);

  @override
  String toString() => 'ElementId($fullId)';
}
