import 'dart:ui';

class ForceVectorSnapshot {
  final String id;
  final Offset from;
  final Offset to;
  final double magnitudeN;
  final String label;
  final Color color;

  const ForceVectorSnapshot({
    required this.id,
    required this.from,
    required this.to,
    required this.magnitudeN,
    required this.label,
    required this.color,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ForceVectorSnapshot &&
          id == other.id &&
          from == other.from &&
          to == other.to &&
          magnitudeN == other.magnitudeN &&
          label == other.label &&
          color == other.color;

  @override
  int get hashCode => Object.hash(id, from, to, magnitudeN, label, color);
}

class ForceAnalysisResource {
  final List<ForceVectorSnapshot> vectors;

  ForceAnalysisResource(Iterable<ForceVectorSnapshot> vectors)
      : vectors = List.unmodifiable(vectors);

  const ForceAnalysisResource.empty() : vectors = const [];

  bool get isEmpty => vectors.isEmpty;
}
