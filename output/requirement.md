# 需求分析：科学验证框架 T1-T5 落地优化（P0-P2）

> 生成时间：2026-05-25  
> 对应任务：`/wf 实现优化p0-p2`

---

## 🧠 Analysis Reasoning

### 1. 用户的真实意图
用户要求"实现优化p0-p2"，结合之前对 T1-T5 的评估，具体指：
- **P0（高优先级）**：为 T2 (`ScientificInvariantChecker`) 和 T3 (`UnitSystem`) 补充单元测试
- **P1（中优先级）**：完善 T2 的 `_checkUnitCompatibility` 实现 + 将 T1 `ExperimentText` 集成到 `ScientificScenarioTest`
- **P2（低优先级）**：完善 T5 的边界条件检查和视觉一致性检查

### 2. 现有代码库上下文

| 模块 | 文件 | 状态 |
|------|------|------|
| T2: ScientificInvariantChecker | `lib/core/validation/scientific_invariant_checker.dart` | 已实现，无测试，`_checkUnitCompatibility` 为空 |
| T3: UnitSystem | `lib/core/validation/unit_system.dart` | 已实现，无测试，`_parseCompoundDimension` 为简化实现 |
| T1: ExperimentText | `lib/core/validation/text.dart` | 已实现，未被 `ScientificScenarioTest` 使用 |
| T5: ScientificScenarioTest | `lib/core/validation/scientific_scenario_test.dart` | 已实现+测试，`testBoundaryConditions` 和 `testVisualConsistency` 为空实现 |
| SpecMetadata | `lib/core/services/spec_metadata.dart` | ✅ 已有 `ExperimentText? experimentText` 字段 |

**关键发现**：`SpecMetadata` 已经有 `experimentText` 字段，`SpecMetadataWithText` extension 也提供了 getter。集成路径已存在！

### 3. 复杂度评估：Medium
- 5 个文件涉及
- 需要新建 2 个测试文件
- 需要修改 1 个实现文件（`scientific_invariant_checker.dart`）
- 需要修改 1 个集成文件（`scientific_scenario_test.dart`）

### 4. 未声明的假设
- `flutter test` 命令可用
- `DomainKnowledgeModel` 构造函数参数保持不变
- `AssemblySpec.metadata` 类型为 `SpecMetadata?`，可承载 `ExperimentText`

### 5. 最小化需求集
1. 创建 `test/core/validation/scientific_invariant_checker_test.dart`（AC1）
2. 创建 `test/core/validation/unit_system_test.dart`（AC2）
3. 完善 `_checkUnitCompatibility` 实现（AC3）
4. 将 `ExperimentText` 集成到 `ScientificScenarioTest`（AC4）
5. 完善 `testBoundaryConditions` 和 `testVisualConsistency`（AC5/AC6）

---

## 1. 用户故事（User Stories）

- **US1（开发者 Quality）**：作为 EGPLab 开发者，我希望 T2（`ScientificInvariantChecker`）和 T3（`UnitSystem`）有完整的单元测试覆盖，以便确保公式验证和单位制转换的正确性，防止回归错误。

- **US2（开发者 Reliability）**：作为 EGPLab 开发者，我希望 `_checkUnitCompatibility` 有实际实现（而非空方法），以便公式验证框架能真正检测单位兼容性问题。

- **US3（开发者 Integration）**：作为 EGPLab 开发者，我希望 `ScientificScenarioTest` 从 `ExperimentText` 读取现象声明（通过 `spec.metadata.experimentText`），以便 T1 结构化实验描述真正被使用，形成完整的数据流。

- **US4（开发者 Completeness）**：作为 EGPLab 开发者，我希望 T5 的边界条件检查和视觉一致性检查不再为空实现，以便实验验证框架能提供真实的价值。

---

## 2. 验收标准（Acceptance Criteria）

### AC1：T2 单元测试
- **WHEN** 运行 `flutter test test/core/validation/scientific_invariant_checker_test.dart`
- **THEN** 所有测试用例通过（至少覆盖 `validateFormula`、`containsSymbol`、`extractUnitsFromExpression`、`checkInvariants`、`_checkFormulaCorrectness`）
- **IF** 测试覆盖 `ScientificInvariantChecker` 的所有 public static 方法 → PASS

### AC2：T3 单元测试
- **WHEN** 运行 `flutter test test/core/validation/unit_system_test.dart`
- **THEN** 所有测试用例通过（至少覆盖 `areCompatible`、`convert`、`checkDimensionalConsistency`、`getRecommendedUnit`、`formatUnit`、`getSIUnit`）
- **IF** 测试覆盖 `UnitSystem` 的所有 public static 方法 → PASS

### AC3：_checkUnitCompatibility 实现
- **WHEN** `ScientificInvariantChecker.checkInvariants` 被调用
- **THEN** `_checkUnitCompatibility` 实际检查 `AssemblySpec` 中组件属性的单位兼容性
- **IF** `spec.components` 中有属性单位不兼容 → 产生 `ValidationError` with `ErrorCode.unitMismatch`

### AC4：ExperimentText 集成
- **WHEN** `ScientificScenarioTest.testPhenomenonCorrectness` 被调用
- **THEN** 如果 `spec.metadata?.experimentText != null`，则从 `ExperimentText.phenomena` 读取预期现象
- **ELSE** 回退到 `spec.expectedPhenomena`
- **IF** `ExperimentText` 中的现象 ID 无法在 `DomainKnowledgeModel` 中识别 → 产生 `ValidationError`

### AC5：边界条件检查完善
- **WHEN** `ScientificScenarioTest.testBoundaryConditions` 被调用
- **THEN** `_checkComponentBoundaries` 实际检查组件数值属性是否在合理范围内
- **IF** 组件属性超出合理范围 → 产生 `ValidationError` with `ErrorCode.outOfRange`

### AC6：视觉一致性检查完善
- **WHEN** `ScientificScenarioTest.testVisualConsistency` 被调用且 `canvasState != null`
- **THEN** 实际检查 `canvasState` 中的视觉属性是否与 `AssemblySpec` 中的物理属性匹配
- **IF** 存在不匹配 → 产生 `ValidationError` with `ErrorCode.visualMismatch`

---

## 3. 模块映射（Module Map）

```
┌─────────────────────────────────────────────────────────────────────┐
│                        模块依赖关系                               │
├─────────────────────────────────────────────────────────────────────┤
│  T2: ScientificInvariantChecker                                  │
│    ↓ 被 T5 使用 (ScientificScenarioTest.testFormulaCorrectness)   │
│    ↓ 使用 T3 (UnitSystem.areCompatible)                          │
│                                                                  │
│  T3: UnitSystem                                                  │
│    ↓ 被 T2 使用                                                  │
│    ↓ 被 MaterialPropertyRegistry 使用 (T4)                       │
│                                                                  │
│  T1: ExperimentText                                              │
│    ↓ 通过 SpecMetadata.experimentText 承载                       │
│    ↓ 应被 T5 使用 (ScientificScenarioTest)                       │
│                                                                  │
│  T5: ScientificScenarioTest                                      │
│    ↓ 使用 T2 (ScientificInvariantChecker)                        │
│    ↓ 使用 T1 (ExperimentText via SpecMetadata)                    │
└─────────────────────────────────────────────────────────────────────┘
```

| # | 模块 | 文件路径 | 修改类型 | 依赖 |
|---|------|----------|----------|------|
| 1 | T2 测试 | `test/core/validation/scientific_invariant_checker_test.dart` | **新建** | T2 实现 |
| 2 | T3 测试 | `test/core/validation/unit_system_test.dart` | **新建** | T3 实现 |
| 3 | T2 完善 | `lib/core/validation/scientific_invariant_checker.dart` | 修改 | T3 (UnitSystem) |
| 4 | T5 集成 | `lib/core/validation/scientific_scenario_test.dart` | 修改 | T1 (ExperimentText) |
| 5 | T5 完善 | `lib/core/validation/scientific_scenario_test.dart` | 修改 | DomainKnowledgeModel |

---

## 4. 风险评估（Risk Assessment）

### Risk 1：`_parseCompoundDimension` 简化实现影响单位兼容性检查
- **描述**：`UnitSystem._parseCompoundDimension` 对复合单位（如 `kg/m³`、`N·m`）返回 `'compound'` 而非实际维度，导致 `areCompatible` 对复合单位失效
- **缓解**：在 `_checkUnitCompatibility` 实现中，先检查简单单位，对复合单位做基础解析（分子/分母分别检查）

### Risk 2：`ExperimentText` 与 `AssemblySpec` 的数据冗余
- **描述**：`AssemblySpec.expectedPhenomena` 和 `ExperimentText.phenomena` 可能同时存在，导致数据不一致
- **缓解**：在 `ScientificScenarioTest.testPhenomenonCorrectness` 中，优先使用 `ExperimentText.phenomena`，并与 `spec.expectedPhenomena` 做一致性校验

### Risk 3：`_checkUnitCompatibility` 的单位提取依赖约定
- **描述**：`AssemblySpec.components[].props` 是 `Map<String, dynamic>`，单位可能嵌入在属性值中（如 `"100 cm"`）或单独字段（`length_unit`）
- **缓解**：采用保守策略——先检查 props 中是否有 `*_unit` 后缀的字段，再尝试从字符串值中提取单位

---

## 5. 下游消费者（Downstream Consumers）

- **`ScientificScenarioTest` 测试**：将验证 T2/T3 测试覆盖是否充分
- **浮力实验**：将受益于 `_checkUnitCompatibility` 的实际实现
- **未来实验**：将受益于 `ExperimentText` 的集成，新实验可直接通过 `SpecMetadata.experimentText` 声明预期现象

---

✅ **ANALYSE done**: 5 个用户故事，6 个验收标准，5 个模块映射，3 个风险评估
