# 执行计划：科学验证框架 T1-T5 落地优化（P0-P2）

> 生成时间：2026-05-25  
> 对应架构：`output/architecture.md`  
> 工作流会话：`wf-20260525044132.`

---

## 🧠 Plan Reasoning

### Q1：关键路径是什么？
1. **P0-T1**（T2 单元测试）→ 必须先完成，因为它是 T2 完善的基础
2. **P0-T2**（T3 单元测试）→ 与 T2 测试可以并行
3. **P1-T1**（T2 _checkUnitCompatibility 完善）→ 依赖 T3 的 `UnitSystem.areCompatible`
4. **P1-T2**（T5 ExperimentText 集成）→ 依赖 T1 的 `ExperimentText`
5. **P2-T1** 和 **P2-T2**（T5 边界条件和视觉一致性完善）→ 最后完成

### Q2：最高风险任务是什么？
**P1-T1**（T2 _checkUnitCompatibility 完善）是最高风险任务，因为：
- 需要正确解析组件属性中的单位（约定式提取）
- 需要处理复合单位（如 `kg/m³`、`N·m`）
- 需要与 `UnitSystem.areCompatible` 正确集成

**缓解策略**：将 _checkUnitCompatibility 的实现分解为多个小步骤，每步都编写测试验证。

### Q3：多少任务可以并行？
- **P0-T1** 和 **P0-T2** 可以并行（无依赖关系）
- 但为了避免合并冲突，建议顺序执行

### Q4：最小可测试垂直切片是什么？
**P0-T1**（T2 单元测试）是最小可测试垂直切片——它不依赖任何其他任务，且可以立即验证 T2 的 public API 是否正常工作。

### Q5：是否有隐含依赖？
- `ScientificInvariantChecker.checkInvariants` 依赖 `DomainKnowledgeModel`，测试中需要创建 mock 数据
- `ScientificScenarioTest` 依赖 `ExperimentText`，但 `ExperimentText` 已经实现，只需要集成

---

## 1. 任务概览 (Task Overview)

| # | 任务 ID | 描述 | 优先级 | 依赖 | 估计文件数 | 估计工作量 |
|---|---------|------|--------|------|------------|------------|
| 1 | **P0-T1** | 创建 T2 单元测试文件 | 🔴 HIGH | 无 | 1 | 1h |
| 2 | **P0-T2** | 创建 T3 单元测试文件 | 🔴 HIGH | 无 | 1 | 1h |
| 3 | **P1-T1** | 完善 T2 _checkUnitCompatibility 实现 | 🟡 MED | P0-T1 | 1 | 2h |
| 4 | **P1-T2** | 集成 T1 ExperimentText 到 T5 | 🟡 MED | 无 | 1 | 1.5h |
| 5 | **P2-T1** | 完善 T5 testBoundaryConditions | 🟢 LOW | 无 | 1 | 1.5h |
| 6 | **P2-T2** | 完善 T5 testVisualConsistency | 🟢 LOW | 无 | 1 | 2h |

---

## 2. 任务依赖图 (Task Dependency Graph)

```mermaid
graph TD
    P0_T1[P0-T1: T2 单元测试] --> P1_T1[P1-T1: T2 _checkUnitCompatibility 完善]
    P0_T2[P0-T2: T3 单元测试] --> P1_T1
    P1_T2[P1-T2: ExperimentText 集成] --> P2_T1[P2-T1: 边界条件完善]
    P1_T2 --> P2_T2[P2-T2: 视觉一致性完善]
    
    %% 样式
    classDef highPriority fill:#ff6b6b,stroke:#c92a2a,color:white;
    classDef medPriority fill:#ffd43b,stroke:#f08c00,color:black;
    classDef lowPriority fill:#51cf66,stroke:#2b8a3e,color:white;
    
    class P0_T1,P0_T2 highPriority;
    class P1_T1,P1_T2 medPriority;
    class P2_T1,P2_T2 lowPriority;
```

---

## 3. 详细任务定义 (Detailed Task Definitions)

---

### ✅ P0-T1: 创建 T2 单元测试文件

**描述**：创建 `test/core/validation/scientific_invariant_checker_test.dart`，覆盖 T2 所有 public 方法。

**验收标准**：
- AC1: 测试 `validateFormula` 方法（正常情况和错误情况）
- AC2: 测试 `containsSymbol` 方法（存在和不存在两种情况）
- AC3: 测试 `extractUnitsFromExpression` 方法（无单位和有单位两种情况）
- AC4: 测试 `checkInvariants` 方法（返回 pass 和 fail 两种情况）

**修改文件**：
- `test/core/validation/scientific_invariant_checker_test.dart` (新建)

**测试策略**：
- 使用 `group()` 组织相关测试
- 使用 `test()` 定义单个测试用例
- 使用 `expect()` 验证预期结果

**估计工作量**：1 小时

---

### ✅ P0-T2: 创建 T3 单元测试文件

**描述**：创建 `test/core/validation/unit_system_test.dart`，覆盖 T3 所有 public 方法。

**验收标准**：
- AC1: 测试 `areCompatible` 方法（相同维度和不同维度）
- AC2: 测试 `convert` 方法（长度单位转换、质量单位转换）
- AC3: 测试 `checkDimensionalConsistency` 方法（一致和不一致）
- AC4: 测试 `getRecommendedUnit` 方法（不同物理量）
- AC5: 测试 `formatUnit` 方法（上标格式化）
- AC6: 测试 `getSIUnit` 方法（不同单位）

**修改文件**：
- `test/core/validation/unit_system_test.dart` (新建)

**测试策略**：
- 使用 `group()` 组织相关测试
- 使用 `test()` 定义单个测试用例
- 使用 `expect()` 验证预期结果

**估计工作量**：1 小时

---

### ✅ P1-T1: 完善 T2 _checkUnitCompatibility 实现

**描述**：完善 `ScientificInvariantChecker._checkUnitCompatibility` 方法，使其能检测 `AssemblySpec` 中组件属性的单位兼容性。

**验收标准**：
- AC1: 当组件属性的单位不兼容时，返回 `ValidationResult.fail` with `ErrorCode.unitMismatch`
- AC2: 当组件属性的单位兼容时，返回 `ValidationResult.pass()`
- AC3: 正确处理复合单位（如 `kg/m³`）

**修改文件**：
- `lib/core/validation/scientific_invariant_checker.dart` (修改)

**实现策略**：
1. 添加私有方法 `_extractUnitFromProps`（从 `ComponentDecl.props` 中提取单位）
2. 在 `_checkUnitCompatibility` 中调用 `UnitSystem.areCompatible` 进行单位兼容性检查
3. 返回 `ValidationResult.fail` with `ErrorCode.unitMismatch`（如果发现不兼容）

**估计工作量**：2 小时

---

### ✅ P1-T2: 集成 T1 ExperimentText 到 T5

**描述**：修改 `ScientificScenarioTest.testPhenomenonCorrectness`，优先从 `spec.metadata?.experimentText?.phenomena` 读取预期现象。

**验收标准**：
- AC1: 当 `spec.metadata?.experimentText != null` 时，从 `ExperimentText.phenomena` 读取预期现象
- AC2: 当 `spec.metadata?.experimentText == null` 时，回退到 `spec.expectedPhenomena`
- AC3: 当 `ExperimentText` 中的现象 ID 无法在 `domainKnowledge` 中识别时，产生 `ScenarioTestResult.fail` with `ErrorCode.unknownPhenomenon`

**修改文件**：
- `lib/core/validation/scientific_scenario_test.dart` (修改)

**实现策略**：
1. 添加私有方法 `_getExpectedPhenomena`（优先从 `ExperimentText` 读取，回退到 `expectedPhenomena`）
2. 修改 `testPhenomenonCorrectness`，使用 `_getExpectedPhenomena` 获取预期现象
3. 添加一致性校验逻辑（如果 `ExperimentText` 和 `expectedPhenomena` 都存在但不一致，则发出警告）

**估计工作量**：1.5 小时

---

### ✅ P2-T1: 完善 T5 testBoundaryConditions

**描述**：实现 `ScientificScenarioTest._checkComponentBoundaries` 方法，检查组件数值属性是否在合理范围内。

**验收标准**：
- AC1: 当组件数值属性超出合理范围时，返回 `ScenarioTestResult.fail` with `ErrorCode.outOfRange`
- AC2: 当组件数值属性在合理范围内时，返回 `ScenarioTestResult.pass()`
- AC3: 能正确处理不同类型的数值属性（密度、体积、质量、长度）

**修改文件**：
- `lib/core/validation/scientific_scenario_test.dart` (修改)

**实现策略**：
1. 定义合理范围常量 `RANGE_LIMITS`（可扩展）
2. 添加私有方法 `_checkComponentBoundaries`（遍历 `spec.components`，检查数值属性是否在合理范围内）
3. 修改 `testBoundaryConditions`，调用 `_checkComponentBoundaries`

**估计工作量**：1.5 小时

---

### ✅ P2-T2: 完善 T5 testVisualConsistency

**描述**：实现 `ScientificScenarioTest._checkVisualConsistency` 方法，检查 `canvasState` 与 `AssemblySpec` 的一致性。

**验收标准**：
- AC1: 当 `canvasState` 中的视觉属性与 `spec.components` 中的物理属性不匹配时，返回 `ScenarioTestResult.fail` with `ErrorCode.visualMismatch`
- AC2: 当 `canvasState` 为 `null` 时，返回 `ScenarioTestResult.skip("canvasState is null")`
- AC3: 能正确处理组件位置、颜色等视觉属性

**修改文件**：
- `lib/core/validation/scientific_scenario_test.dart` (修改)

**实现策略**：
1. 添加私有方法 `_checkVisualConsistency`（检查 `canvasState` 中的视觉属性是否与 `spec.components` 中的物理属性匹配）
2. 修改 `testVisualConsistency`，调用 `_checkVisualConsistency`
3. 定义检查项（可扩展）：组件位置、组件颜色

**估计工作量**：2 小时

---

## 4. 风险评估 (Risk Assessment)

| 风险 | 影响 | 缓解措施 |
|------|------|----------|
| `_parseCompoundDimension` 简化实现导致复合单位检查失败 | HIGH | 在 `_checkUnitCompatibility` 中做基础解析（分子/分母分别检查维度） |
| `ExperimentText` 与 `expectedPhenomena` 数据不一致 | MED | 添加一致性校验逻辑，如果不一致则发出警告（但不阻塞执行） |
| 单元测试依赖 `DomainKnowledgeModel` 的构造函数 | MED | 创建最小化的测试 fixture（固定测试数据），避免依赖外部文件 |
| `_checkVisualConsistency` 的检查项定义不完整 | LOW | 先实现基础检查项（组件位置），后续扩展 |

---

## 5. 测试计划 (Test Plan)

| # | 测试用例 | 测试内容 | 输入/前置条件 | 预期结果 | 优先级 |
|---|---------|----------|----------------|----------|--------|
| 1 | T2-ValidateFormula-Pass | `validateFormula` 正常情况 | `"F = m * a"`, `["F", "m", "a"]` | `ValidationResult.pass()` | HIGH |
| 2 | T2-ValidateFormula-Fail | `validateFormula` 符号未定义 | `"F = m * b"`, `["F", "m", "a"]` | `ValidationResult.fail(ErrorCode.symbolNotDefined)` | HIGH |
| 3 | T2-ContainsSymbol-True | `containsSymbol` 存在 | `"F = m * a"`, `"F"` | `true` | MED |
| 4 | T2-ContainsSymbol-False | `containsSymbol` 不存在 | `"F = m * a"`, `"x"` | `false` | MED |
| 5 | T2-ExtractUnits-NoUnits | `extractUnitsFromExpression` 无单位 | `"F = m * a"` | `{"F": "", "m": "", "a": ""}` | MED |
| 6 | T2-ExtractUnits-WithUnits | `extractUnitsFromExpression` 有单位 | `"F_N = m_kg * a_m/s2"` | `{"F": "N", "m": "kg", "a": "m/s2"}` | MED |
| 7 | T3-AreCompatible-True | `areCompatible` 相同维度 | `"m"`, `"cm"` | `true` | HIGH |
| 8 | T3-AreCompatible-False | `areCompatible` 不同维度 | `"m"`, `"kg"` | `false` | HIGH |
| 9 | T3-Convert-Length | `convert` 长度单位转换 | `100`, `"cm"`, `"m"` | `1.0` | HIGH |
| 10 | T3-Convert-Mass | `convert` 质量单位转换 | `1`, `"kg"`, `"g"` | `1000.0` | MED |
| 11 | T1-Integration-ExperimentText | ExperimentText 集成 | `spec.metadata.experimentText.phenomena = ["buoyancy"]` | 从 `ExperimentText` 读取 | HIGH |
| 12 | T1-Integration-Fallback | ExperimentText 回退 | `spec.metadata.experimentText = null` | 从 `expectedPhenomena` 读取 | MED |
| 13 | P2-Boundary-Density-Negative | 边界条件检查 - 密度为负 | `density = -1.0` | `ScenarioTestResult.fail(ErrorCode.outOfRange)` | MED |
| 14 | P2-Boundary-Volume-Zero | 边界条件检查 - 体积为 0 | `volume = 0.0` | `ScenarioTestResult.fail(ErrorCode.outOfRange)` | MED |
| 15 | P2-Visual-NullCanvas | 视觉一致性检查 - canvasState 为 null | `canvasState = null` | `ScenarioTestResult.skip(...)` | LOW |
| 16 | P2-Visual-PositionMismatch | 视觉一致性检查 - 位置不匹配 | `canvasState.position != component.anchor` | `ScenarioTestResult.fail(ErrorCode.visualMismatch)` | MED |

---

## 6. 执行顺序 (Execution Order)

### 推荐执行顺序

```
1. P0-T1: T2 单元测试 (HIGH)
   ↓
2. P0-T2: T3 单元测试 (HIGH)
   ↓
3. P1-T1: T2 _checkUnitCompatibility 完善 (MED)
   ↓
4. P1-T2: ExperimentText 集成 (MED)
   ↓
5. P2-T1: 边界条件完善 (LOW)
   ↓
6. P2-T2: 视觉一致性完善 (LOW)
```

### 并行执行选项

如果开发者资源充足，可以考虑以下并行执行方案：

```
方案 A（顺序执行，推荐）：
P0-T1 → P0-T2 → P1-T1 → P1-T2 → P2-T1 → P2-T2
总估计时间：9 小时

方案 B（部分并行）：
[P0-T1, P0-T2] 并行 → P1-T1 → [P1-T2, P2-T1] 并行 → P2-T2
总估计时间：6.5 小时
```

---

## 7. 完成标准 (Completion Criteria)

### P0 完成标准（高优先级）
- [ ] `test/core/validation/scientific_invariant_checker_test.dart` 创建完成
- [ ] `test/core/validation/unit_system_test.dart` 创建完成
- [ ] 运行 `flutter test test/core/validation/scientific_invariant_checker_test.dart` 通过
- [ ] 运行 `flutter test test/core/validation/unit_system_test.dart` 通过

### P1 完成标准（中优先级）
- [ ] `ScientificInvariantChecker._checkUnitCompatibility` 实现完成
- [ ] `ScientificScenarioTest.testPhenomenonCorrectness` 集成 `ExperimentText` 完成
- [ ] 运行 `flutter test test/core/validation/scientific_scenario_test_test.dart` 通过

### P2 完成标准（低优先级）
- [ ] `ScientificScenarioTest.testBoundaryConditions` 实现完成
- [ ] `ScientificScenarioTest.testVisualConsistency` 实现完成
- [ ] 运行 `flutter test test/core/validation/scientific_scenario_test_test.dart` 通过

---

✅ **PLAN done**: 6 个任务，16 个测试用例，4 个风险评估
