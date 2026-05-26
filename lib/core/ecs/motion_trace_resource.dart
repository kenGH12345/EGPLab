import 'dart:ui';

class MotionTracePoint {
  final Offset position;
  final int sequence;

  const MotionTracePoint({required this.position, required this.sequence});

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MotionTracePoint &&
          position == other.position &&
          sequence == other.sequence;

  @override
  int get hashCode => Object.hash(position, sequence);
}

class MotionTraceSeries {
  final String id;
  final List<MotionTracePoint> points;

  MotionTraceSeries({required this.id, required Iterable<MotionTracePoint> points})
      : points = List.unmodifiable(points);

  MotionTraceSeries append(
    Offset position, {
    required int maxPoints,
    double epsilon = 0.5,
  }) {
    final existing = points;
    if (existing.isNotEmpty && (existing.last.position - position).distance < epsilon) {
      return this;
    }

    final nextSequence = existing.isEmpty ? 0 : existing.last.sequence + 1;
    final updated = <MotionTracePoint>[
      ...existing,
      MotionTracePoint(position: position, sequence: nextSequence),
    ];
    final capped = updated.length > maxPoints
        ? updated.sublist(updated.length - maxPoints)
        : updated;
    return MotionTraceSeries(id: id, points: capped);
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! MotionTraceSeries || other.id != id || other.points.length != points.length) {
      return false;
    }
    for (var i = 0; i < points.length; i++) {
      if (points[i] != other.points[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(id, Object.hashAll(points));
}

class MotionTraceResource {
  static const int defaultMaxPoints = 64;

  final Map<String, MotionTraceSeries> seriesById;

  MotionTraceResource(Map<String, MotionTraceSeries> seriesById)
      : seriesById = Map.unmodifiable(seriesById);

  const MotionTraceResource.empty() : seriesById = const {};

  MotionTraceResource append(
    String seriesId,
    Offset position, {
    int maxPoints = defaultMaxPoints,
    double epsilon = 0.5,
  }) {
    final current = seriesById[seriesId] ?? MotionTraceSeries(id: seriesId, points: const []);
    final next = current.append(position, maxPoints: maxPoints, epsilon: epsilon);
    if (identical(next, current)) return this;
    return MotionTraceResource({...seriesById, seriesId: next});
  }
}
