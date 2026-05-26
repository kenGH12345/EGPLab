import 'package:flutter_test/flutter_test.dart';
import 'package:egplab/core/canvas/canvas.dart';
import 'package:egplab/domains/buoyancy/canvas/buoyancy_render_snapshot.dart';
import 'package:egplab/domains/buoyancy/ecs/buoyancy_components.dart';

void main() {
  BuoyancyRenderSnapshot snapshot(List<BuoyantBodySnapshot> bodies) {
    return BuoyancyRenderSnapshot(
      waterSurfaceY: 200,
      bodies: bodies,
      sceneConfig: const BuoyancySceneConfig(),
    );
  }

  const body1 = BuoyantBodySnapshot(
    id: 1,
    position: Offset(10, 10),
    buoyantForce: 1,
    weight: 2,
    verticalState: 'floating',
  );
  const body1Moved = BuoyantBodySnapshot(
    id: 1,
    position: Offset(10, 20),
    buoyantForce: 1,
    weight: 2,
    verticalState: 'floating',
  );
  const body2 = BuoyantBodySnapshot(
    id: 2,
    position: Offset(30, 30),
    buoyantForce: 3,
    weight: 4,
    verticalState: 'sinking',
  );

  test('null previous marks all bodies added', () {
    final delta = snapshot([body1]).diffFrom(null);

    expect(delta.hasChanges, isTrue);
    expect(delta.entries.single.kind, SnapshotChangeKind.added);
    expect(delta.isDirty('body/1'), isTrue);
  });

  test('diff reports updated, added, removed, and unchanged keys', () {
    final previous = snapshot([body1, body2]);
    final current = snapshot([body1Moved]);

    final delta = current.diffFrom(previous);

    expect(
      delta.entries,
      contains(const SnapshotDeltaEntry(key: 'body/1', kind: SnapshotChangeKind.updated)),
    );
    expect(
      delta.entries,
      contains(const SnapshotDeltaEntry(key: 'body/2', kind: SnapshotChangeKind.removed)),
    );
  });

  test('identical body is unchanged', () {
    final previous = snapshot([body1]);
    final current = snapshot([body1]);

    final delta = current.diffFrom(previous);

    expect(delta.entries.single.kind, SnapshotChangeKind.unchanged);
    expect(delta.hasChanges, isFalse);
  });

  test('empty SnapshotDelta has no changes and isDirty returns false for any key', () {
    const delta = SnapshotDelta.empty();

    expect(delta.hasChanges, isFalse);
    expect(delta.entries, isEmpty);
    expect(delta.isDirty('body/1'), isFalse);
    expect(delta.isDirty('nonexistent'), isFalse);
  });

  test('SnapshotDeltaEntry isDirty is false for unchanged kind', () {
    const entry = SnapshotDeltaEntry(key: 'body/1', kind: SnapshotChangeKind.unchanged);
    expect(entry.isDirty, isFalse);
  });

  test('SnapshotDeltaEntry isDirty is true for added/removed/updated', () {
    for (final kind in [
      SnapshotChangeKind.added,
      SnapshotChangeKind.removed,
      SnapshotChangeKind.updated,
    ]) {
      final entry = SnapshotDeltaEntry(key: 'body/1', kind: kind);
      expect(entry.isDirty, isTrue, reason: kind.toString());
    }
  });

  test('SnapshotDeltaEntry equality and hashCode work', () {
    const a = SnapshotDeltaEntry(key: 'body/1', kind: SnapshotChangeKind.updated);
    const b = SnapshotDeltaEntry(key: 'body/1', kind: SnapshotChangeKind.updated);
    const c = SnapshotDeltaEntry(key: 'body/1', kind: SnapshotChangeKind.added);

    expect(a, equals(b));
    expect(a.hashCode, equals(b.hashCode));
    expect(a, isNot(equals(c)));
  });

  test('isDirty returns false for key not present in entries', () {
    final delta = snapshot([body1]).diffFrom(null);

    expect(delta.isDirty('body/1'), isTrue);
    expect(delta.isDirty('body/999'), isFalse);
  });
}
