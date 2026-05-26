import 'package:egplab/core/services/domain_knowledge_model.dart';
import 'package:egplab/core/validation/material_property_registry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MaterialPropertyRegistry', () {
    test('initialize loads material properties from knowledge model', () {
      final knowledge = DomainKnowledgeModel(
        domain: 'physics',
        version: '1.0.0',
        formulas: [],
        constants: [],
        parameters: [],
        gates: [],
        antiPatterns: [],
        verifiedSources: [],
        limitations: [],
        phenomena: [],
        invariants: [],
        solverProfiles: [],
        materialProperties: [
          MaterialProperty(
            name: 'iron',
            density: 7874.0, // kg/m³
            densityUnit: 'kg/m³',
            description: 'A common metal',
            source: 'physics.json',
            sourceUrl: '',
          ),
          MaterialProperty(
            name: 'water',
            density: 1000.0, // kg/m³
            densityUnit: 'kg/m³',
            description: 'Pure water',
            source: 'physics.json',
            sourceUrl: '',
          ),
        ],
      );
      
      final registry = MaterialPropertyRegistry();
      registry.initialize(knowledge);
      
      expect(registry.has('iron'), isTrue);
      expect(registry.has('water'), isTrue);
      expect(registry.has('air'), isFalse);
    });
    
    test('initialize creates empty registry when no material properties', () {
      final knowledge = DomainKnowledgeModel(
        domain: 'physics',
        version: '1.0.0',
        formulas: [],
        constants: [],
        parameters: [],
        gates: [],
        antiPatterns: [],
        verifiedSources: [],
        limitations: [],
        phenomena: [],
        invariants: [],
        solverProfiles: [],
        materialProperties: [],
      );
      
      final registry = MaterialPropertyRegistry();
      registry.initialize(knowledge);
      
      expect(registry.getAllNames(), isEmpty);
    });
    
    test('initialize handles null material properties', () {
      final knowledge = DomainKnowledgeModel(
        domain: 'physics',
        version: '1.0.0',
        formulas: [],
        constants: [],
        parameters: [],
        gates: [],
        antiPatterns: [],
        verifiedSources: [],
        limitations: [],
        phenomena: [],
        invariants: [],
        solverProfiles: [],
      );
      
      final registry = MaterialPropertyRegistry();
      registry.initialize(knowledge);
      
      expect(registry.getAllNames(), isEmpty);
    });
    
    test('get finds material by case-insensitive name', () {
      final knowledge = DomainKnowledgeModel(
        domain: 'physics',
        version: '1.0.0',
        formulas: [],
        constants: [],
        parameters: [],
        gates: [],
        antiPatterns: [],
        verifiedSources: [],
        limitations: [],
        phenomena: [],
        invariants: [],
        solverProfiles: [],
        materialProperties: [
          MaterialProperty(
            name: 'Iron',
            density: 7874.0,
            densityUnit: 'kg/m³',
            description: 'Metal',
            source: 'physics.json',
            sourceUrl: '',
          ),
        ],
      );
      
      final registry = MaterialPropertyRegistry();
      registry.initialize(knowledge);
      
      expect(registry.get('iron'), isNotNull);
      expect(registry.get('IRON'), isNotNull);
      expect(registry.get('Iron'), isNotNull);
    });
    
    test('get returns null for unknown material', () {
      final knowledge = DomainKnowledgeModel(
        domain: 'physics',
        version: '1.0.0',
        formulas: [],
        constants: [],
        parameters: [],
        gates: [],
        antiPatterns: [],
        verifiedSources: [],
        limitations: [],
        phenomena: [],
        invariants: [],
        solverProfiles: [],
        materialProperties: [
          MaterialProperty(
            name: 'iron',
            density: 7874.0,
            densityUnit: 'kg/m³',
            description: 'Metal',
            source: 'physics.json',
            sourceUrl: '',
          ),
        ],
      );
      
      final registry = MaterialPropertyRegistry();
      registry.initialize(knowledge);
      
      expect(registry.get('unknown'), isNull);
      expect(registry.get(''), isNull);
    });
    
    test('getDensity returns density value', () {
      final knowledge = DomainKnowledgeModel(
        domain: 'physics',
        version: '1.0.0',
        formulas: [],
        constants: [],
        parameters: [],
        gates: [],
        antiPatterns: [],
        verifiedSources: [],
        limitations: [],
        phenomena: [],
        invariants: [],
        solverProfiles: [],
        materialProperties: [
          MaterialProperty(
            name: 'water',
            density: 1000.0,
            densityUnit: 'kg/m³',
            description: 'Liquid',
            source: 'physics.json',
            sourceUrl: '',
          ),
        ],
      );
      
      final registry = MaterialPropertyRegistry();
      registry.initialize(knowledge);
      
      expect(registry.getDensity('water'), equals(1000.0));
      expect(registry.getDensity('unknown'), isNull);
    });
    
    test('getDensityWithUnit returns density with unit', () {
      final knowledge = DomainKnowledgeModel(
        domain: 'physics',
        version: '1.0.0',
        formulas: [],
        constants: [],
        parameters: [],
        gates: [],
        antiPatterns: [],
        verifiedSources: [],
        limitations: [],
        phenomena: [],
        invariants: [],
        solverProfiles: [],
        materialProperties: [
          MaterialProperty(
            name: 'water',
            density: 1000.0,
            densityUnit: 'kg/m³',
            description: 'Liquid',
            source: 'physics.json',
            sourceUrl: '',
          ),
        ],
      );
      
      final registry = MaterialPropertyRegistry();
      registry.initialize(knowledge);
      
      final result = registry.getDensityWithUnit('water');
      expect(result, isNotNull);
      expect(result!.$1, equals(1000.0));
      expect(result.$2, equals('kg/m³'));
      expect(registry.getDensityWithUnit('unknown'), isNull);
    });
    
    test('validateMaterialDensity checks density ranges', () {
      final knowledge = DomainKnowledgeModel(
        domain: 'physics',
        version: '1.0.0',
        formulas: [],
        constants: [],
        parameters: [],
        gates: [],
        antiPatterns: [],
        verifiedSources: [],
        limitations: [],
        phenomena: [],
        invariants: [],
        solverProfiles: [],
        materialProperties: [
          MaterialProperty(
            name: 'water',
            density: 1000.0,
            densityUnit: 'kg/m³',
            description: 'Liquid',
            source: 'physics.json',
            sourceUrl: '',
          ),
        ],
      );
      
      final registry = MaterialPropertyRegistry();
      registry.initialize(knowledge);
      
      expect(registry.validateMaterialDensity('water'), isTrue);
      expect(registry.validateMaterialDensity('water', min: 900.0), isTrue);
      expect(registry.validateMaterialDensity('water', max: 1100.0), isTrue);
      expect(registry.validateMaterialDensity('water', min: 1100.0), isFalse);
      expect(registry.validateMaterialDensity('water', max: 900.0), isFalse);
      expect(registry.validateMaterialDensity('unknown'), isFalse);
    });
    
    test('getRecommendedDensityRange returns reasonable range', () {
      final registry = MaterialPropertyRegistry();
      final range = registry.getRecommendedDensityRange();
      
      expect(range.$1, lessThan(range.$2));
      expect(range.$1, greaterThan(0.0));
    });
    
    test('getSimilarMaterials finds similar density materials', () {
      final knowledge = DomainKnowledgeModel(
        domain: 'physics',
        version: '1.0.0',
        formulas: [],
        constants: [],
        parameters: [],
        gates: [],
        antiPatterns: [],
        verifiedSources: [],
        limitations: [],
        phenomena: [],
        invariants: [],
        solverProfiles: [],
        materialProperties: [
          MaterialProperty(
            name: 'iron',
            density: 7874.0,
            densityUnit: 'kg/m³',
            description: 'Metal',
            source: 'physics.json',
            sourceUrl: '',
          ),
          MaterialProperty(
            name: 'steel',
            density: 7850.0,
            densityUnit: 'kg/m³',
            description: 'Alloy',
            source: 'physics.json',
            sourceUrl: '',
          ),
          MaterialProperty(
            name: 'water',
            density: 1000.0,
            densityUnit: 'kg/m³',
            description: 'Liquid',
            source: 'physics.json',
            sourceUrl: '',
          ),
        ],
      );
      
      final registry = MaterialPropertyRegistry();
      registry.initialize(knowledge);
      
      final similar = registry.getSimilarMaterials('iron', 10.0);
      expect(similar, contains('steel'));
      expect(similar, isNot(contains('water')));
      
      final noSimilar = registry.getSimilarMaterials('unknown', 10.0);
      expect(noSimilar, isEmpty);
    });
    
    test('MaterialProperty equality works correctly', () {
      final prop1 = MaterialProperty(
        name: 'iron',
        density: 7874.0,
        densityUnit: 'kg/m³',
        description: 'Metal',
        source: 'physics.json',
        sourceUrl: '',
      );
      
      final prop2 = MaterialProperty(
        name: 'iron',
        density: 7874.0,
        densityUnit: 'kg/m³',
        description: 'Metal',
        source: 'physics.json',
        sourceUrl: '',
      );
      
      final prop3 = MaterialProperty(
        name: 'iron',
        density: 7875.0, // Different density
        densityUnit: 'kg/m³',
        description: 'Metal',
        source: 'physics.json',
        sourceUrl: '',
      );
      
      expect(prop1, equals(prop2));
      expect(prop1.hashCode, equals(prop2.hashCode));
      expect(prop1, isNot(equals(prop3)));
    });
    
    test('MaterialProperty toString returns readable format', () {
      final prop = MaterialProperty(
        name: 'iron',
        density: 7874.0,
        densityUnit: 'kg/m³',
        description: 'A common metal',
        source: 'physics.json',
        sourceUrl: 'https://example.com',
      );
      
      expect(prop.toString(), contains('iron'));
      expect(prop.toString(), contains('7874.0'));
      expect(prop.toString(), contains('physics.json'));
    });
    
    test('MaterialProperty.fromJson and toJson work correctly', () {
      final json = {
        'name': 'copper',
        'density': 8960.0,
        'densityUnit': 'kg/m³',
        'description': 'Conductive metal',
        'source': 'materials.json',
        'sourceUrl': 'https://example.com/copper',
      };
      
      final prop = MaterialProperty.fromJson(json);
      expect(prop.name, equals('copper'));
      expect(prop.density, equals(8960.0));
      expect(prop.densityUnit, equals('kg/m³'));
      
      final roundTrip = prop.toJson();
      expect(roundTrip, equals(json));
    });
  });
}