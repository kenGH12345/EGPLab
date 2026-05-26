enum SnapshotChangeKind { added, removed, updated, unchanged }

class SnapshotDeltaEntry {
  final String key;
  final SnapshotChangeKind kind;

  const SnapshotDeltaEntry({required this.key, required this.kind});

  bool get isDirty => kind != SnapshotChangeKind.unchanged;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SnapshotDeltaEntry && other.key == key && other.kind == kind;

  @override
  int get hashCode => Object.hash(key, kind);
}

class SnapshotDelta {
  final List<SnapshotDeltaEntry> entries;

  SnapshotDelta(Iterable<SnapshotDeltaEntry> entries)
      : entries = List.unmodifiable(entries);

  const SnapshotDelta.empty() : entries = const [];

  bool get hasChanges => entries.any((entry) => entry.isDirty);

  bool isDirty(String key) => entries.any(
        (entry) => entry.key == key && entry.isDirty,
      );
}

abstract interface class DiffableRenderSnapshot<T> {
  SnapshotDelta diffFrom(T? previous);
}
