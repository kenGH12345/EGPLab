# 架构设计：科学验证框架 T1-T5 落地优化（P0-P2）

> 生成时间：2026-05-25  
> 对应需求：`output/analysis.md`  
> 工作流会话：`wf-20260525044132.`

---

## 🧠 Architecture Reasoning

### Q1：核心质量属性是什么？
1. **可测试性（Testability）**：T2 和 T3 的测试必须能独立运行，不依赖外部资源（如文件系统、网络）
2. **可维护性（Maintainability）**：`_checkUnitCompatibility` 的实现应该清晰、可扩展，便于未来添加新单位类型
3. **向后兼容性（Backward Compatibility）**：ExperimentText 集成不能破坏现有 `ScientificScenarioTest` 的行为（必须支持回退到 `spec.expectedPhenomena`）

### Q2：硬约束有哪些？
1. 测试文件必须放在 `test/core/validation/` 目录下，遵循 Flutter 测试约定
2. 使用 `flutter test test/core/validation/xxx_test.dart` 命令运行测试
3. 不能修改 `UnitSystem` 和 `ScientificInvariantChecker` 的 public API（只能完善内部实现）
4. `_checkUnitCompatibility` 的签名必须与 `ValidationResult Function(AssemblySpec, DomainKnowledgeModel)` 兼容

### Q3：最简单的架构是什么？
**对于 T2 单元测试**：
- 创建 `test/core/validation/scientific_invariant_checker_test.dart`
- 直接导入 `package:egplab/core/validation/scientific_invariant_checker.dart`
- 使用 `test()` 和 `expect()` 测试所有 public static 方法
- 对于需要 `DomainKnowledgeModel` 的测试，创建最小化的 mock 数据

**对于 T3 单元测试**：
- 创建 `test/core/validation/unit_system_test.dart`
- 直接导入 `package:egplab/core/validation/unit_system.dart`
- 测试所有 public static 方法（`areCompatible`、`convert`、`checkDimensionalConsistency` 等）

**对于 _checkUnitCompatibility 实现**：
- 在 `ScientificInvariantChecker` 中添加私有方法 `_extractUnitFromProps`
- 在 `_checkUnitCompatibility` 中调用 `UnitSystem.areCompatible` 进行单位兼容性检查
- 返回 `ValidationResult.fail` with `ErrorCode.unitMismatch`（如果发现不兼容）

**对于 ExperimentText 集成**：
- 修改 `ScientificScenarioTest.testPhenomenonCorrectness`
- 优先从 `spec.metadata?.experimentText?.phenomena` 读取预期现象
- 回退到 `spec.expectedPhenomena`（向后兼容）

### Q4：可复用的现有模块有哪些？
1. **`UnitSystem.areCompatible`** — 用于单位兼容性检查
2. **`UnitSystem.SI_UNITS`** — 用于单位定义
3. **`DomainKnowledgeModel`** — 用于加载物理知识库（测试中用 mock 数据替代）
4. **`SpecMetadata.experimentText`** — 已存在的字段，用于承载 `ExperimentText`

### Q5：技术风险 TOP 3 及缓解措施？
1. **Risk 1**：`_parseCompoundDimension` 简化实现导致复合单位检查失败
   - **缓解**：在 `_checkUnitCompatibility` 中做基础解析（分子/分母分别检查维度）
2. **Risk 2**：`ExperimentText` 与 `expectedPhenomena` 数据不一致
   - **缓解**：添加一致性校验逻辑，如果不一致则发出警告（但不阻塞执行）
3. **Risk 3**：单元测试依赖 `DomainKnowledgeModel` 的构造函数
   - **缓解**：创建最小化的测试 fixture（固定测试数据），避免依赖外部文件

---

## 1. 组件设计（Component Design）

### 1.1 T2 单元测试组件

**文件路径**：`test/core/validation/scientific_invariant_checker_test.dart`

**职责**：
- 测试 `ScientificInvariantChecker.validateFormula` 方法
- 测试 `ScientificInvariantChecker.containsSymbol` 方法
- 测试 `ScientificInvariantChecker.extractUnitsFromExpression` 方法
- 测试 `ScientificInvariantChecker.checkInvariants` 方法

**接口**：
- 使用 Flutter `test` 包
- 每个测试方法对应一个 public static 方法
- 使用 `group()` 组织相关测试

**数据流**：
```
[Test Data] → [ScientificInvariantChecker.validateFormula] → [ValidationResult]
```

### 1.2 T3 单元测试组件

**文件路径**：`test/core/validation/unit_system_test.dart`

**职责**：
- 测试 `UnitSystem.areCompatible` 方法
- 测试 `UnitSystem.convert` 方法
- 测试 `UnitSystem.checkDimensionalConsistency` 方法
- 测试 `UnitSystem.getRecommendedUnit` 方法
- 测试 `UnitSystem.formatUnit` 方法
- 测试 `UnitSystem.getSIUnit` 方法

**接口**：
- 使用 Flutter `test` 包
- 每个测试方法对应一个 public static 方法
- 使用 `group()` 组织相关测试

**数据流**：
```
[Test Data] → [UnitSystem.areCompatible] → [bool]
```

### 1.3 _checkUnitCompatibility 完善

**文件路径**：`lib/core/validation/scientific_invariant_checker.dart`

**修改点**：
1. 完善 `_checkUnitCompatibility` 方法体（当前为空）
2. 添加私有方法 `_extractUnitFromProps`（从 `ComponentDecl.props` 中提取单位）

**算法**：
```
_for each component in spec.components:
  _for each (key, value) in component.props:
    _if value is String and matches r"^([0-9.]+)\s*([a-zA-Z°²³⁻¹²³]+)$":
      _unit = regex.group(2)
      _add to unitMap[component.id][key] = unit
    _else if key ends with "_unit":
      _unit = value
      _add to unitMap[component.id][key] = unit

_for each (componentId, props) in unitMap:
  _for each (propKey, unit) in props:
    _if unit is not compatible with expected unit for propKey:
      _return ValidationResult.fail(ErrorCode.unitMismatch, ...)

_return ValidationResult.pass()
```

### 1.4 ExperimentText 集成

**文件路径**：`lib/core/validation/scientific_scenario_test.dart`

**修改点**：
1. 修改 `testPhenomenonCorrectness` 方法，优先从 `spec.metadata?.experimentText?.phenomena` 读取预期现象
2. 回退到 `spec.expectedPhenomena`（向后兼容）

**伪代码**：
```dart
List<String> _getExpectedPhenomena(AssemblySpec spec) {
  // 优先使用 ExperimentText
  if (spec.metadata?.experimentText != null) {
    return spec.metadata!.experimentText!.phenomena;
  }
  // 回退到 expectedPhenomena
  return spec.expectedPhenomena;
}
```

### 1.5 边界条件检查完善

**文件路径**：`lib/core/validation/scientific_scenario_test.dart`

**修改点**：
1. 实现 `_checkComponentBoundaries` 方法
2. 检查组件数值属性是否在合理范围内（如密度 > 0，体积 > 0）

**合理范围定义**（可扩展）：
```dart
const Map<String, Map<String, double>> RANGE_LIMITS = {
  'density': {'min': 0.0, 'max': 100.0}, // g/cm³
  'volume': {'min': 0.0, 'max': 10000.0}, // cm³
  'mass': {'min': 0.0, 'max': 100000.0}, // g
  'length': {'min': 0.0, 'max': 1000.0}, // cm
};
```

### 1.6 视觉一致性检查完善

**文件路径**：`lib/core/validation/scientific_scenario_test.dart`

**修改点**：
1. 实现 `_checkVisualConsistency` 方法
2. 检查 `canvasState` 中的视觉属性是否与 `spec.components` 中的物理属性匹配

**检查项**（可扩展）：
- 组件位置：检查 `canvasState.componentPositions[componentId]` 是否与 `component.anchor` 匹配
- 组件颜色：检查 `canvasState.componentColors[componentId]` 是否符合物理属性（如密度大的物体颜色深）

---

## 2. API 契约（API Contracts）

### 2.1 T2 单元测试 API

**测试的 Public API**：
```dart
class ScientificInvariantChecker {
  static ValidationResult validateFormula(String formula, List<String> knownSymbols);
  static bool containsSymbol(String expression, String symbol);
  static Map<String, String> extractUnitsFromExpression(String expression);
  static ValidationResult checkInvariants(AssemblySpec spec, DomainKnowledgeModel domainKnowledge);
}
```

**测试数据格式**：
```dart
// validateFormula 测试
validateFormula("F = m * a", ["F", "m", "a"]) → ValidationResult.pass()
validateFormula("F = m * b", ["F", "m", "a"]) → ValidationResult.fail(ErrorCode.symbolNotDefined)

// containsSymbol 测试
containsSymbol("F = m * a", "F") → true
containsSymbol("F = m * a", "x") → false

// extractUnitsFromExpression 测试
extractUnitsFromExpression("F = m * a") → {"F": "", "m": "", "a": ""}
extractUnitsFromExpression("F_N = m_kg * a_m/s2") → {"F": "N", "m": "kg", "a": "m/s2"}
```

### 2.2 T3 单元测试 API

**测试的 Public API**：
```dart
class UnitSystem {
  static bool areCompatible(String unit1, String unit2);
  static double convert(double value, String fromUnit, String toUnit);
  static bool checkDimensionalConsistency(String expression);
  static String getRecommendedUnit(String physicalQuantity);
  static String formatUnit(String unit);
  static String getSIUnit(String unit);
}
```

**测试数据格式**：
```dart
// areCompatible 测试
areCompatible("m", "cm") → true
areCompatible("m", "kg") → false
areCompatible("N", "kg·m/s²") → true (等价)

// convert 测试
convert(100, "cm", "m") → 1.0
convert(1, "kg", "g") → 1000.0

// checkDimensionalConsistency 测试
checkDimensionalConsistency("F = m * a") → true (if units are consistent)
checkDimensionalConsistency("F = m + a") → false (if units are incompatible)
```

---

## 3. 架构评分卡（Architecture Scorecard）

| 维度 | 评分 | 说明 |
|------|------|------|
| **可测试性（Testability）** | 9/10 | T2 和 T3 的测试可以独立运行，不依赖外部资源 |
| **可维护性（Maintainability）** | 8/10 | `_checkUnitCompatibility` 的实现清晰、可扩展 |
| **向后兼容性（Backward Compatibility）** | 10/10 | ExperimentText 集成支持回退到 `spec.expectedPhenomena` |
| **简单性（Simplicity）** | 9/10 | 没有引入不必要的抽象或设计模式 |
| **可扩展性（Extensibility）** | 8/10 | 边界条件和视觉一致性检查的检查项可扩展 |

---

## 4. 失败模型（Failure Model）

### 4.1 失败类型

| 失败类型 | 检测方式 | 恢复策略 |
|----------|----------|----------|
| **单位不兼容** | `_checkUnitCompatibility` 返回 `ValidationResult.fail(ErrorCode.unitMismatch)` | 报告错误，等待用户修正单位 |
| **现象 ID 无法识别** | `testPhenomenonCorrectness` 返回 `ScenarioTestResult.fail(ErrorCode.unknownPhenomenon)` | 报告错误，等待用户修正现象 ID |
| **组件属性超出范围** | `_checkComponentBoundaries` 返回 `ScenarioTestResult.fail(ErrorCode.outOfRange)` | 报告错误，等待用户修正属性值 |
| **视觉属性不匹配** | `_checkVisualConsistency` 返回 `ScenarioTestResult.fail(ErrorCode.visualMismatch)` | 报告错误，等待用户修正视觉属性 |

### 4.2 边界情况

| 边界情况 | 处理方式 |
|----------|----------|
| `spec.metadata` 为 `null` | 回退到 `spec.expectedPhenomena` |
| `spec.metadata.experimentText` 为 `null` | 回退到 `spec.expectedPhenomena` |
| `spec.expectedPhenomena` 为空列表 | 返回 `ScenarioTestResult.fail(ErrorCode.noPhenomenaDeclared)` |
| `canvasState` 为 `null` | 跳过视觉一致性检查，返回 `ScenarioTestResult.skip("canvasState is null")` |

---

## 5. 场景覆盖（Scenario Coverage）

### 5.1 T2 单元测试场景

| 场景 | 输入 | 预期输出 |
|------|------|----------|
| `validateFormula` 正常情况 | `"F = m * a"`, `["F", "m", "a"]` | `ValidationResult.pass()` |
| `validateFormula` 符号未定义 | `"F = m * b"`, `["F", "m", "a"]` | `ValidationResult.fail(ErrorCode.symbolNotDefined)` |
| `containsSymbol` 存在 | `"F = m * a"`, `"F"` | `true` |
| `containsSymbol` 不存在 | `"F = m * a"`, `"x"` | `false` |
| `extractUnitsFromExpression` 无单位 | `"F = m * a"` | `{"F": "", "m": "", "a": ""}` |
| `extractUnitsFromExpression` 有单位 | `"F_N = m_kg * a_m/s2"` | `{"F": "N", "m": "kg", "a": "m/s2"}` |

### 5.2 T3 单元测试场景

| 场景 | 输入 | 预期输出 |
|------|------|----------|
| `areCompatible` 相同维度 | `"m"`, `"cm"` | `true` |
| `areCompatible` 不同维度 | `"m"`, `"kg"` | `false` |
| `convert` 长度单位 | `100`, `"cm"`, `"m"` | `1.0` |
| `convert` 质量单位 | `1`, `"kg"`, `"g"` | `1000.0` |
| `getRecommendedUnit` 长度 | `"length"` | `"cm"` |
| `formatUnit` 上标 | `"m/s2"` | `"m/s²"` |

### 5.3 ExperimentText 集成场景

| 场景 | 输入 | 预期输出 |
|------|------|----------|
| `metadata.experimentText` 存在 | `spec.metadata.experimentText.phenomena = ["buoyancy"]` | 从 `ExperimentText` 读取 |
| `metadata.experimentText` 为 null | `spec.expectedPhenomena = ["buoyancy"]` | 从 `expectedPhenomena` 读取 |
| 两者都存在但不一致 | `ExperimentText.phenomena = ["buoyancy"]`, `expectedPhenomena = ["lever"]` | 发出警告，优先使用 `ExperimentText` |

---

## 6. 消费者采用设计（Consumer Adoption Design）

### 6.1 当前消费者

1. **`ScientificScenarioTest` 测试**：`test/core/validation/scientific_scenario_test_test.dart`
   - 将验证 T2/T3 测试覆盖是否充分
   - 将验证 ExperimentText 集成是否正确

2. **浮力实验**：`lib/domains/buoyancy/`
   - 将受益于 `_checkUnitCompatibility` 的实际实现
   - 浮力公式涉及密度、体积、重力加速度等单位

3. **杠杆实验**：`lib/domains/lever/`
   - 将受益于 `_checkUnitCompatibility` 的实际实现
   - 杠杆公式涉及力、距离、力矩等单位

### 6.2 采用路径

**阶段 1（P0）**：运行 T2 和 T3 的单元测试，确保它们通过
```bash
flutter test test/core/validation/scientific_invariant_checker_test.dart
flutter test test/core/validation/unit_system_test.dart
```

**阶段 2（P1）**：验证 `_checkUnitCompatibility` 实现是否正确
```dart
final spec = AssemblySpec(...); // 包含单位不兼容的组件
final result = ScientificInvariantChecker.checkInvariants(spec, domainKnowledge);
expect(result.isFail, true);
expect(result.errorCode, ErrorCode.unitMismatch);
```

**阶段 3（P1）**：验证 ExperimentText 集成是否正确
```dart
final spec = AssemblySpec(
  metadata: SpecMetadata(experimentText: ExperimentText(phenomena: ["buoyancy"])),
  expectedPhenomena: ["lever"],
  ...
);
final result = ScientificScenarioTest.testPhenomenonCorrectness(spec, domainKnowledge, simulationResult);
expect(result.phenomena, ["buoyancy"]); // 优先使用 ExperimentText
```

**阶段 4（P2）**：验证边界条件和视觉一致性检查是否正确
```dart
final spec = AssemblySpec(...); // 包含超出范围的组件属性
final result = ScientificScenarioTest.testBoundaryConditions(spec, domainKnowledge, simulationResult);
expect(result.isFail, true);
expect(result.errorCode, ErrorCode.outOfRange);
```

---

## 7. 权衡分析（Trade-off Analysis）

### 7.1 为什么选择"约定式单位提取"而非"结构化单位定义"？
- **选择**：在 `_checkUnitCompatibility` 中采用约定式单位提取（从属性值或 `*_unit` 字段中提取单位）
- **替代方案**：要求所有组件属性必须使用结构化的单位定义（如 `{value: 100, unit: "cm"}`）
- **理由**：约定式方法更灵活，不需要修改现有组件的 `props` 结构；结构化方法需要修改所有现有组件，成本高

### 7.2 为什么选择"优先使用 ExperimentText"而非"合并两者"？
- **选择**：优先使用 `ExperimentText.phenomena`，回退到 `expectedPhenomena`
- **替代方案**：合并两者（取并集或交集）
- **理由**：优先使用 `ExperimentText` 可以确保数据流清晰（T1 → T5）；合并两者可能导致数据不一致问题

### 7.3 为什么选择"基础解析复合单位"而非"完善 _parseCompoundDimension"？
- **选择**：在 `_checkUnitCompatibility` 中做基础解析（分子/分母分别检查维度）
- **替代方案**：完善 `UnitSystem._parseCompoundDimension`，使其返回实际维度
- **理由**：完善 `_parseCompoundDimension` 是更大的任务，可能涉及修改 `UnitSystem` 的 public API；基础解析可以在当前任务范围内完成

---

## 🔍 Architecture Self-Review

| ID | Category | Sev | Check | Result |
|----|----------|-----|-------|--------|
| ARCH-001 | Decision Justification | HIGH | 每个主要技术选择都有理由 | ✅ PASS |
| ARCH-002 | Decision Justification | MED | 权衡分析完整 | ✅ PASS |
| ARCH-004 | Scalability | HIGH | 水平扩展策略定义 | N/A（不涉及状态ful 组件） |
| ARCH-007 | Reliability | HIGH | 无单点故障 | ✅ PASS |
| ARCH-008 | Reliability | HIGH | 数据持久化策略 | N/A（不涉及数据持久化） |
| ARCH-009 | Reliability | MED | 失败模式和恢复策略 | ✅ PASS（见第 4 节） |
| ARCH-010 | Security | HIGH | 认证和授权架构 | N/A（不涉及认证/授权） |
| ARCH-011 | Security | HIGH | 敏感数据处理 | N/A（不涉及敏感数据） |
| ARCH-012 | Security | MED | 攻击面最小化 | ✅ PASS |
| ARCH-013 | Observability | MED | 日志策略 | N/A（不涉及日志） |
| ARCH-015 | Requirements | HIGH | 所有 NFR 都在架构中解决 | ✅ PASS |
| ARCH-016 | Requirements | HIGH | 架构支持所有核心功能需求 | ✅ PASS |
| ARCH-017 | Consistency | HIGH | 无内部矛盾 | ✅ PASS |
| ARCH-018 | Consistency | MED | 图表和文本描述一致 | ✅ PASS |

---

## 🔥 Adversarial Review

### 1. Devil's Advocate：如果假设 3（`AssemblySpec.metadata` 可以正确承载 `ExperimentText`）是错误的怎么办？

**挑战**：如果 `SpecMetadata.experimentText` 字段不存在或无法正确序列化/反序列化，那么 T1→T5 的集成路径将断裂。

**响应**：根据我对 `spec_metadata.dart` 的读取，`SpecMetadata` 已经有 `ExperimentText? experimentText` 字段，`SpecMetadataWithText` extension 也提供了 getter。因此这个假设是成立的。如果未来这个字段被移除，我们需要修改集成逻辑。

### 2. Failure Mode Analysis：描述最可能的生产故障场景

**场景**：`_checkUnitCompatibility` 错误地报告单位不兼容（假阳性），导致合法的实验配置被拒绝。

**影响**：用户无法运行合法的实验，需要修改配置才能继续。

**缓解**：在 `_checkUnitCompatibility` 中实现保守的检查逻辑——只报告明确的单位不兼容（如 `m` vs `kg`），对无法解析的单位返回 `ValidationResult.skip`。

### 3. Simplicity Challenge：有没有更简单的架构可以实现 80% 的目标？

**更简单的架构**：不为 T2 和 T3 编写单元测试，只完善 `_checkUnitCompatibility` 和 ExperimentText 集成。

**为什么不满足**：没有单元测试，我们无法确保 `_checkUnitCompatibility` 和 ExperimentText 集成的正确性。T2 和 T3 的测试是 P0 优先级，必须完成。

### 4. Dependency Risk：最危险的外部分依赖是什么？

**风险**：`DomainKnowledgeModel` 的构造函数可能发生变化，导致 T2 单元测试失败。

**缓解**：在 T2 单元测试中，使用最小化的 mock 数据，避免依赖 `DomainKnowledgeModel` 的实际实现。

---

✅ **ARCHITECT done**: 6 个组件设计，2 个 API 契约，5 个架构维度评分，4 个失败类型，3 个权衡分析
