// Phase 3 integration test — verifies cross-datasource validation.
//
// Run: flutter test test/phase3_validator_test.dart

// ignore_for_file: avoid_print
import 'package:flutter_test/flutter_test.dart';
import 'package:egplab/core/contracts/assembly.dart';
import 'package:egplab/core/contracts/validation.dart';
import 'package:egplab/core/services/domain_knowledge_loader.dart';
import 'package:egplab/core/services/domain_knowledge_model.dart';
import 'package:egplab/core/services/knowledge_backed_validator.dart';

/// Build a minimal AssemblySpec with overridable Phase3 fields.
AssemblySpec _buildSpec({
  String domain = 'buoyancy',
  List<String> expectedPhenomena = const [],
  ReferenceReview? referenceReview,
  ExperimentSolverProfile? solverProfile,
}) =>
    AssemblySpec(
      domain: domain,
      components: [], // mutable list — tests inject ComponentDecl via .add()
      connections: [],      expectedPhenomena: expectedPhenomena,
      referenceReview: referenceReview,
      solverProfile: solverProfile,
    );

void main() {
  // Initialize Flutter binding so that rootBundle works in tests.
  TestWidgetsFlutterBinding.ensureInitialized();

  late DomainKnowledgeModel knowledge;
  late KnowledgeBackedValidator validator;

  setUpAll(() async {
    // Load buoyancy domain from physics.json (which contains multiple domains)
    await DomainKnowledgeLoader.loadAllFromFile('physics');
    knowledge = await DomainKnowledgeLoader.load('buoyancy');
    validator = KnowledgeBackedValidator(knowledge);
  });

  // Reset cache between tests to avoid cross-test contamination
  tearDownAll(() {
    DomainKnowledgeLoader.clearCache();
  });

  // ── Scenario 1: bad phenomenon ID ────────────────────────────────
  test('Scenario 1 – bad phenomenon ID → phenomenonNotFound', () {
    final spec = _buildSpec(
      expectedPhenomena: ['PH-B1', 'NO-SUCH-PH'],
      referenceReview: ReferenceReview(
        benchmarkIds: ['PhET Buoyancy Simulation'],
        reviewNoteZh: 'test',
      ),
      solverProfile: ExperimentSolverProfile(profileId: 'SOLVER-B1'),
    );
    final result = validator.validate(spec);
    final found = result.errors.any(
      (e) => e.code == ErrorCode.phenomenonNotFound,
    );
    expect(found, isTrue,
        reason: 'should detect invalid phenomenon ID');
  });

  // ── Scenario 2: bad benchmark ID ──────────────────────────────────
  test('Scenario 2 – bad benchmark ID → benchmarkNotFound', () {
    final spec = _buildSpec(
      expectedPhenomena: ['PH-B1'],
      referenceReview: ReferenceReview(
        benchmarkIds: ['PhET Buoyancy Simulation', 'NO-SUCH-BENCHMARK'],
        reviewNoteZh: 'test',
      ),
      solverProfile: ExperimentSolverProfile(profileId: 'SOLVER-B1'),
    );
    final result = validator.validate(spec);
    final found = result.errors.any(
      (e) => e.code == ErrorCode.benchmarkNotFound,
    );
    expect(found, isTrue,
        reason: 'should detect invalid benchmark ID');
  });

  // ── Scenario 3: bad solver profile ID ─────────────────────────────
  test('Scenario 3 – bad solver profile ID → solverCapabilityMismatch', () {
    final spec = _buildSpec(
      expectedPhenomena: ['PH-B1'],
      referenceReview: ReferenceReview(
        benchmarkIds: ['PhET Buoyancy Simulation'],
        reviewNoteZh: 'test',
      ),
      solverProfile: ExperimentSolverProfile(
        profileId: 'NO-SUCH-SOLVER',
      ),
    );
    final result = validator.validate(spec);
    final found = result.errors.any(
      (e) => e.code == ErrorCode.solverCapabilityMismatch,
    );
    expect(found, isTrue,
        reason: 'should detect invalid solver profile ID');
  });

  // ── Scenario 4: all correct IDs ───────────────────────────────────
  test('Scenario 4 – all correct IDs → isValid == true', () {
    final spec = _buildSpec(
      expectedPhenomena: ['PH-B1', 'PH-B2', 'PH-B5'],
      referenceReview: ReferenceReview(
        benchmarkIds: [
          'PhET Buoyancy Simulation',
          '人教版八年级下册 §10.1 浮力',
        ],
        reviewNoteZh: '基础浮力现象观察',
      ),
      solverProfile: ExperimentSolverProfile(profileId: 'SOLVER-B1'),
    );
    final result = validator.validate(spec);
    expect(result.isValid, isTrue,
        reason: 'all Phase3 references should be valid');
  });

  // ── Scenario 5: legacy spec (no Phase3 fields) ────────────────────
  test('Scenario 5 – legacy spec (no Phase3 fields) → isValid == true', () {
    final spec = _buildSpec(); // all Phase3 fields = null / empty
    final result = validator.validate(spec);
    expect(result.isValid, isTrue,
        reason: 'legacy spec without Phase3 fields must still be valid');
  });

  // ── Oscillator domain tests ──────────────────────────────────────────

  group('Oscillator anti-patterns', () {
    setUpAll(() async {
      await DomainKnowledgeLoader.loadAllFromFile('physics');
      knowledge = await DomainKnowledgeLoader.load('oscillator');
      validator = KnowledgeBackedValidator(knowledge);
    });

    test('Scenario 6 – Anti-S1: F = kx without minus sign → incorrectFormulaSymbol',
        () {
      final spec = _buildSpec(
        domain: 'oscillator',
        expectedPhenomena: ['PH-O1'],
        referenceReview: ReferenceReview(
          benchmarkIds: ['PhET Masses and Springs Simulation'],
          reviewNoteZh: 'test',
        ),
        solverProfile: ExperimentSolverProfile(profileId: 'SOLVER-R1'),
      );
      // Inject anti-pattern: formula with F = kx (missing minus)
      spec.components.add(ComponentDecl(
        id: 'spring-1',
        kind: 'spring',
        props: {'formula': 'F = kx'},
      ));
      final result = validator.validate(spec);
      final found = result.errors.any(
        (e) => e.code == ErrorCode.incorrectFormulaSymbol,
      );
      expect(found, isTrue,
          reason: 'should detect F = kx without minus sign');
    });

    test('Scenario 7 – Anti-S2: a = -(m/k)*x inverted ratio → incorrectFormulaSymbol',
        () {
      final spec = _buildSpec(
        domain: 'oscillator',
        expectedPhenomena: ['PH-O1'],
        referenceReview: ReferenceReview(
          benchmarkIds: ['PhET Masses and Springs Simulation'],
          reviewNoteZh: 'test',
        ),
        solverProfile: ExperimentSolverProfile(profileId: 'SOLVER-R1'),
      );
      spec.components.add(ComponentDecl(
        id: 'spring-1',
        kind: 'spring',
        props: {'formula': 'a = -(m/k)*x'},
      ));
      final result = validator.validate(spec);
      final found = result.errors.any(
        (e) => e.code == ErrorCode.incorrectFormulaSymbol,
      );
      expect(found, isTrue,
          reason: 'should detect inverted ratio m/k instead of k/m');
    });

    test('Scenario 8 – Anti-S3: period depends on amplitude → commonSenseViolation',
        () {
      final spec = _buildSpec(
        domain: 'oscillator',
        expectedPhenomena: ['PH-O1'],
        referenceReview: ReferenceReview(
          benchmarkIds: ['PhET Masses and Springs Simulation'],
          reviewNoteZh: 'test',
        ),
        solverProfile: ExperimentSolverProfile(profileId: 'SOLVER-R1'),
      );
      spec.components.add(ComponentDecl(
        id: 'spring-1',
        kind: 'spring',
        props: {'formula': 'T = 2*pi*sqrt(m/k)*A'},
      ));
      final result = validator.validate(spec);
      final found = result.errors.any(
        (e) => e.code == ErrorCode.commonSenseViolation,
      );
      expect(found, isTrue,
          reason: 'should detect period-amplitude dependency violating isochronism');
    });

    test('Scenario 9 – Anti-S4: energy drift → commonSenseViolation', () {
      final spec = _buildSpec(
        domain: 'oscillator',
        expectedPhenomena: ['PH-O1'],
        referenceReview: ReferenceReview(
          benchmarkIds: ['PhET Masses and Springs Simulation'],
          reviewNoteZh: 'test',
        ),
        solverProfile: ExperimentSolverProfile(profileId: 'SOLVER-R1'),
      );
      spec.components.add(ComponentDecl(
        id: 'spring-1',
        kind: 'spring',
        props: {'formula': 'E(t) = E0 + drift*t'},
      ));
      final result = validator.validate(spec);
      final found = result.errors.any(
        (e) => e.code == ErrorCode.commonSenseViolation,
      );
      expect(found, isTrue,
          reason: 'should detect energy drift in undamped SHM');
    });
  });

  group('Oscillator gates', () {
    setUpAll(() async {
      await DomainKnowledgeLoader.loadAllFromFile('physics');
      knowledge = await DomainKnowledgeLoader.load('oscillator');
      validator = KnowledgeBackedValidator(knowledge);
    });

    test('Scenario 10 – CS-S1: k <= 0 → commonSenseViolation', () {
      final spec = _buildSpec(
        domain: 'oscillator',
        expectedPhenomena: ['PH-O1'],
        referenceReview: ReferenceReview(
          benchmarkIds: ['PhET Masses and Springs Simulation'],
          reviewNoteZh: 'test',
        ),
        solverProfile: ExperimentSolverProfile(profileId: 'SOLVER-R1'),
      );
      spec.components.add(ComponentDecl(
        id: 'spring-1',
        kind: 'spring',
        props: {'springConstant': '-5'},
      ));
      final result = validator.validate(spec);
      final found = result.errors.any(
        (e) => e.code == ErrorCode.commonSenseViolation,
      );
      expect(found, isTrue,
          reason: 'should detect negative spring constant');
    });

    test('Scenario 11 – CS-S2: m <= 0 → commonSenseViolation', () {
      final spec = _buildSpec(
        domain: 'oscillator',
        expectedPhenomena: ['PH-O1'],
        referenceReview: ReferenceReview(
          benchmarkIds: ['PhET Masses and Springs Simulation'],
          reviewNoteZh: 'test',
        ),
        solverProfile: ExperimentSolverProfile(profileId: 'SOLVER-R1'),
      );
      spec.components.add(ComponentDecl(
        id: 'mass-1',
        kind: 'mass_block',
        props: {'mass': '0'},
      ));
      final result = validator.validate(spec);
      final found = result.errors.any(
        (e) => e.code == ErrorCode.commonSenseViolation,
      );
      expect(found, isTrue,
          reason: 'should detect zero or negative mass');
    });

    test('Scenario 12 – oscillator with valid IDs → isValid == true', () {
      final spec = _buildSpec(
        domain: 'oscillator',
        expectedPhenomena: ['PH-O1', 'PH-O2', 'PH-O3', 'PH-O4'],
        referenceReview: ReferenceReview(
          benchmarkIds: [
            'PhET Masses and Springs Simulation',
            '人教版选择性必修1 §2.1 简谐运动',
          ],
          reviewNoteZh: '简谐运动基础验证',
        ),
        solverProfile: ExperimentSolverProfile(profileId: 'SOLVER-O1'),
      );
      final result = validator.validate(spec);
      if (!result.isValid) {
        print('DEBUG Scenario 12 errors:');
        for (final e in result.errors) {
          print('  - [${e.code}] ${e.target}: ${e.messageEn}');
        }
      }
      expect(result.isValid, isTrue,
          reason: 'all oscillator Phase3 references should be valid');
    });
  });

  group('Oscillator fail-soft logic', () {
    setUpAll(() async {
      await DomainKnowledgeLoader.loadAllFromFile('physics');
      knowledge = await DomainKnowledgeLoader.load('oscillator');
      validator = KnowledgeBackedValidator(knowledge);
    });

    test('Scenario 13 – legacy oscillator spec (no Phase3 fields) → isValid == true',
        () {
      final spec = _buildSpec(domain: 'oscillator');
      final result = validator.validate(spec);
      expect(result.isValid, isTrue,
          reason: 'legacy oscillator spec without Phase3 fields must still be valid');
    });
  });
}
