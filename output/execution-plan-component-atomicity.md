# Component Atomicity & Configuration Upgrade — Execution Plan

> **Project**: EGPLab  
> **Date**: 2026-05-09  
> **Stage**: PLAN  
> **Upstream Architecture**: [output/architecture-component-atomicity.md](../architecture-component-atomicity.md)  
> **Upstream Analysis**: [output/analysis-component-atomicity.md](../analysis-component-atomicity.md)  
> **Workflow**: 4/7 stages

---

## 🧠 Planning Reasoning

### 1. 关键路径分析 (Critical Path Analysis)

**关键路径**决定最短交付时间。从架构设计可知，各层存在以下依赖链：

```
ComponentMeta ─┬→ ConfigComponent
               ├→ ComponentViewRegistry  ┬→ battery_view.dart (等 8 个)
               │                         └→ component_widget.dart 重写
               ├→ ComponentMessageBus    ─→ engine.dart 扩展
               └→ ComponentConfigSchema  ─→ AI prompt template
```

关键路径：
- **T-1** (Core Infrastructure) → **T-4** (MMV Split) → **T-5** (Message Bus Integration)

**T-2** (Schema & Loader) 和 **T-3** (Message Bus) 各自依赖 T-1，但互不依赖，可以并行。

### 2. 高风险任务 (High-Risk Tasks)

| 任务 | 风险 | 原因 | 缓解策略 |
|------|------|------|----------|
| **T-5** Message Bus Engine 集成 | HIGH | 修改 engine tick 循环，可能破坏 solver 稳定性 | 保留旧 tick 逻辑副本；失败时快速回滚 |
| **T-4** MMV 拆分 | MED | 拆分 330 行文件为 24+ 个文件，引入大量文件操作 | 逐步验证每个元件；每次 commit 可独立构建 |
| **T-6** AI Prompt Template | LOW | Schema 设计需迭代 | 包含丰富示例约束 |

**Fail-Fast 策略**: T-5 放在 Phase 2（而非 Phase 1），确保 Phase 1 交付一个稳定可用的垂直切片后再集成高风险的引擎修改。

### 3. 并行度分析 (Parallelism Analysis)

| Phase | 可并行任务 |
|-------|-----------|
| Phase 1 | T-2 和 T-3 可并行（都依赖 T-1 但互不依赖） |
| Phase 2 | T-4 的 8 个元件拆分中有 6 个是标准模式（无 IPowerEmitter），可以流水线式并行 |
| Phase 3 | T-7 的 Registry 扩展和 T-6 的 AI Prompt 可并行 |
| Phase 4 | T-8 的集成测试是串行的，但包含多个独立测试套件 |

### 4. 最小垂直切片 (Minimal Vertical Slice)

**Phase 1 交付的可测试切片**:
- Battery 元件率先完成 MMV 拆分
- ComponentMeta 可从 YAML 加载
- ComponentViewRegistry 能渲染 Battery
- Registry 混合注册旧 hard-coded + 新 meta
- 验收测试：旧 Battery 和新 Battery 在 UI 和 solver 中行为一致

### 5. 架构未显式声明的隐式依赖

| 从 | 到 | 说明 |
|---|---|------|
| `component_widget.dart` 重写 | `ComponentMeta` 必须有 `view` | Widget 渲染依赖 ViewMeta |
| `circuit_solver.dart` | `ConfigComponent.toStamp()` | Solver 必须处理非硬编码类的 stamp |
| `traits.dart` (IPowerEmitter) | `*_logic.dart` | 某些 Logic 层需实现 trait 接口 |
| `experiments.json` 序列化 | `ConfigComponent.serialize()` | 实验保存/加载必须序列化配置元件 |
| `index.dart` barrel | 所有新 `components/` 子目录 | barrel 文件需要导出所有新模块 |

---

## 📋 Task Dependency Graph (Mermaid)

```mermaid
graph TD
    subgraph "Phase 1: Foundation"
        T1["T-1: Core Infrastructure<br/>ComponentMeta + ConfigComponent<br/>~4 files"]
        T2["T-2: Schema & Loader<br/>YAML parser + Validator<br/>~3 files"]
        T3["T-3: Message Bus<br/>ComponentMessageBus<br/>~1 file"]
    end

    subgraph "Phase 2: MMV Split"
        T4A["T-4a: Battery MMV<br/>参考实现"]
        T4B["T-4b: Resistor + Switch<br/>标准模式 ×2"]
        T4C["T-4c: Bulb + Wire<br/>IPowerEmitter 模式"]
        T4D["T-4d: Voltmeter + Ammeter<br/>仪器模式"]
        T4E["T-4e: BurntBulb<br/>边缘元件"]
    end

    subgraph "Phase 3: Integration"
        T5["T-5: Registry + Engine<br/>Hybrid registration + Tick<br/>~2 files"]
        T6["T-6: AI Prompt Template<br/>Schema prompt + Examples<br/>~1 file"]
        T7["T-7: Widget Registry<br/>ComponentViewRegistry<br/>~2 files"]
    end

    subgraph "Phase 4: Validation"
        T8["T-8: Integration Tests<br/>AC-1 ~ AC-8<br/>~1 test dir"]
    end

    T1 --> T2
    T1 --> T3
    T1 --> T4A
    T2 --> T6
    T3 --> T5
    T4A --> T4B
    T4A --> T4C
    T4B --> T4D
    T4C --> T4E
    T4A --> T7
    T4B --> T7
    T4C --> T7
    T4D --> T7
    T4E --> T7
    T5 --> T8
    T6 --> T8
    T7 --> T8

    style T1 fill:#e1f5fe
    style T2 fill:#e1f5fe
    style T3 fill:#e1f5fe
    style T4A fill:#fff3e0
    style T5 fill:#f3e5f5
    style T8 fill:#e8f5e9
```

---

## 📅 Execution Plan by Task

### Phase 1: Foundation (Infrastructure Layer)

#### T-1: Core Infrastructure — ComponentMeta + ConfigComponent

| 属性 | 内容 |
|------|------|
| **Depends on** | None (foundation) |
| **Files to touch** | `lib/core/contracts/component_meta.dart` (NEW), `lib/core/contracts/config_component.dart` (NEW) |
| **Rationale** | 这两个文件是整个架构的基石。所有后续模块都依赖它们。必须先完成以建立类型契约。 |
| **Risk** | LOW — 纯数据类，无运行时依赖 |

**Acceptance Criteria**:
- ✅ `ComponentMeta` 是不可变值类型，支持 `fromJson`/`toJson` 序列化
- ✅ `ConfigComponent` 完整实现 `IExperimentComponent<Map<String,dynamic>, List<double>>`
- ✅ `ConfigComponent.toStamp()` 能从 `ComponentMeta.stamp` 模板 + `props` 解析出 stamp entries
- ✅ `flutter analyze` 在 T-1 完成后无 errors

---

#### T-2: Schema & Loader — YAML Config Parser + Validator

| 属性 | 内容 |
|------|------|
| **Depends on** | T-1 (ComponentMeta 的 fromJson 需要先有定义) |
| **Files to touch** | `lib/core/config/schema.dart` (NEW), `lib/core/config/validator.dart` (NEW), `lib/core/config/loader.dart` (NEW) |
| **Rationale** | 配置系统必须能读取 YAML、校验 schema、反序列化为 ComponentMeta。这是"配置驱动"的前提条件。 |
| **Risk** | LOW — `yaml` 是 Flutter 内置包，无外部依赖 |

**Acceptance Criteria**:
- ✅ `YamlConfigLoader.loadYaml()` 能正确解析 `battery.component.yaml` 并返回 `ComponentMeta`
- ✅ `ComponentConfigValidator` 能检测缺失 required 字段、类型错误、无效枚举值
- ✅ 校验失败的输入返回结构化的错误列表（非异常抛出）
- ✅ 加载的 `ComponentMeta` 与硬编码 `batteryMeta` 对象等价（通过 `==` 比较）

---

#### T-3: Component Message Bus — Independent Inter-Component Communication

| 属性 | 内容 |
|------|------|
| **Depends on** | T-1 (ConfigComponent 需要发送/接收消息) |
| **Files to touch** | `lib/core/contracts/message_bus.dart` (NEW) |
| **Rationale** | 用户明确要求"独立通信"。消息总线必须在任何引擎集成之前就完成并独立可测试。 |
| **Risk** | MED — 递归消息投递的边界情况需要仔细处理 |

**Acceptance Criteria**:
- ✅ `send()` 支持单播 (recipient=特定 ID) 和广播 (recipient='all')
- ✅ 投递期间 `send()` 不递归触发，消息进入队列延迟投递
- ✅ `off()` 正确移除特定 handler，不影响同元件的其他 handler
- ✅ `clear()` 在 experiment 卸载时释放所有资源
- ✅ 消息延迟 < 1ms（本地 Dart 函数调用）

---

### Phase 2: MMV Split (Domain Layer — Circuit Components)

#### T-4: Per-Component MMV Split — All 8 Components

| 属性 | 内容 |
|------|------|
| **Depends on** | T-1, T-2 (Loader 能读取 YAML) |
| **Files to touch** | `lib/domains/circuit/components/` 以下 8 个子目录 × 4 文件/子目录 |
| **Rationale** | 这是"原子化"的核心工作。每个元件从 God File 中独立出来，建立 MMV 三层分离。 |
| **Risk** | MED — 文件数量多（预计 32+ 个新文件），容易遗漏 export 或 barrel |
| **顺序策略** | Battery 先做参考实现 → 验证模式 → 其余 7 个快速复制调整 |

**子任务分解**:

##### T-4a: Battery — Reference Implementation

| 属性 | 内容 |
|------|------|
| **Files** | `battery/battery.component.yaml`, `battery/battery_model.dart`, `battery/battery_logic.dart`, `battery/battery_view.dart`, `battery/battery_meta.dart` |
| **AC** | - ✅ `battery_model.dart` 中 `BatteryProps` 是不可变值类型（`const` constructor） |
| | - ✅ `battery_logic.dart` 中 `BatteryStampLogic.toStamp()` 是纯函数，无副作用 |
| | - ✅ `battery_view.dart` 中 `BatteryWidget` 只依赖 `ComponentMeta` + `props`，不依赖 `Battery` 类 |
| | - ✅ `battery_meta.dart` 中的 `ComponentMeta` 与 Loader 解析 YAML 的结果等价 |

##### T-4b: Resistor + Switch — Standard Pattern (no IPowerEmitter)

| 属性 | 内容 |
|------|------|
| **Files** | 2 组 × 4 文件 = 8 个文件 |
| **Pattern** | 1. Props 类 (immutable) → 2. StampLogic (pure function) → 3. Widget (data-driven) → 4. Meta (ComponentMeta 常量) |
| **AC** | - ✅ 新模式生成的 stamp 与旧 hard-coded `toStamp()` 结果完全一致 |
| | - ✅ Widget 渲染不需要任何 hard-coded if/else |

##### T-4c: Bulb + Wire — IPowerEmitter / ILightEmitter Pattern

| 属性 | 内容 |
|------|------|
| **Files** | 2 组 × 4 文件 = 8 个文件 |
| **Pattern** | 同上，但 Logic 层需实现 `IPowerEmitter` 和/或 `ILightEmitter` 接口 |
| **AC** | - ✅ `BulbStampLogic` 实现 `IPowerEmitter`，并正确计算 `actualPower` |
| | - ✅ `BulbStampLogic` 实现 `ILightEmitter`，`luminousFluxLumen` 基于 actualPower 计算 |
| | - ✅ 旧 `OverloadBulbRule` 能正确识别新模式的 Bulb（通过 `is IPowerEmitter`） |

##### T-4d: Voltmeter + Ammeter — Instrument Pattern

| 属性 | 内容 |
|------|------|
| **Files** | 2 组 × 4 文件 = 8 个文件 |
| **Pattern** | Props 含特殊默认值（`double.infinity`, `0.0`）；Widget 渲染为仪器样式 |
| **AC** | - ✅ Voltmeter stamp 默认值 `double.infinity` 正确传递 |
| | - ✅ Ammeter stamp 默认值 `0.0` 正确传递 |

##### T-4e: BurntBulb — Edge Case

| 属性 | 内容 |
|------|------|
| **Files** | 1 组 × 4 文件 = 4 个文件 |
| **Note** | 边缘元件，但需验证 config 能否表达"只能由 reaction 生成，不直接出现在 palette" |
| **AC** | - ✅ BurntBulb config 含 `hidden: true` 标记（不显示在元件面板） |

---

**T-4 合并 AC (Phase 2 结束时的完整验收)**:
- ✅ `components.dart` 从 330 行缩减为仅含 `export` barrel（≤ 10 行）
- ✅ 新增 8 个 YAML 配置文件全部通过 schema 校验
- ✅ 旧 `Battery(id, props)` 调用方式仍然有效（向后兼容验证）
- ✅ `flutter analyze` 在 T-4 完成后无 errors、无 warnings

---

### Phase 3: Integration (Runtime + UI + AI)

#### T-5: Registry + Engine — Hybrid Registration & Tick Integration

| 属性 | 内容 |
|------|------|
| **Depends on** | T-1, T-2, T-3, T-4 |
| **Files to touch** | `lib/runtime/registry.dart` (MODIFY), `lib/runtime/engine.dart` (MODIFY) |
| **Rationale** | 这是"向后兼容"和"独立通信"的交汇点。Registry 必须同时支持旧 factory 和新 meta；Engine tick 循环需要处理消息队列。 |
| **Risk** | **HIGH** — 修改 engine tick 循环，可能破坏 solver 稳定性和现有实验 |

**Acceptance Criteria**:
- ✅ `ComponentRegistry.registerMeta(ComponentMeta)` 成功注册配置元件
- ✅ `ComponentRegistry.createGeneric(domain, kind, id, props)` 自动判断使用 hard-coded 还是 config-driven
- ✅ `ComponentRegistry.getMeta(domain, kind)` 对 hard-coded 元件返回正确的 `ComponentMeta`
- ✅ `InteractionEngine.tick()` 在 solve 前后分别处理消息队列（pre-tick / post-tick）
- ✅ 消息处理不会导致 solver 结果不一致（消息变更在下一轮 tick 的 solve 中生效）
- ✅ 现有实验（OldBattery + OldResistor 电路）运行结果与修改前完全一致（比特级验证）

---

#### T-6: AI Prompt Template — Natural Language → Component Config

| 属性 | 内容 |
|------|------|
| **Depends on** | T-2 (Schema 必须稳定) |
| **Files to touch** | `.workflow/prompts/component-generation.yaml` (NEW) |
| **Rationale** | AI 生成配置是用户明确需求。Prompt 模板的质量直接决定 LLM 输出的有效性。 |
| **Risk** | LOW — 纯静态文件，不影响运行时 |

**Acceptance Criteria**:
- ✅ Prompt 模板包含完整 JSON Schema + 中文说明 + 3+ 个示例
- ✅ 示例覆盖：电源、电阻、开关（不同 stamp 类型）
- ✅ LLM 生成 Thermistor 配置时，schema validation 通过率 ≥ 90%
- ✅ 包含约束指令（min/max、required fields、enum values）

---

#### T-7: Component View Registry — Dynamic UI Rendering

| 属性 | 内容 |
|------|------|
| **Depends on** | T-1, T-4 (所有元件的 ViewMeta 必须先存在) |
| **Files to touch** | `lib/widgets/component_view_registry.dart` (NEW), `lib/widgets/component_widget.dart` (MODIFY) |
| **Rationale** | UI 层必须从 hard-coded if/else 切换到数据驱动的渲染。这是"View 独立演进"的关键。 |
| **Risk** | MED — Widget 渲染变更可能影响现有 Canvas 布局和手势识别 |

**Acceptance Criteria**:
- ✅ `ComponentViewRegistry.build(kind)` 对未注册自定义 builder 的 kind，fallback 到 `_GenericComponentView`
- ✅ `_GenericComponentView` 正确渲染所有 8 个元件的形状、图标、颜色
- ✅ Battery 可注册自定义 builder 覆盖通用渲染（验证覆盖机制）
- ✅ 旧 `component_widget.dart` 中的 if/else 代码被完全移除，替换为 registry 调用
- ✅ Canvas 上的元件位置 (anchor)、拖拽、点击与修改前完全一致

---

### Phase 4: Validation (Testing & Migration Verification)

#### T-8: Integration Tests — AC-1 ~ AC-8 Full Verification

| 属性 | 内容 |
|------|------|
| **Depends on** | T-1 ~ T-7 (所有代码完成) |
| **Files to touch** | `test/config/` (NEW dir), `test/components/` (NEW dir), `test/message_bus_test.dart` (NEW), etc. |
| **Rationale** | 验证是交付的门槛。每个 AC 必须有对应的自动化测试。 |
| **Risk** | LOW — 测试代码不影响生产系统 |

**Acceptance Criteria by AC**:

| AC | 测试方法 | 通过标准 |
|----|---------|---------|
| AC-1 | `config_validator_test.dart` — 提供 10 个有效 + 10 个无效 YAML 样本 | 有效样本全 Pass，无效样本全 Fail |
| AC-2 | `factory_test.dart` — 用 meta 创建 Battery，比较 stamp 与 hard-coded | stamp entries 浮点误差 < 1e-9 |
| AC-3 | 文件系统验证 — 确认每个元件独立目录，barrel 正确导出 | `ls components/` 显示 8 个子目录 |
| AC-4 | `mmv_test.dart` — 修改 Model，监听 View rebuild count | Logic 调用次数 = 1，View rebuild 次数 = 1 |
| AC-5 | `message_bus_test.dart` — Switch 发送消息，Bulb 接收 | 消息从发送到接收 < 1ms |
| AC-6 | AI Prompt 端到端 — 用 LLM API 生成 10 个元件配置 | ≥ 9 个通过 schema validation |
| AC-7 | `backward_compat_test.dart` — 旧代码路径完整运行 | 与基线 solver 输出完全一致 |
| AC-8 | `component_removal_test.dart` — 删除一个元件目录后热重载 | 无异常，剩余元件正常工作 |

---

## 🔄 Rollback Strategy (回滚策略)

### 回滚触发条件

| 条件 | 动作 |
|------|------|
| `flutter analyze` 在任一 Phase 后出现 errors | **停止**，修复 errors 后再继续 |
| T-5 Engine tick 修改导致现有实验结果变化 | **回滚到 T-4  commits**，隔离 T-5 问题 |
| 任一 AC 测试在 T-8 阶段失败 | **定位到对应 Task**，重新执行该 Task 并调整 |
| build 时间增加 > 50% | **检查是否过度抽象**；简化非关键路径的类层次 |

### 回滚操作

```bash
# 回滚到 T-4 Phase 2 完成状态（Engine 修改之前）
git checkout <T-4-commit-sha>
# 或
# 保留 T-5 之前的分支副本
git branch backup/phase2-done
git reset --hard HEAD~N  # N = T-5 涉及的 commit 数
```

### 最低可交付物 (Minimum Viable Deliverable)

如果完整计划无法按时完成，**Phase 1 + T-4a (Battery 参考实现) + T-7 (Widget 简化)** 构成一个可独立交付的垂直切片：
- Core infrastructure 就位
- 一个元件（Battery）完整走通 config → meta → stamp → view 全流程
- UI 从 if/else 切换到 registry 渲染
- 验收：Battery 配置化后功能与旧版一致

---

## 📊 Estimated Effort & Timeline

| Phase | Tasks | Estimated Files | Complexity | Parallelizable |
|-------|-------|----------------|-----------|---------------|
| Phase 1 | T-1, T-2, T-3 | ~8 files + 3 新目录 | Medium | T-2 ∥ T-3 |
| Phase 2 | T-4a~e | ~32 files + 8 新目录 | Medium-High | T-4b, T-4c, T-4d 可流水线并行 |
| Phase 3 | T-5, T-6, T-7 | ~5 files (modify 2) | High | T-6 ∥ T-7 |
| Phase 4 | T-8 | ~6 test files | Medium | 测试可并行运行 |

**Total New Files**: ~51  
**Total Modified Files**: ~5 (registry.dart, engine.dart, component_widget.dart, index.dart, components.dart)  
**Total New Directories**: 8 (components/*) + 3 (config/, prompts/, test/*)

---

## 📍 Workflow Progress: 4/7 stages completed

- ✅ 1. INIT — Project initialized
- ✅ 2. ANALYSE — 7 requirements (R-1~R-7), 8 ACs (AC-1~AC-8)
- ✅ 3. ARCHITECT — 6 new modules, hybrid strategy, Mermaid diagrams
- 🔄 4. PLAN — In Progress
- ⬜ 5. CODE
- ⬜ 6. TEST
- ⬜ 7. FINISHED

---

## 🛑 执行计划审查点 (Plan Review Gate)

> 以上是执行计划。请审查后做出决定：
> 1. ✅ **批准** — 继续到 CODE 阶段
> 2. ❌ **拒绝** — 需要修改（请说明修改意见）
> 3. ⚠️ **有保留地批准** — 继续但记录风险
>
> **请回复 1/2/3 或直接说明您的意见。**
