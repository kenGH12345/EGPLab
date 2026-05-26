import 'package:egplab/core/services/domain_knowledge_model.dart';

/// Material property registry that provides material property data
/// from physics.json materialProperties array.
class MaterialPropertyRegistry {
  final Map<String, MaterialProperty> _properties = {};
  bool _initialized = false;

  /// Initialize registry from DomainKnowledgeModel
  void initialize(DomainKnowledgeModel knowledge) {
    if (_initialized) return;

    final materialProperties = knowledge.materialProperties;
    if (materialProperties != null) {
      for (final prop in materialProperties) {
        _properties[prop.name.toLowerCase()] = prop;
      }
    }

    _initialized = true;
  }

  /// Get material property by name (case-insensitive)
  MaterialProperty? get(String materialName) {
    if (!_initialized) {
      throw StateError(
          'MaterialPropertyRegistry not initialized. Call initialize() first.');
    }
    return _properties[materialName.toLowerCase()];
  }

  /// Check if material exists in registry
  bool has(String materialName) {
    if (!_initialized) {
      throw StateError(
          'MaterialPropertyRegistry not initialized. Call initialize() first.');
    }
    return _properties.containsKey(materialName.toLowerCase());
  }

  /// Get all registered material names
  List<String> getAllNames() {
    if (!_initialized) {
      throw StateError(
          'MaterialPropertyRegistry not initialized. Call initialize() first.');
    }
    return _properties.keys.toList();
  }

  /// Get density for material in SI units (kg/m3)
  double? getDensity(String materialName) {
    final prop = get(materialName);
    return prop?.density;
  }

  /// Get density with unit information
  (double, String)? getDensityWithUnit(String materialName) {
    final prop = get(materialName);
    if (prop == null) return null;
    return (prop.density, prop.densityUnit);
  }

  /// Validate material density is within typical range
  /// Returns true if density is positive and within reasonable bounds
  bool validateMaterialDensity(String materialName, {double? min, double? max}) {
    final density = getDensity(materialName);
    if (density == null) return false;
    if (density <= 0) return false;
    if (min != null && density < min) return false;
    if (max != null && density > max) return false;
    return true;
  }

  /// Get recommended density range for experiments
  /// Returns [min, max] range for common school experiments
  (double, double) getRecommendedDensityRange() {
    // Common range for school physics experiments
    return (200.0, 9000.0); // From cork to iron
  }

  /// Get similar materials within density tolerance
  List<String> getSimilarMaterials(String materialName, double tolerancePercent) {
    final baseDensity = getDensity(materialName);
    if (baseDensity == null) return [];

    final lowerBound = baseDensity * (1 - tolerancePercent / 100);
    final upperBound = baseDensity * (1 + tolerancePercent / 100);

    return _properties.entries
        .where((entry) {
          final density = entry.value.density;
          return density >= lowerBound && density <= upperBound;
        })
        .map((entry) => entry.value.name)
        .toList();
  }
}

/// Material property data model
class MaterialProperty {
  final String name;
  final double density;
  final String densityUnit;
  final String description;
  final String source;
  final String sourceUrl;

  MaterialProperty({
    required this.name,
    required this.density,
    required this.densityUnit,
    required this.description,
    required this.source,
    required this.sourceUrl,
  });

  factory MaterialProperty.fromJson(Map<String, dynamic> json) {
    return MaterialProperty(
      name: json['name'] as String,
      density: (json['density'] as num).toDouble(),
      densityUnit: json['densityUnit'] as String,
      description: json['description'] as String,
      source: json['source'] as String,
      sourceUrl: json['sourceUrl'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'density': density,
      'densityUnit': densityUnit,
      'description': description,
      'source': source,
      'sourceUrl': sourceUrl,
    };
  }

  @override
  String toString() {
    return 'MaterialProperty(name: $name, density: $density $densityUnit, source: $source)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! MaterialProperty) return false;
    return name == other.name &&
        density == other.density &&
        densityUnit == other.densityUnit &&
        description == other.description &&
        source == other.source &&
        sourceUrl == other.sourceUrl;
  }

  @override
  int get hashCode {
    return Object.hash(name, density, densityUnit, description, source, sourceUrl);
  }
}
