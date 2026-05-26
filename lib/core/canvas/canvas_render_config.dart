/// Canvas render configuration — pure data class loaded from domain knowledge JSON.
///
/// Holds canvas dimensions, zoom bounds, and domain-specific rendering
/// parameters (e.g. waterSurfaceY for buoyancy, pixelsPerMeter for lever).
/// All fields default to sensible values so `CanvasRenderConfig.fromJson({})`
/// never throws and callers can rely on `param(key, fallback)` for optional
/// entries.
library;

class CanvasRenderConfig {
  final double canvasWidth;
  final double canvasHeight;
  final double minScale;
  final double maxScale;
  final bool useFixedSize;
  final Map<String, double> params;

  static const _defaults = CanvasRenderConfig._(
    canvasWidth: 800,
    canvasHeight: 600,
    minScale: 0.2,
    maxScale: 4.0,
    useFixedSize: true,
    params: {},
  );

  const CanvasRenderConfig._({
    required this.canvasWidth,
    required this.canvasHeight,
    required this.minScale,
    required this.maxScale,
    required this.useFixedSize,
    required this.params,
  });

  factory CanvasRenderConfig({
    double? canvasWidth,
    double? canvasHeight,
    double? minScale,
    double? maxScale,
    bool? useFixedSize,
    Map<String, double>? params,
  }) =>
      CanvasRenderConfig._(
        canvasWidth: canvasWidth ?? _defaults.canvasWidth,
        canvasHeight: canvasHeight ?? _defaults.canvasHeight,
        minScale: minScale ?? _defaults.minScale,
        maxScale: maxScale ?? _defaults.maxScale,
        useFixedSize: useFixedSize ?? _defaults.useFixedSize,
        params: params ?? const {},
      );

  factory CanvasRenderConfig.fromJson(Map<String, dynamic> json) {
    final rawParams = json['params'];
    final parsedParams = <String, double>{};
    if (rawParams is Map) {
      for (final entry in rawParams.entries) {
        if (entry.value is num) {
          parsedParams[entry.key as String] = (entry.value as num).toDouble();
        }
      }
    }
    return CanvasRenderConfig._(
      canvasWidth: (json['canvasWidth'] as num?)?.toDouble() ?? _defaults.canvasWidth,
      canvasHeight: (json['canvasHeight'] as num?)?.toDouble() ?? _defaults.canvasHeight,
      minScale: (json['minScale'] as num?)?.toDouble() ?? _defaults.minScale,
      maxScale: (json['maxScale'] as num?)?.toDouble() ?? _defaults.maxScale,
      useFixedSize: json['useFixedSize'] as bool? ?? _defaults.useFixedSize,
      params: parsedParams,
    );
  }

  /// Typed accessor for a domain-specific parameter with fallback.
  double param(String key, double fallback) => params[key] ?? fallback;

  Map<String, dynamic> toJson() => {
        'canvasWidth': canvasWidth,
        'canvasHeight': canvasHeight,
        'minScale': minScale,
        'maxScale': maxScale,
        'useFixedSize': useFixedSize,
        if (params.isNotEmpty) 'params': params,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CanvasRenderConfig &&
          canvasWidth == other.canvasWidth &&
          canvasHeight == other.canvasHeight &&
          minScale == other.minScale &&
          maxScale == other.maxScale &&
          useFixedSize == other.useFixedSize &&
          _mapEquals(params, other.params);

  @override
  int get hashCode => Object.hash(
        canvasWidth,
        canvasHeight,
        minScale,
        maxScale,
        useFixedSize,
        Object.hashAllUnordered(params.entries),
      );

  static bool _mapEquals(Map<String, double> a, Map<String, double> b) {
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (a[key] != b[key]) return false;
    }
    return true;
  }
}
