# 🔒 EGPLab 架构准则（项目第一准则 · 硬性规范）

> **文档类型**：Rule（规则，非说明）
> **强制等级**：MUST — 违反即架构违规
> **生效范围**：所有 `/wf` 任务的 ANALYSE / ARCHITECT / PLAN / CODE 阶段
> **生效日期**：2026-05-11
> **审批记录**：DEC-2026-05-J（详见 `architecture.md` 决策索引）
> **变更流程**：修改本文件必须另起一个 `/wf` 治理任务，不得单独提交
> **配套记忆**：`[[memory:2q03lm2g]]`

---

## §1 为什么有这份文件

项目在 2026-05 两次连续踩坑：
1. 误把"原子化 / 组件化 / 积木化 / 配置化"四原则字面理解为"拆得越细越好"，差点设计出 5 个 system 的 god system 拆分方案
2. 仅靠 `architecture.md §0.4` 内嵌的准则记录不足以拦截违规——文档太长，Agent 在做设计时不一定主动读到

本文件因此成为：
- ✅ 单一权威源（Single Source of Truth）
- ✅ 每次 ARCHITECT 阶段**必读的硬门禁**（见 §5）
- ✅ 可机械勾选的检查清单（见 §6 / §7）

任何"我觉得拆这样更好"的直觉判断，必须先过 §3 三轴判定法的机械流程。

---

## §2 四原则的字面误读 → 三轴本意校准

| 原则 | ❌ 字面误读 | ✅ 三轴本意 |
|-----|-----------|----------|
| **原子化** | 拆得越细越原子 | 一个 system = 一个变化理由（SRP） |
| **组件化** | 类越多越组件化 | 边界清晰 + 能独立测试 + 无跨组件状态依赖 |
| **积木化** | 文件越多越积木 | user-facing 可重组的最小有意义单位 |
| **配置化** | YAML 越多越配置 | 业务参数走数据、算法逻辑走代码 |

**核心真相**：颗粒度数字不是关键，**沿什么轴切分**才是关键。

---

## §3 三轴判定法（唯一官方判定流程）

所有"要不要拆成两个？"的决策必须**按顺序**回答三个问题，任一不满足即不拆。

### Axis 1 · 演化轴（Reason to Change / SRP）

> 边界两侧未来是否因**不同原因**变化？

- 若两侧因**相同原因**同步变化 → **合并**
- 若两侧因**不同原因**独立变化 → 进入 Axis 2 候选切分

**反例（应合并）**：MNA 求解内部的「拓扑 → 矩阵 → LU 分解 → 回写」——都因"线性代数求解算法变更"而同步变化
**正例（应切分）**：`OverloadCheckSystem` vs `MnaSolverSystem`——前者因"过载规则变更"变化，后者因"求解算法变更"变化

### Axis 2 · 数据流密度（Data Coupling Density, DCD）

> 跨边界的临时字段与两侧代码量之比

DCD = 跨边界 transient 字段数 / 两侧代码总行数

- **DCD ≥ 0.3** → **强烈合并信号**（切分会产生大量胶水代码）
- **DCD ≤ 0.1** → 可以拆
- **0.1 < DCD < 0.3** → 视 Axis 1 + Axis 3 综合判断

**反例（应合并）**：浮力求解内部 4 步共享 `volumeDisplaced / depthSubmerged / buoyancyForce / gravityForce` 四个临时量，DCD > 0.5
**正例（应切分）**：`BuoyancyEquilibriumSystem` vs `BuoyancyResultWriteSystem`——只跨一个 `BuoyancyResult` 字段，DCD < 0.05

### Axis 3 · 测试可独立性

> 两侧能否**独立**测试（不依赖对方的具体实现）？

判据：**Mock 代码量 > 实现代码量 → 假独立，必须合并**

- **真独立**：每边可以用轻量 stub 跑测 → 可以拆
- **假独立**：测试 A 需要 mock 掉 B 一半逻辑 → 合并

**反例（假独立，应合并）**：把 MNA 求解的"拓扑分析"单独拆出，但测试它时必须喂假矩阵 + 假回写接口
**正例（真独立）**：`RayEmitSystem` 单独测只需放一个光源和一面墙，不依赖任何折射逻辑

### §3.4 YAGNI 兜底（Rule of Three）

即使三轴都"显示可拆"，若当前只有 **1 个使用场景**，仍然**不拆**（过度抽象反模式）。
只有当第 3 个场景出现时，抽象才值得。

### §3.5 参数分类判定法（Intrinsic vs Derived · C30/D23 操作方法）

> **问题根因**：浮力域"物体变大导致下沉"bug 的本质是**把派生量当本征量处理**——`averageDensity = mass / volume` 让体积变化时密度联动变化，而物理上密度是物质本征属性、不应因体积调整而改变。

所有涉及物理量参数的实验，在 ANALYSE / ARCHITECT 阶段**必须**对 Q5（可调属性）中的每个参数执行以下三步分类：

#### Step 1 · 识别本征量（Intrinsic）

本征量是**物质/系统固有属性**，不因其他参数调整而变化。判定标准（满足任一即为 Intrinsic）：

| 判据 | 说明 | 示例 |
|------|------|------|
| 物质常数 | 由材料种类决定，查表可得 | `density`（物质密度）、`refractiveIndex`（折射率）、`specificHeat`（比热容） |
| 独立可调 | 用户/实验者可以独立改变，改变时不需要联动其他参数 | `volume`（物体体积，可通过换大/小物体改变） |

#### Step 2 · 识别派生量（Derived）

派生量由本征量**计算得出**，不能独立变化。判定标准（满足任一即为 Derived）：

| 判据 | 说明 | 示例 |
|------|------|------|
| 公式依赖 | 可由 Intrinsic 参数通过物理公式直接计算 | `mass = density × volume`、`focalLength = radius / 2` |
| 联动约束 | 一个 Intrinsic 变化时，此量必须联动更新 | `volume` 变 → `mass` 必须跟着变（如果 `density` 不变） |

#### Step 3 · 填写 EDD §3 参数联动声明表

对每组参数，必须声明：

```
| 参数 | 分类 | 依赖公式 | 联动方向 |
|------|------|---------|---------|
| density | Intrinsic（物质常数） | — | density 不变 → mass 联动 |
| volume | Intrinsic（独立可调） | — | volume 变 → mass 联动 |
| mass | Derived | mass = density × volume | ← 密度×体积 |
```

**违反判定**（= C30 FAIL）：
- ❌ 派生量被当作本征量存储（如 `averageDensity` 字段从 `mass/volume` 计算）
- ❌ 本征量变化时未联动派生量（如 `volume` 变但 `mass` 不变）
- ❌ 两个本征量之间写入了不必要的联动（如改 `volume` 时自动改 `density`）

**跨学科适用示例**：

| 学科 | 本征量 | 派生量 | 公式 |
|------|--------|--------|------|
| 浮力 | density, volume | mass | mass = density × volume |
| 光学 | refractiveIndex, angleOfIncidence | angleOfRefraction | n₁sinθ₁ = n₂sinθ₂ |
| 杠杆 | armLength, appliedForce | torque | τ = F × L |
| 电路 | resistance, voltage | current | I = V / R |
| 化学 | molarMass, moles | mass | mass = M × n |

---

### §3.6 物理常数单一来源原则（Physical Constant SSOT · C33/C34/D28/D29 操作方法）

> **问题根因**：多域实验中 `gravity = 9.8`、`waterDensity = 1000.0`、`nAir = 1.0` 等物理常数散落在 Component 默认值、System fallback、Canvas 硬编码、Factory 构造器中。任何一个位置值不一致或未随知识库更新，都会导致"公式正确但现象违背物理"的隐蔽 Bug——而 §3.5 只覆盖了本征/派生错位，无法防御此类问题。

#### 问题类别定义

"违背物理本质"是比"本征/派生错位"更广泛的问题类别，包含 6 个子类：

| 编号 | 子类 | 描述 | 现有覆盖 | 典型违规 |
|------|------|------|---------|---------|
| **P1** | 物理常数硬编码 | 物理常数未通过 ECS Component 作为唯一来源，散落在代码多处 | 无（D9 "no magic number" 过于笼统） | `gravity: 9.8` 出现在 4 个文件 6 处 |
| **P2** | 单位混淆 | 同一物理量在不同层使用不同单位且缺少转换 | Anti-B4 仅限 buoyancy 域 | 电路域电压混用 V/mV |
| **P3** | 守恒律违反 | 系统演化过程中守恒量（能量、动量、电荷）未保持 | C30/D23 仅覆盖参数联动 | 电路域 KCL/KCL 违反 |
| **P4** | 量纲不一致 | 公式两端量纲不匹配 | 无 | 力=质量×速度（应为加速度） |
| **P5** | 物理常数作用域泄漏 | 域 A 的常数被域 B 直接引用而非通过共享 Component | 无 | circuit 域直接读 buoyancy 域的 g |
| **P6** | 物理常数值过时 | 知识库更新后代码中旧值未同步 | 无 | g 从 9.8 更新为 9.80665 但代码未同步 |

#### 7 条强制要求

所有涉及物理常数的实验，在 ANALYSE / ARCHITECT / CODE 阶段**必须**遵守：

1. **SSOT 原则**：每个物理常数必须有且仅有一个来源——`<domain>.json` 的 `constants` 数组。代码中不得出现裸物理常数（magic number），必须通过 ECS Component 读取。
2. **Component 归口**：每个域的物理常数必须封装在 `<Domain>EnvironmentComponent` 中（如 `LeverEnvironmentComponent.gravity`）。该 Component 是代码访问常数的唯一入口。
3. **来源注释**：Component 中每个常数字段的默认值必须附 `// Source: <domain>.json <constantName>` 注释。Factory 构造器和 System fallback 同理。
4. **Fallback 条件注释**：System 中使用 `?? defaultValue` fallback 时，必须附 `// Fallback: when <condition>` 注释说明何时触发。
5. **知识库完整性**：`<domain>.json` 的 `constants` 数组必须覆盖该域所有使用的物理常数。空 `constants: []` 表示该域无物理常数（必须确认）。
6. **跨域反模式注册**：physics.json 顶层 `crossDomainAntiPatterns` 数组必须包含 P1-P6 的跨域通用检查规则，供 `KnowledgeBackedValidator` 在 CODE 阶段自动校验。
7. **单位分析注释**：关键物理公式的实现必须附单位分析注释（如 `// [kg/m³] × [m/s²] × [m³] = [N]`），确保量纲一致。

**违反判定**（= C33/C34 FAIL 或 D28/D29 FAIL）：
- ❌ 代码中出现裸物理常数（如 `gravity: 9.8` 无来源注释 = 违反 D28）
- ❌ `<domain>.json` 中 `constants` 为空但代码中使用了物理常数（= 违反 C33）
- ❌ Component 常数字段无来源注释（= 违反 C34）
- ❌ System fallback 无触发条件注释（= 违反 D28）
- ❌ 关键公式无单位分析注释（= 违反 D29）
- ❌ 跨域直接引用常数而非通过共享 Component（= 违反 P5）

**跨学科适用示例**：

| 域 | EnvironmentComponent | 常数字段 | 来源 |
|----|---------------------|---------|------|
| buoyancy | BuoyancyEnvironmentComponent | gravity, waterDensity | physics.json buoyancy.constants |
| lever | LeverEnvironmentComponent | gravity | physics.json lever.constants |
| optics | OpticsEnvironmentComponent | nAir | physics.json optics.constants |
| circuit | CircuitEnvironmentComponent | — | 无物理常数 |
| oscillator | OscillatorEnvironmentComponent | gravity | physics.json oscillator.constants |

---

## §4 五条反模式清单（违反即违规）

| 反模式 | 描述 | 检测方法 |
|-------|------|---------|
| **God System** | 一个 system 承担多种无关职责（违反 Axis 1） | system 名含 `...AndXxx` / `...OrXxx` / `Main...System` |
| **数据流断裂** | 强行切开 DCD 高的边界，产生大量临时组件作胶水 | 临时组件比正式组件多 |
| **假独立** | 号称独立但测试必须 mock 对方（违反 Axis 3） | 测试中 mock 行数 > 被测实现行数 |
| **配置化越界** | 算法逻辑被参数化进 YAML，改参数改行为 | YAML 中出现函数名、条件分支、公式 |
| **过度泛化** | 仅 1 个使用场景就抽象接口（违反 §3.4） | 接口实现数 = 1，且无真实第二用例需求 |

---

## §4.5 学科扩展与常识正确性门禁（横向基础设施 + 纵向标准化）

> **核心原则**：EGPLab 不是为当前 4 个物理领域（`buoyancy` / `optics` / `lever` / `circuit`）写死的实验集合，而是面向未来所有新学科和新实验的可复用科学实验基础设施。

### §4.5.1 横向扩展：面向所有新学科，而非绑定现有物理域

任何新增实验、领域、system、组件、schema、validator 或知识库设计，必须默认面向未来学科扩展：

- **未来学科范围**：化学、生物、地理、天文、热力学、电磁学、材料学，以及尚未列出的科学领域。
- **基础设施优先**：如果一个能力对多个学科可能通用，应优先沉淀为 `core` / contract / schema / registry / loader / validator，而不是写进某个现有 domain。
- **领域实现后置**：具体学科 domain 只承载该学科的模型、system、canvas、component registry 与实验资源，不得把跨学科机制硬编码在 domain 内。
- **已有 4 域不得成为隐式边界**：任何 ARCHITECT 文档若只证明方案适用于 `buoyancy` / `optics` / `lever` / `circuit`，但没有说明如何被新学科复用，视为架构论证不完整。
- **Rule of Three 校准**：横向基础设施仍受 §3.4 约束。若当前只有 1 个真实使用场景，不得过度抽象；但 ANALYSE / ARCHITECT 必须明确记录未来第 2 / 第 3 个学科用例是否真实可预期。

### §4.5.2 纵向标准化：同一学科内不仅公式正确，还必须表现符合常识

同一学科内的实验实现必须同时满足三层正确性：

| 层级 | 必须验证什么 | 失败示例 |
|------|-------------|---------|
| **公式正确性** | 物理/化学/生物/地理等公式、单位、边界条件正确 | 浮力只算 `ρVg`，但忽略排开体积不能超过物体体积 |
| **行为正确性** | 实验对象的状态变化符合常识和学科规律 | 木块密度小于水却下沉；开关断开灯泡仍发光 |
| **表现正确性** | 视觉、动画、交互、时序与实验现象一致 | 杠杆左重右轻但画面向右倾；光线先折射后撞墙；烧毁灯泡仍显示高亮 |

因此，任何新增/修改实验必须在 ANALYSE / ARCHITECT 中显式回答：

1. **公式是否正确**：使用了哪些科学公式、单位、边界条件？
2. **视觉是否正确**：canvas / icon / position / tilt / color / opacity 是否表达了正确实验现象？
3. **行为是否正确**：状态机、交互、实体变化是否符合常识？
4. **时序是否正确**：事件发生顺序是否符合现实或通用教学方案？
5. **异常是否正确**：极端输入、非法组合、边界值是否以符合常识的方式处理？

### §4.5.3 必交付物：Scientific Correctness Matrix

每个新增/修改实验或学科 domain，在 ANALYSE / ARCHITECT 阶段必须附带：

```
### Scientific Correctness Matrix: <domain / experiment>
| 维度 | 判定问题 | 设计证据 | 验证方式 | 结论 |
|------|---------|---------|---------|------|
| 横向扩展 | 是否可迁移到未来新学科？ | <core/contract/schema/registry 复用点> | <第2/第3学科用例或不抽象理由> | PASS/FAIL/豁免 |
| 公式正确 | 公式、单位、边界条件是否正确？ | <公式与参数说明> | <单元测试/黄金值/边界测试> | PASS/FAIL |
| 行为正确 | 状态变化是否符合科学常识？ | <状态机/system 说明> | <行为测试/e2e测试> | PASS/FAIL |
| 视觉正确 | 画面是否符合实验现象？ | <canvas/icon/position/tilt/color 说明> | <widget/golden/结构测试> | PASS/FAIL |
| 时序正确 | 事件先后顺序是否符合现实/教学方案？ | <tick/system order/interaction flow> | <时序测试/集成测试> | PASS/FAIL |
| 异常正确 | 极端值和非法组合是否合理处理？ | <guard/validator/error code> | <negative test> | PASS/FAIL |
最终决议：✅ 可进入 PLAN / ❌ 退回设计 / ⚠️ 申请豁免
```

### §4.5.4 原子化绘图（Canvas 纯消费原则 · 强制）

> **核心原则**：Canvas 只做一件事——按给定坐标和状态绘制。不得包含物理计算、边界约束或位置决策逻辑。这是 §2 原子化原则（一个模块 = 一个变化理由）在渲染层的直接应用。

#### §4.5.4.1 为什么 Canvas 必须纯消费

EGPLab 在 2026-05 的浮力实验中反复踩坑：
1. **穿模反复出现**：Canvas 内部计算位置时，边界 clamp 逻辑与物理状态脱节，导致物体穿透容器底
2. **位移跳变**：Canvas 既做物理计算又做渲染，参数变化时无法区分"物理位置"和"渲染位置"，导致瞬间跳变
3. **测试不可达**：Canvas 内的位置逻辑无法被单元测试覆盖，只能靠人眼观察
4. **复用不可行**：每个 domain Canvas 都私有实现 `_animatedY / _targetY / clamp`，无法统一审查

**根因**：Canvas 承担了"绘制"以外的额外职责，违反了 §2 原子化原则。Canvas 的唯一变化理由应该是"UI 框架变更 / 视觉风格变更"，而不是"物理模型变更 / 场景布局变更"。

#### §4.5.4.2 强制要求

1. **Canvas 不含物理计算**：Canvas 代码中不得出现 `density * volume * gravity`、`ρVg`、`F = ma` 等物理公式或其派生计算
2. **Canvas 不含边界约束**：Canvas 代码中不得出现 `clamp / min / max / if (y > bottom)` 等位置约束逻辑
3. **Canvas 不含位置决策**：Canvas 不得根据物理状态（如 `verticalState == 'floating'`）计算 Y 坐标——这是描述场景的职责（见 §4.5.5）
4. **Canvas 消费不可变快照**：Canvas 通过 `RenderSnapshot` 消费坐标和状态，不持有 `World / Provider` 引用，不实时查询 ECS 组件
5. **位移过渡只做插值**：Canvas 的过渡逻辑仅负责"从旧坐标平滑移动到新坐标"，不改变目标坐标本身。返回 `null` = snap 无动画（仅在确认不会造成视觉问题时允许）

#### §4.5.4.3 合规检查表

| 检查项 | 判定依据 | 违反示例 |
|--------|---------|---------|
| Canvas 零物理逻辑 | Canvas 不 import 任何 system / component 中的物理计算函数 | Canvas 中有 `density * volume * gravity` |
| Canvas 零边界逻辑 | Canvas 中无 `clamp / min / max / if (y > bottom)` | Canvas 中包含 `clamp` 或 `if (y > bottom)` |
| Canvas 零位置决策 | Canvas 不根据物理状态计算坐标 | Canvas 中根据 `verticalState` 计算 Y 坐标 |
| RenderSnapshot 不可变 | Snapshot 是 `const` 构造，只从 Resource 读取 | Snapshot 持有 World 引用并实时查询 |
| 位移平滑过渡 | Canvas 对坐标变化有 lerp/animation | 密度从 500→2000 时物体瞬间出现在底部 |
| 上升也有过渡 | 物体上浮时也要缓缓上升 | 密度减少时物体瞬间回到水面 |

#### §4.5.4.4 元件化绘制（Canvas 按元件分发 · 强制）

> **核心原则**：Canvas 必须按物理元件分发绘制，而非统一绘制。每个物理元件（物体、力箭头、容器壁、水面、支点、砝码、灯泡、开关……）对应独立的绘制单元。一个 `CustomPainter` 只绘制一种元件。禁止"超级 Painter"在一个 `paint()` 中绘制多种异构元件。

##### 为什么必须元件化

EGPLab 在 2026-05 的实践中发现：
1. **杠杆域** `_LeverPainter` 在一个 `paint()` 中绘制 beam + tickMarks + weights + fulcrum 四种异构元件，导致：(a) 新增元件类型必须修改现有 Painter；(b) 一个元件的绘制 bug 影响其他元件；(c) 无法独立测试单个元件的绘制逻辑
2. **浮力域** 把水面、容器壁、力箭头拆成 3 个全局场景层 Painter，而非按元件拆分，导致力箭头与对应物体的视觉绑定分离
3. **电路域** `_CircuitComponentPainter` 已正确实现元件化：遍历 `snapshot.components`，每个元件按 `kind` 分发到 `PhysicsDraw.drawXxx()`——新增元件类型只需加一个 case + 一个 drawXxx，不修改其他元件

**根因**：统一绘制违反了 §2 原子化原则——一个 Painter 的变化理由应该是"该元件的视觉风格变更"，而不是"任何元件的视觉风格变更"。

##### 强制要求

1. **一个 CustomPainter 只绘制一种元件**：`_BeamPainter` 只画 beam，`_WeightPainter` 只画 weight，`_FulcrumPainter` 只画 fulcrum。禁止 `_LeverPainter` 绘制全部
2. **Canvas 按元件分发绘制**：`buildPainters()` / `buildEntityWidgets()` 中，每个元件类型对应独立的 `CustomPaint` widget 或 `ComponentWidget`
3. **新增元件零修改成本**：新增一种元件类型只需：(a) 在 Snapshot 中加一个元件数据类；(b) 新增一个 `PhysicsDraw.drawXxx()` 函数；(c) 在 Canvas 中新增一个 `CustomPaint` widget。不需要修改任何已有元件的绘制逻辑
4. **PhysicsDraw 提供原子绘制函数**：每种元件的绘制逻辑封装为 `PhysicsDraw.drawXxx(canvas, position, XxxOpts)` 静态方法，Canvas 通过 Opts 配置视觉参数，不直接操作物理数据
5. **全局场景装饰也按元件拆分**：水面、容器壁、背景网格等场景装饰，也应各自对应独立的 Painter，而非合并为一个 `_ScenePainter`

##### 参考实现（电路域 — 元件化绘制范本）

```
_CircuitComponentPainter.paint():
  for (final comp in snapshot.components) {
    switch (comp.kind) {
      case ComponentKind.bulb:
        PhysicsDraw.drawBulb(canvas, comp.position, BulbOpts(...));
      case ComponentKind.switch_:
        PhysicsDraw.drawSwitch(canvas, comp.position, SwitchOpts(...));
      case ComponentKind.battery:
        PhysicsDraw.drawBattery(canvas, comp.position, BatteryOpts(...));
      case ComponentKind.resistor:
        PhysicsDraw.drawResistor(canvas, comp.position, ResistorOpts(...));
    }
  }
```

特征：一个元件 = 一个 switch case = 一次 `PhysicsDraw.drawXxx()` 调用。新增元件类型只需加一个 case。

##### 反参考（杠杆域 — 统一绘制违规）

```
_LeverPainter.paint():
  _drawBeam(canvas, leftEndOffset, rightEndOffset);
  _drawTickMarks(canvas, beam, leftEndOffset);
  _drawWeights(canvas, beam, leftEndOffset, tiltRadians);
  _drawFulcrum(canvas, _pivotScreenX, _baselineY);

_drawSingleWeight():
  var side = (16 + 4 * sqrt(mass)).clamp(16.0, 60.0);  // ← Canvas 内含边界约束！
  side = side.clamp(8.0, maxSide);                        // ← 违反 §4.5.4 原子化绘图
```

问题：(a) 一个 Painter 画 4 种异构元件；(b) Canvas 内含 clamp 边界逻辑；(c) 新增元件必须修改 `_LeverPainter`

#### §4.5.4.5 扩展合规检查表（元件化维度）

| 检查项 | 判定依据 | 违反示例 |
|--------|---------|---------|
| 一个 Painter 一种元件 | CustomPainter 类只绘制单一元件类型 | `_LeverPainter` 画 beam + weights + fulcrum |
| Canvas 按元件分发 | buildPainters/buildEntityWidgets 中每种元件独立 CustomPaint | 一个 CustomPaint 覆盖多种元件 |
| 新增元件零修改成本 | 新增元件类型无需修改已有 Painter 代码 | 新增砝码类型要改 `_LeverPainter` |
| PhysicsDraw 原子绘制 | 每种元件有独立的 `PhysicsDraw.drawXxx()` | 元件绘制逻辑写在 Canvas 私有方法中 |
| 场景装饰按元件拆分 | 水面/容器壁/背景网格各自独立 Painter | 合并为一个 `_ScenePainter` |

---

### §4.5.5 描述场景与渲染场景彻底分离（EGPSpace 模式 · 强制）

> **核心原则**：所有存在物理实体位移或视觉位置变化的实验，必须将"描述场景"（决定渲染坐标）和"渲染场景"（按坐标绘制）在架构上彻底分离。两者因不同原因变化，三轴 Axis 1 判定应分离。

#### §4.5.5.1 为什么必须分离

| 场景 | 职责 | 变化理由 |
|------|------|---------|
| **描述场景** | 根据物理状态 + 场景几何，计算最终渲染坐标（含边界约束） | 物理模型变更 / 场景布局变更 |
| **渲染场景** | 按给定坐标和状态绘制 | UI 框架变更 / 视觉风格变更 |

两者变化理由不同 → Axis 1 判定为"应分离"。若合并，物理模型变更时被迫修改 Canvas，视觉风格变更时被迫审查物理逻辑——耦合成本高。

#### §4.5.5.2 EGPSpace 三层架构（唯一合规实现方式）

所有存在实体位移/位置变化的实验必须遵循 EGPSpace 三层架构：

| 层 | 职责 | 产出 | 变化理由 |
|----|------|------|---------|
| **描述场景**（System 层） | 根据物理状态 + 场景几何，计算最终渲染坐标（含边界约束） | `BodyReport.objRenderX/Y` | 物理模型变更 / 场景布局变更 |
| **数据桥接**（ECS Resource） | 不可变快照，每 tick 由 System 写入、由 Canvas 读取 | `BuoyancySolveResult` / `BuoyancyBodyReport` | 传输格式变更 |
| **渲染场景**（Canvas 层） | 纯粹按快照中的坐标和状态绘制，零物理/边界逻辑 | Widget / CustomPaint | UI 框架变更 / 视觉风格变更 |

**强制要求**：

1. **System 计算渲染坐标**：每个 domain 必须有一个 ResultWriteSystem（或等效 System），在 `postProcess` 阶段：
   - 读取场景几何配置（`XxxSceneConfig`，注册为 ECS Resource）
   - 根据物理状态计算实体在 Canvas 坐标系中的精确位置
   - 执行边界约束（clamp），确保坐标不穿透场景边界
   - 将 `objRenderX / objRenderY / isInBounds` 等渲染坐标写入 BodyReport

2. **SceneConfig 注册为 ECS Resource**：场景几何参数（容器边界、水面位置、桌面高度等）必须：
   - 定义为 `XxxSceneConfig` 不可变类
   - 由 Domain 在 `setupSystems()` 中注册为 ECS Resource
   - 由 System 在计算渲染坐标时读取
   - 不得硬编码在 Canvas 中

3. **RenderSnapshot 消费渲染坐标**：Canvas 必须通过不可变 RenderSnapshot 消费 System 产出的坐标：
   - `RenderSnapshot.fromProvider()` 从 ECS Resource 读取 BodyReport
   - Canvas 只使用 `position.dx / position.dy`（来自 `objRenderX/Y`）进行 Positioned 布局

#### §4.5.5.3 合规检查表

| 检查项 | 判定依据 | 违反示例 |
|--------|---------|---------|
| 渲染坐标由 System 计算 | BodyReport 包含 `objRenderX/Y` 字段 | Canvas 内部计算 `y = containerBottom - height` |
| 边界约束在 System 中执行 | System 代码中包含 `clamp(minY, maxY)` | Canvas 中包含 `clamp` 或 `if (y > bottom)` |
| SceneConfig 是 ECS Resource | Domain.setupSystems() 中调用 `setResource<XxxSceneConfig>()` | Canvas 中硬编码 `containerBottom = 580` |

#### §4.5.5.4 参考实现（浮力域）

```
描述场景:
  BuoyancyResultWriteSystem (postProcess)
    ├── 读取 BuoyancySceneConfig (ECS Resource)
    ├── 根据 verticalState + submergedFraction 计算 computedY
    ├── 执行 clamp(waterSurfaceY - bodyHeight, containerBottomY - bottomPadding - bodyHeight)
    └── 写入 BuoyancyBodyReport(objRenderX: centeredX, objRenderY: clampedY, isInBounds)

数据桥接:
  BuoyancySolveResult (ECS Resource) → Map<int, BuoyancyBodyReport>
  BuoyancyRenderSnapshot.fromProvider() → BuoyantBodySnapshot(position: Offset(report.objRenderX, report.objRenderY))

渲染场景:
  BuoyancyCanvas.buildEntityWidgets()
    └── Positioned(left: body.position.dx, top: body.position.dy)  // 直接使用快照坐标，零计算
```

### §4.5.6 新增反模式（违反即违规）

| 反模式 | 描述 | 检测方法 |
|-------|------|---------|
| **现有领域锁死** | 方案只适配当前 4 个物理 domain，新增学科必须复制粘贴改造 | 出现 `if domain == buoyancy/optics/lever/circuit` 且无 registry/contract |
| **公式正确但现象错误** | 数值计算对了，但视觉/行为/时序违背常识 | 测试只断言数值，不断言表现/状态/顺序 |
| **穿模** | 实体坐标突破容器/场景边界（System 未执行 clamp 或 Canvas 自行计算位置绕过 clamp） | Canvas 有 clamp 但未覆盖所有边界 / System 未 clamp / Canvas 自行计算位置 |
| **位移跳变** | 参数变化时实体瞬间跳到新位置而非平滑过渡 | Canvas 内无 lerp / animationFor 返回 null / 动画只覆盖下沉不覆盖上升 |
| **超级 Painter** | 一个 CustomPainter 在一个 paint() 中绘制多种异构元件（违反 §4.5.4.4 元件化绘制） | `_LeverPainter` 绘制 beam + tickMarks + weights + fulcrum；新增元件必须修改已有 Painter |
| **Canvas 含物理逻辑** | Canvas 包含物理计算、边界约束或位置决策逻辑（违反 §4.5.4 原子化绘图 + §4.5.5 EGPSpace 分离） | Canvas 中出现 `clamp / min / max / density * volume * gravity / if (y > bottom)` |
| **辅助概念硬编码** | 法线、力箭头、力臂虚线、角弧、电流方向等辅助物理概念以 magic line / magic arrow 形式硬编码在 Canvas 中，未声明为元件（违反 §4.5.7 辅助物理概念元件化） | Canvas 中出现 `canvas.drawLine(...dashed)` 直接画法线 / `canvas.drawArrow` 直接画力箭头，且未在 `physics.json` 的 `conceptualAids` 中登记 |
| **学科知识散落** | 科学规则分散在 canvas/system/test 中，无法统一审查 | 同一条规则在多个文件硬编码 |
| **教学时序倒置** | 实验现象展示顺序与现实或通用教学方案相反 | tick 顺序、动画顺序、状态写回顺序无测试覆盖 |
| **常识只靠人工记忆** | 依赖开发者记得规则，没有 validator/schema/test 固化 | 无知识库、无 validation error、无 negative test |
| **双胞胎错认（0-消费者架构）** | 同名后缀 `_enhanced` 的模块被误认为"基础版的升级双胞胎"，实际是同名但职责完全不同的互补两层；误判并合并会破坏业务主流程 | 同名模块 + Enhanced 后缀 + 未阅读 file-level docstring 就拍板合并 |

---

#### 验证器职责分离说明（防双胞胎误判·与上表联动）

> EGPLab 在 2026-05 的代码清理中发现：`SpecValidator` 与 `EnhancedSpecValidator` 名字相似，曾被误判为双胞胎。实际上他们是互补的两层验证器，不可合并。本表作为全项目验证器职责分离的权威参考：

| 验证器 | 文件 | 职责 | 使用点 | API 签名 |
|-------|------|------|--------|--------|
| `SpecValidator` | `lib/core/services/spec_validator.dart` | **结构校验**：空组件 / 重复 ID / 未知 kind / 连接端点合法性 | `experiment_provider.loadAssembly` 主流程闸门（DEC-2026-05-F） | `validate(AssemblySpec, IComponentRegistry) → ValidationResult` |
| `EnhancedSpecValidator` | `lib/core/services/spec_validator_enhanced.dart` | **参数语义校验**：§3.5 Intrinsic vs Derived 分类、依赖图环检测、Derived 计算引擎 | buoyancy/lever 域内部参数语义校验 | `validate(spec, paramValues) → EnhancedValidationResult` |

**并存原因**：二者的职责是验证的两个嵌套层面——主流程先走 `SpecValidator` 过结构门，再走 `CommonSenseValidator` 过语义门（包括 `EnhancedSpecValidator` 的参数门）。试图合并会同时破坏：（1）主流程闸门升级路径；（2）Enhanced 的专业语义验证 API 类型。

**预防未来误判**：请参考 §6 C37 “≥2 真实用例硬门禁”，在 ARCHITECT 阶段为每个同名后缀模块明确划分职责边界。

---

## §4.5.7 辅助物理概念元件化（强制 · 与 §4.6 Q1.B 联动）

> **核心原则**：实验中除实物元件（用户可放置的器材）外，所有用于揭示物理规律的辅助概念（法线、力箭头、力臂虚线、入射/反射角弧、电流方向、水面线、支点标记、温度场刻度等）**必须作为元件登记到 `physics.json`**，并参与 ECS 渲染流水线。禁止以 magic line / magic arrow 形式硬编码在 Canvas 中。该原则是 §4.5.4.4 元件化绘制 + §4.5.5 描述/渲染分离的纵向延伸：从"实物元件元件化"扩展到"概念元件也元件化"。

### §4.5.7.1 为什么必须元件化

EGPLab 在 2026-05 的实践中发现：

1. **光的反射域**：法线、入射角弧、反射角弧此前被设计为"光线之外的修饰"硬编码在 Canvas 中，导致：(a) 法线位置不能被独立测试；(b) 修改镜面方向时法线对齐逻辑散落在 Painter 内；(c) 教师无法通过配置开关法线显示。
2. **杠杆域**：力箭头、力臂虚线曾用 `canvas.drawLine` 直接画在 `_LeverPainter` 中，违反元件化绘制；当力变化时虚线长度更新逻辑与物理状态脱节。
3. **浮力域**：重力箭头、浮力箭头早期硬编码在 Canvas 中，未对应到 `physics.json` 的元件清单，导致教学目标"展示二力平衡"无法在数据层被验证。
4. **电路域**：电流方向是否需要画箭头取决于实验阶段（初中起步阶段不画 / 进阶阶段画），但当前没有 schema 表达这种"可选辅助概念"。

**根因**：项目此前只把"用户可放置的实物器材"视为元件，把"揭示规律的辅助概念"视为修饰。这违反了 §4.5.4.4 元件化绘制原则——任何参与渲染的视觉单元都应当是元件，且应当沿"用途"而非"实/虚"切分。

### §4.5.7.2 强制要求（5 条）

1. **辅助概念必须登记**：每个 domain 的 `physics.json` 必须显式声明 `conceptualAids` 字段（哪怕为空数组 `[]` + `_aidsNote` 说明退出理由）。禁止隐式省略。
2. **每个 aid 必须包含 5 个字段**：`kind`（标识符，全局唯一）/ `labelZh`（中文展示名）/ `category`（4 类枚举之一，见 §4.5.7.3）/ `derivedFrom`（关联的实物元件 kind 列表）/ `sourceRef`（教材或课程标准引用，至少一条）。可选 `renderHint`（颜色/线型等视觉提示，但不得包含位置计算逻辑）。
3. **ECS 层必须有 ConceptualAid 抽象**：`lib/core/ecs/conceptual_aid.dart` 定义 `ConceptualAid` 抽象与 `ConceptualAidCategory` 枚举，复用 `ComponentMeta` 注册路径（避免双注册表），与实物组件统一调度。
4. **Canvas 按 4 类分发绘制**：每个域的 Canvas 必须按 `category` 分发到对应 sub-painter（`drawGeometricReference / drawVectorIndicator / drawAnnotation / drawPhysicalQuantity`）。一个 sub-painter 只画一类辅助概念（仍遵循 §4.5.4.4 元件化绘制）。
5. **启动期校验必须通过**：`KnowledgeBackedValidator` 在应用启动期触发三项校验（见 §4.5.7.4）；任一失败阻断 app 启动，迫使开发者在第一时间修复 schema/painter 不一致。

### §4.5.7.3 4 类辅助概念 Schema

每个 aid 必须归入下列 4 类之一。分类依据：**该概念在实验中的视觉/教学用途**，而非画法外观。

| 类别 | `category` 枚举值 | 用途 | 已知典型 aid 示例 | derivedFrom 关系 |
|------|-------------------|------|----------------|----------------|
| 几何参考线 | `geometric_reference` | 提供物理坐标参照（垂直、水平、对称轴） | 法线（reflection/refraction）、水面线（buoyancy）、支点标记（lever）、铅垂线 | 关联到产生该参照的实物（如 mirror / container / fulcrum） |
| 矢量指示符 | `vector_indicator` | 表示方向与大小的物理矢量 | 重力箭头、浮力箭头、拉力箭头（lever）、电流方向箭头（circuit 进阶）、磁场方向 | 关联到承受/产生该矢量的实物（object / wire / coil） |
| 标注/辅助线 | `annotation` | 标注角度、距离、力臂、轨迹 | 入射角弧、反射角弧（reflection）、力臂虚线 L1/L2（lever）、运动轨迹虚线 | 关联到被标注的实物或两两实物（incoming light + mirror / fulcrum + weight） |
| 物理量可视化 | `physical_quantity` | 把不可见物理量映射到可见尺度（颜色/网格/等高线） | 温度场色阶、电势等高线、压强网格、磁场强度色阶 | 关联到产生该场的源（heat source / charge / magnet） |

**新增类别申请**：发现某个 aid 无法归入上述 4 类时，必须经 `/wf` 治理任务扩列，不得在 domain 内私自新增 category 枚举值。

### §4.5.7.4 ConceptualAid ECS 契约（统一抽象）

`lib/core/ecs/conceptual_aid.dart` 必须提供：

```dart
abstract class ConceptualAid {
  String get kind;
  String get labelZh;
  ConceptualAidCategory get category;
  List<int> get derivedFromEntityIds; // 关联实物 entity id
  bool get visible;                   // 是否当前可见（可被实验配置切换）
  Map<String, dynamic>? get renderHint; // 颜色/线型等视觉提示，禁止含位置计算
  factory ConceptualAid.fromJson(Map<String, dynamic> json) = _ConceptualAidImpl;
}

enum ConceptualAidCategory {
  geometricReference,
  vectorIndicator,
  annotation,
  physicalQuantity,
}
```

**与 ComponentMeta 的关系**：复用 `ComponentMeta` 注册路径（`category` 通过新增可选 `aidCategory` 字段或 tag 表达），避免另建一套并行注册表。

### §4.5.7.5 KnowledgeBackedValidator 三项启动期校验（强制阻断）

`lib/core/validation/knowledge_backed_validator.dart` 必须在应用启动期（main / BootstrapService）触发以下 3 项校验，任一失败抛 `ValidationError` 阻断 app 启动：

| 校验 | 校验目标 | 失败示例 |
|------|---------|---------|
| `validateAidsDeclaration` | 每个 domain 必须显式声明 `conceptualAids` 字段（即便为空也要写 `[]`） | `reflection` domain 缺失 `conceptualAids` 字段 → 抛错 |
| `validateAidDerivation` | 每个 aid 的 `derivedFrom` 必须引用该 domain `components` 段中已存在的实物 kind | `normal_line.derivedFrom: ["mirror_invalid"]` 但 `mirror_invalid` 未注册 → 抛错 |
| `validateAidPainterCoverage` | 声明的每个 aid kind 在 Canvas painter 中必须有对应的 case 实现（不存在"声明却不画"或"画却未声明") | 声明 `incidence_angle_arc` 但 `_RaySegmentPainter` 没有对应分支 → 抛错 |

**设计意图**：让"schema 与代码不一致"在冷启动即刻暴露，而不是等到教师上课打开实验才发现法线消失。

### §4.5.7.6 合规检查表

| 检查项 | 判定依据 | 违反示例 |
|--------|---------|---------|
| physics.json 显式 conceptualAids | 每个 domain JSON 含 `conceptualAids` 字段（含空数组场景） | `lever` domain 完全没有这个 key |
| 每 aid 5 字段齐全 | kind / labelZh / category / derivedFrom / sourceRef 均非空 | aid 缺 sourceRef，"凭感觉填写" |
| category 严格 4 选 1 | 枚举值只能取 §4.5.7.3 表中 4 项 | 私自新增 `decoration` 类别 |
| derivedFrom 引用合法 | 引用的 entity kind 在 components 段已注册 | `arm_dashed_L1.derivedFrom: ["foo"]` 但 foo 不存在 |
| ECS 层有 ConceptualAid 抽象 | `lib/core/ecs/conceptual_aid.dart` 存在并被各域 system 使用 | aid 仅写在 JSON 但未进入 ECS 调度 |
| Canvas 按 4 类分发 | 每域 Canvas 有 4 个 sub-painter 对应 4 类（或 NoOp 占位） | 直接 `canvas.drawLine` 画 aid，不走 sub-painter 分发 |
| Validator 启动期生效 | main/BootstrapService 调用 validator，失败抛错阻断 | validator 文件存在但从未被调用 |

### §4.5.7.7 与 §4.6 Q1.B 的联动

§4.6 Q1 在 v1.7 起拆分为：

- **Q1.A**：实物元件清单（用户可放置的器材）→ 对应 `physics.json.components`
- **Q1.B**：辅助物理概念元件清单（法线、箭头、弧、虚线、场可视化）→ 对应 `physics.json.conceptualAids`

Q1.B **必答 · 禁止跳过**。即便经搜索确认该实验在初中阶段无 aid（如 circuit 入门版不画电流方向箭头），也必须显式声明 `conceptualAids: []` + `_aidsNote: "<教材搜索证据 + 不画的物理理由>"`。"沉默 = 漏识别"将被 ARCHITECT Review Gate 的 C21/C22/C23 拦截。

### §4.5.7.8 参考实施示例

```jsonc
// assets/knowledge/physics.json (reflection domain 节选)
"reflection": {
  "components": [...],         // Q1.A 实物元件
  "conceptualAids": [          // Q1.B 辅助概念元件（必答字段）
    {
      "kind": "normal_line",
      "labelZh": "法线",
      "category": "geometric_reference",
      "derivedFrom": ["mirror"],
      "sourceRef": "人教版八年级物理上 §4.2 图 4.2-3",
      "renderHint": { "stroke": "dashed", "color": "#888888" }
    },
    {
      "kind": "incidence_angle_arc",
      "labelZh": "入射角弧",
      "category": "annotation",
      "derivedFrom": ["incoming_light", "mirror"],
      "sourceRef": "人教版八年级物理上 §4.2 图 4.2-3"
    }
  ]
}
```

---

## §4.6 实验知识检索门禁（ANALYSE / ARCHITECT 阶段硬性规范）

> **核心原则**：任何新实验或实验修改，在 ANALYSE / ARCHITECT 阶段**禁止凭直觉盲目开发**，必须先搜索相关科学资料并逐一回答以下 10 个核心问题。未经资料支撑的设计 = 架构违规。
>
> **操作指南**：本节定义门禁规则（WHAT），具体回答方法和模板参见 domain skill `.workflow/skills/experiment-design.md`（HOW）。

### §4.6.1 为什么需要这条门禁

EGPLab 在 2026-05 的实践中发现：
1. **浮力实验**曾被设计为"5个system拆分"（god system + 假独立），因为设计者没有先查阅浮力物理模型再决定 ECS 拆分
2. **光的反射实验**曾被讨论为"不需要反射定律"的方案，因为设计者凭直觉而非查阅光学教材
3. **电路实验**中元件连接规则分散在 Dart 代码和 JSON 中，没有统一检索入口

**根因**：项目缺乏"先查资料再设计"的强制流程。Agent 在 ANALYSE / ARCHITECT 阶段跳过了知识检索，直接从假设出发做设计，导致方案与科学事实冲突后才被迫返工。

### §4.6.2 十个核心问题（每个实验必答）

在 ANALYSE 或 ARCHITECT 阶段，凡涉及新增/修改实验，Agent **必须**逐一回答以下 10 个问题，并在输出文档中**显式展示**回答过程和资料来源：

| # | 核心问题 | 回答必须包含 | 资料来源要求 |
|---|---------|------------|------------|
| **Q1.A** | 实验有哪些**实物元件**？ | 每种实物元件（用户可放置的器材）的 kind、中文名、科学用途 | 搜索教材/百科 + 对照 `physics.json` components 段 |
| **Q1.B** | 实验有哪些**辅助物理概念元件**？（**必答 · 禁止跳过**） | 每种辅助概念（法线、力箭头、力臂虚线、角弧、电流方向、水面线等）的 kind、4 类 category、derivedFrom 实物元件、教材引用。即便结论为"无 aid"也必须给出搜索证据 + 物理理由 + 在 `physics.json` 显式声明 `conceptualAids: []` + `_aidsNote` | 搜索教材插图、教学视频、课程标准 + 对照 `physics.json.conceptualAids` 段 |
| **Q2** | 每种元件需要多少？ | minCount / maxCount 及其科学理由 | 搜索实验教案/课程标准 |
| **Q3** | 元件之间怎么关联？ | 端口拓扑、连接规则、物理因果关系 | 搜索电路图/实验装置图 + 对照 `physics.json` connections 段 |
| **Q4** | 元件之间怎么相互作用？ | 物理交互关系（谁影响谁、通过什么机制） | 搜索物理定律 + 对照 `physics.json` interactions 段 |
| **Q5** | 哪些属性可调整？ | 属性名、范围(min/max/default)、单位、科学约束 | 搜索教材参数 + 对照 `physics.json` parameters 段 |
| **Q6** | 实验目标是什么？ | 三维目标：知识目标/能力目标/素养目标 | 搜索课程标准和教案（如人教版物理、国家课程标准） |
| **Q7** | 实验流程是什么？ | 分步操作流程：导入→猜想→探究→验证→总结 | 搜索实验教案的操作步骤设计 |
| **Q8** | **每个关键状态的预期现象是什么？**（**必答 · 禁止跳过**） | 每个关键状态下的预期行为(expectBehavior)、预期视觉表现(expectVisual)、预期时序(expectTiming)、异常处理预期(expectException)、严重度(severity)。即便结论为"无特殊现象"也必须给出搜索证据 + 在 `physics.json` 显式声明 `phenomena: []` + `_phenomenaNote` | 搜索 PhET Simulation / 教材配套实验视频 / 真实实验录像，观察每个状态下的实际行为 |
| **Q9** | **学生能做什么交互操作？**（**必答 · 禁止跳过**） | 每个交互操作的类型(interactionType: drag/slider/toggle/click/radio/checkbox)、中文名(labelZh)、影响的元件(affectedComponent)、物理效果(physicalEffectZh)。即便结论为"无交互"也必须给出搜索证据 + 在 `physics.json` 显式声明 `studentInteractions: []` + `_interactionNote` | 搜索 PhET Simulation / 教材交互式演示 / 同类模拟实验软件，观察学生可以执行的操作 |
| **Q10** | **实验如何改造和组织？**（**必答 · 禁止跳过**） | 改造(adaptation)：器材替代方案、难度分级策略、课时分配、与真实世界连接；组织(organization)：教学模式、小组规模、角色分工、协作模型、安全规程。即便结论为"无需改造"也必须给出搜索证据 + 在实验 JSON 显式声明 `adaptation: {}` + `_adaptationNote` | 搜索教师用书 / 课程标准 / 同类实验教案，获取器材替代、难度分级和组织方式指导 |

### §4.6.3 资料检索要求

| 检索类型 | 最低要求 | 可接受来源 | 不可接受来源 |
|---------|---------|-----------|------------|
| **科学公式/定律** | 至少 1 个权威来源 | Wikipedia、教科书、Khan Academy、HyperPhysics | 个人博客、无引用的知乎回答 |
| **实验教案** | 至少 1 个标准教案 | 人教版/苏教版教师用书、国家课程标准 | 无出处的"一般做法" |
| **参数范围** | 每个参数至少 1 个参考值 | 工程手册、物理常数表、教材例题 | 凭感觉设定的"差不多"值 |
| **实验目标** | 引用课程标准原文或概括 | 《义务教育课程标准》/高中课标 | 未对照课标的自创目标 |
| **实验流程** | 参考至少 1 个同类实验教案 | 教材配套教案、优秀教师教案 | 无参考的凭空设计 |
| **预期现象** | 每个关键状态至少 1 个权威来源 | PhET Simulation、教材配套实验视频、Khan Academy 交互演示、真实实验录像 | 个人想象、无参照的"应该这样" |
| **学生交互操作** | 每种交互类型至少 1 个权威来源 | PhET Simulation、国家中小学智慧教育平台交互演示、Khan Academy 交互练习 | 凭想象设计的"感觉应该可以拖动" |
| **实验改造与组织** | 至少 1 个教师用书/课程标准来源 | 人教版教师用书、国家课程标准、优秀教案 | 无教学依据的自行编造 |

### §4.6.4 交付物：Experiment Knowledge Retrieval Checklist

每个新增/修改实验，在 ANALYSE / ARCHITECT 阶段**必须**附带以下清单：

```
### Experiment Knowledge Retrieval Checklist: <experiment_name>

| # | 问题 | 回答 | 资料来源 | 对照 physics.json |
|---|------|------|---------|------------------|
| Q1.A | 实物元件清单 | <列出所有实物 kind + 中文名> | <来源URL/书名> | <components 段是否已覆盖> |
| Q1.B | **辅助概念元件清单（必答）** | <列出所有 aid kind + 中文名 + 4 类 category + derivedFrom 实物 kind；若确认无 aid，声明 `[]` + 教材搜索证据 + `_aidsNote`> | <教材插图/教学视频URL/章节> | <conceptualAids 段是否已覆盖；缺失项明列> |
| Q2 | 元件数量 | <minCount/maxCount + 理由> | <教案参考> | <components.minCount/maxCount> |
| Q3 | 元件关联 | <端口拓扑 + 连接规则> | <装置图参考> | <connections 段是否已覆盖> |
| Q4 | 元件交互 | <物理交互关系> | <定律来源> | <interactions 段是否已覆盖> |
| Q5 | 可调属性 | <属性 + 范围 + 约束> | <教材/手册参考> | <parameters 段是否已覆盖> |
| Q6 | 实验目标 | <知识/能力/素养三维目标> | <课程标准参考> | <objectives 放实验JSON> |
| Q7 | 实验流程 | <分步操作流程> | <教案参考> | <procedure 放实验JSON> |
| Q8 | **预期现象（必答）** | <列出每个关键状态的 phenomena 表; 若无则声明 `[]` + `_phenomenaNote`> | <PhET/教材视频/实验录像 URL + 时间戳> | <phenomena covered? / list gaps> |
| Q9 | **学生交互操作（必答）** | <列出所有交互操作: interactionType + labelZh + affectedComponent + physicalEffectZh; 若无则声明 `[]` + `_interactionNote`> | <PhET Simulation / 交互式演示 URL> | <studentInteractions covered? / list gaps> |
| Q10 | **实验改造与组织（必答）** | <改造: 器材替代+难度分级+课时分配+真实世界连接; 组织: 教学模式+小组规模+角色+协作模型+安全规程; 若无则声明 `adaptation: {}` + `_adaptationNote`> | <教师用书 / 课程标准参考> | <adaptation + organization go to experiment JSON> |

资料来源汇总：
- [1] <来源1：URL / 书名 / 章节>
- [2] <来源2：...>

physics.json 覆盖度：完整 / 需补充(列出缺失项) / 不适用(新学科需新建JSON)
```

### §4.6.5 两个数据存放位置（防止被 workflow 覆盖）

| 数据类型 | 存放位置 | 说明 |
|---------|---------|------|
| **域级知识**（Q1-Q5 对应的 components/interactions/connections/parameters） | `assets/knowledge/physics.json` | 跨实验复用的科学知识，不会被 `/wf` 覆盖 |
| **域级现象**（Q8 对应的 phenomena） | `assets/knowledge/physics.json` → phenomena[] | 跨实验复用的预期现象声明，不会被 `/wf` 覆盖 |
| **域级交互**（Q9 对应的 studentInteractions） | `assets/knowledge/physics.json` → studentInteractions[] | 跨实验复用的学生交互操作声明，不会被 `/wf` 覆盖 |
| **实验级数据**（Q6-Q7 对应的 objectives/procedure） | `assets/experiments/<experiment>.json` | 每个实验独立的目标和流程，不会被 `/wf` 覆盖 |
| **实验级改造与组织**（Q10 对应的 adaptation/organization） | `assets/experiments/<experiment>.json` → adaptation + organization | 每个实验独立的改造方案和组织方式，不会被 `/wf` 覆盖 |
| ~~设计文档~~ | ~~`output/analysis.md` / `output/architecture.md`~~ | ⚠️ 仅作格式说明和设计证据，**不是数据存储**，会被下次 `/wf` 覆盖 |

### §4.6.6 新增反模式（违反即违规）

| 反模式 | 描述 | 检测方法 |
|-------|------|---------|
| **无资料设计** | ANALYSE/ARCHITECT 阶段未搜索科学资料就给出实验设计 | 输出文档中无"资料来源"或来源为"个人经验" |
| **问题漏答** | 10个核心问题中有任何一个未回答 | Checklist 中有空行 |
| **跳过 Q1.B** | 仅回答 Q1.A 实物元件，未回答 Q1.B 辅助物理概念元件，或未给出"无 aid"的搜索证据 | Q1.B 行空白 / `_aidsNote` 字段缺失 |
| **辅助概念漏识别** | Q1.B 已答但仅列出部分 aid，遗漏教材中明确出现的辅助概念（如反射域漏掉法线、杠杆域漏掉力臂虚线） | aid 数量 < 教材插图中可数辅助元素数；或下游 painter 出现 schema 未声明的画法 |
| **资料来源不可靠** | 引用个人博客/无引用回答作为科学依据 | 来源不满足 §4.6.3 最低要求 |
| **知识库未对齐** | 设计中使用的公式/参数/元件未在 physics.json 中登记 | Q1-Q5 的"对照 physics.json"列有"未覆盖" |
| **目标与内容脱节** | 实验目标提到的公式/元件在实验流程中未被验证 | Q6 目标中的关键词 ≠ Q7 流程中 relatedFormulas/relatedComponents |
| **数据放在 workflow 文档** | 把 objectives/procedure 只写在 analysis.md/architecture.md 中而不写入实验 JSON | 检查实验 JSON 是否包含 objectives/procedure 字段 |
| **跳过 Q8** | 仅回答 Q1-Q7，未回答 Q8 预期现象，或未给出"无特殊现象"的搜索证据 | Q8 行空白 / `phenomena` 字段缺失 / `_phenomenaNote` 字段缺失 |
| **模糊现象声明** | Q8 回答了但现象描述过于模糊（如"物体下沉"未指定时序和视觉约束） | phenomena 条目缺少 expectTiming 或 expectVisualZh |
| **现象放在 workflow 文档** | 把 phenomena 只写在 analysis.md/architecture.md 中而不写入 physics.json phenomena[] | physics.json 对应域无 phenomena 字段或 phenomena 为空但 output/ 中有现象描述 |
| **跳过 Q9** | 仅回答 Q1-Q8，未回答 Q9 学生交互操作，或未给出"无交互"的搜索证据 | Q9 行空白 / `studentInteractions` 字段缺失 / `_interactionNote` 字段缺失 |
| **模糊交互声明** | Q9 回答了但交互描述过于模糊（如"学生可以拖动"未指定 interactionType 或 affectedComponent） | studentInteractions 条目缺少 interactionType 或 physicalEffectZh |
| **交互放在 workflow 文档** | 把 studentInteractions 只写在 analysis.md/architecture.md 中而不写入 physics.json studentInteractions[] | physics.json 对应域无 studentInteractions 字段但 output/ 中有交互描述 |
| **跳过 Q10** | 仅回答 Q1-Q9，未回答 Q10 实验改造与组织，或未给出"无需改造"的搜索证据 | Q10 行空白 / `adaptation` 字段缺失 / `_adaptationNote` 字段缺失 |
| **孤立改造** | Q10 回答了但改造方案未引用课程标准或教师用书作为依据 | adaptation 描述中无教学参考资料引用 |

### §4.6.7 EDD 与 §6/§7 闸门映射（ANALYSE → ARCHITECT → CODE 闭环）

> **核心原则**：EDD（Experiment Design Document，参见 `.workflow/skills/experiment-design.md` §8）是 Q1-Q10 Checklist 的结构化整合。EDD 的每个节都对应 §6 / §7 的具体检查项，形成从设计到实现的闭环。填完 Checklist ≠ 完成 EDD；EDD 是 §6 C27-C32 和 §7 D21-D27 的唯一引用目标。

#### EDD 节 → §6 / §7 映射表

| EDD 节 | Q 对应 | §6 闸门 | §7 闸门 | 防御的典型 Bug |
|--------|-------|---------|---------|--------------|
| §1.1 实物元件 | Q1.A | C27（实体种类覆盖）、C28（数量约束） | D21（Canvas 只遍历 EDD kind）、D22（数量不超 maxCount） | **多一个浮体** |
| §1.2 辅助概念元件 | Q1.B | C21、C22、C23 | D17、D18 | 辅助概念漏识别 |
| §2 元件关联与交互 | Q3+Q4 | C29（关联和交互体现在 ECS） | — | 元件关联缺失 |
| §3 可调属性 + 参数联动 | Q5 | C30（参数联动守恒量） | D23（回调联动守恒量） | **物体变大导致下沉** |
| §4 实验目标与流程 | Q6+Q7 | C16（数据写入 JSON） | D26（objectives/procedure 引用） | 目标与内容脱节 |
| §5 预期现象 | Q8 | C24、C31（CRITICAL 现象有 testableCriterion） | D24（CRITICAL 现象有测试且通过） | 现象声明模糊 |
| §6 学生交互 | Q9 | C25、C32（交互类型对应 UI 控件） | D25（交互类型与 UI 控件一致） | 交互类型错配 |
| §7 改造与组织 | Q10 | C26 | D27 | 改造无来源依据 |
| §9 Reference Simulation Review | Q1-Q10 整体 | C35（参考项目来源权威性）、C36（现象验收用例可客观验证） | D28（参考项目引用存在）、D29（现象验收测试通过） | **凭空设计实验，无业界参考** |

**使用方式**：
- ARCHITECT 阶段 Review Gate 前：对照 EDD 逐条勾选 C27-C32
- CODE 阶段完成后：对照 EDD 逐条勾选 D21-D27
- **未输出 EDD = C27 FAIL** → 阻塞进入 PLAN 阶段

---

## §4.7 第三方引擎接入规范（强制）

> **核心原则**：所有第三方引擎（如 Forge2D、3D 物理引擎、化学引擎等）的接入必须遵循“外部无状态，内部可缓存”的 Adapter 模式，并严格遵守 EGPSpace 渲染解耦原则。

### §4.7.1 为什么需要此规范

第三方引擎通常是**强状态**的（如维护 World、Body、碰撞树等），而 EGPLab 的 ECS 架构要求 `MechanicsSolver` 是**无状态**的纯数据流转。如果不加规范，直接将引擎状态暴露给 ECS，或者让引擎直接参与渲染，将导致严重的架构腐化、状态泄漏和测试困难。

### §4.7.2 强制要求（3 条）

1. **外部无状态，内部可缓存 (Adapter 模式)**：
   - 第三方引擎必须被封装在 `MechanicsSolver`（或相应的领域 Solver 接口）的实现类中。
   - 求解器对外必须严格遵守纯函数契约：`solve(Input) -> Result`。
   - 允许求解器内部持有引擎的上下文（如 Forge2D 的 `World`）作为计算缓存，但**必须提供 `reset()` 方法**，在实验重置时彻底清空状态，防止状态泄漏。

2. **双向映射机制 (Bidirectional Mapper)**：
   - 必须引入独立的 Mapper 类（如 `Forge2DBodyMapper`），专门负责 ECS 实体状态与引擎内部状态的同步。
   - Mapper 必须负责引擎内部对象的创建、更新和销毁，确保与 ECS 实体的生命周期严格对齐（防止幽灵刚体）。
   - 建议采用增量同步或脏标记机制，避免每帧全量拷贝带来的性能开销。

3. **渲染彻底解耦 (Strict EGPSpace Compliance)**：
   - 第三方引擎只能作为纯粹的计算引擎，其计算结果必须写回 ECS 的 Result 对象中。
   - **绝对禁止**第三方引擎直接操作 Canvas 或包含任何渲染逻辑（如 Forge2D 的 DebugDraw 不得进入生产环境）。Canvas 必须保持对 ECS 数据的纯消费。

---

## §5 准入门禁（ANALYSE / ARCHITECT 阶段必过）

> **机制**：任何 `/wf` 任务进入 ANALYSE 或 ARCHITECT 阶段前，Agent 必须：
> 1. 声明"已读 architecture-principles.md §3 + §4 + §4.5 + §4.5.4（含 §4.5.4.4 元件化绘制）+ §4.5.5 + §4.5.7（辅助物理概念元件化）+ §4.6 + §4.7（第三方引擎接入规范）"
> 2. 在输出文档中**显式包含三轴矩阵**（即使只有一个 system）
> 3. 在输出文档中**显式包含 Scientific Correctness Matrix**（即使只是修改既有实验）
> 4. **若涉及新增/修改实验，必须附带 Experiment Knowledge Retrieval Checklist（§4.6.4）**——10 个核心问题逐一回答，附资料来源；其中 **Q1 必须拆为 Q1.A 实物 + Q1.B 辅助概念两行**，Q1.B 即便结论为"无 aid"也须给出搜索证据；**Q8 即便结论为"无特殊现象"也须给出搜索证据 + `_phenomenaNote`**；**Q9 即便结论为"无交互"也须给出搜索证据 + `_interactionNote`**；**Q10 即便结论为"无需改造"也须给出搜索证据 + `_adaptationNote`**
> 5. 在输出文档中**显式声明未触发任何反模式**（或申请豁免）
> 6. **若涉及实体位移/位置变化，必须声明符合 EGPSpace 模式（§4.5.5）**——说明 System 层如何计算渲染坐标、Canvas 层如何纯消费坐标
> 7. **若涉及任何实验设计，必须声明符合 §4.5.7 辅助物理概念元件化**——`physics.json` 含 `conceptualAids` 字段、aid 已分类、derivedFrom 合法、KnowledgeBackedValidator 启动期校验通过
> 8. **若涉及任何实验设计，必须声明符合 §4.5.2 预期现象声明**——`physics.json` 含 `phenomena` 字段（含空数组场景），每个 CRITICAL 现象有 testable 验收标准
> 9. **若涉及任何实验设计，必须声明符合 §4.6.3 学生交互声明**——`physics.json` 含 `studentInteractions` 字段（含空数组场景），每个交互有 `interactionType` + `affectedComponent` + `physicalEffectZh`
> 10. **若涉及任何实验设计，必须声明符合 §4.6.3 实验改造与组织声明**——实验 JSON 含 `adaptation` 和 `organization` 字段
> 11. **若涉及任何实验设计，ANALYSE 阶段必须输出 Experiment Design Document (EDD)**——将 Q1-Q10 Checklist 整合为结构化的完整设计文档（参见 `.workflow/skills/experiment-design.md` §8），EDD 是 §6 C27-C32 和 §7 D21-D27 的强制勾选依据

违反此门禁即视为流程违规，需重做。

### §5.1 ARCHITECT 阶段必交付物（新增/修改 system 时）

每个新 system 或修改后的 system 必须附带：

```
### System: <Name>
| Axis | 判定依据 | 结论 |
|------|---------|------|
| Axis 1 演化轴 | <与相邻 system 的变化理由差异> | 不同/相同 |
| Axis 2 DCD | <跨边界字段数> / <两侧代码量估算> | ≥0.3/0.1~0.3/≤0.1 |
| Axis 3 测试独立 | <最小测试夹具说明> | 真独立/假独立 |
| YAGNI | <当前使用场景数> | ≥3/<3 |
最终决议：✅ 拆 / ❌ 合并 / ⚠️ 申请豁免
```

---

## §6 ARCHITECT 阶段自检清单（强制勾选）

在 ARCHITECT 审查门（Architecture Review Gate）**之前**，Agent 必须逐条评估：

```
- [ ] (C1) 本轮每个新增/修改的 system 都附带了三轴投影矩阵？
- [ ] (C2) 所有"拆成 N 个"的决定都有 Axis 1 不同变化理由的论证？
- [ ] (C3) 所有 DCD ≥ 0.3 的候选边界都选择了合并而非切分？
- [ ] (C4) 所有 Mock 代码量 > 实现代码量的切分都被合并了？
- [ ] (C5) 本轮未出现违反 §4 / §4.5.4（含 §4.5.4.4 元件化绘制）/ §4.5.5 / §4.5.6 反模式（或已显式申请豁免）？
- [ ] (C6) 所有新抽象接口都有 ≥ 3 个使用场景（Rule of Three）？
- [ ] (C7) 所有 user-facing 的新元件都走 YAML 声明，未硬编码在 Dart？
- [ ] (C8) 所有 transient 中间组件保持 Dart，未被误上架到 YAML？
- [ ] (C9) 本轮设计未锁死在 `buoyancy` / `optics` / `lever` / `circuit` 四个既有物理领域？
- [ ] (C10) 本轮新增/修改能力已区分"跨学科基础设施"与"具体 domain 实现"？
- [ ] (C11) 本轮每个新增/修改实验都附带 Scientific Correctness Matrix？
- [ ] (C12) 公式正确性之外，视觉、行为、时序、异常路径均有设计证据和验证方式？
- [ ] (C13) 科学常识规则已通过 schema / validator / test / knowledge base 固化，而不是只靠人工记忆？
- [ ] (C14) 本轮每个新增/修改实验都附带 Experiment Knowledge Retrieval Checklist（§4.6.4）？
- [ ] (C15) 10 个核心问题（Q1-Q10）全部有回答且有可靠资料来源？
- [ ] (C16) 实验目标(objectives)和流程(procedure)数据已写入实验 JSON，而非仅放在 workflow 输出文档？
- [ ] (C17) physics.json 的 components / interactions / connections / parameters 段已覆盖本次实验所需的全部科学知识？
- [ ] (C18) 若涉及实体位移/位置变化，设计已遵循 EGPSpace 模式（§4.5.5）——System 计算渲染坐标 + Canvas 纯消费？
- [ ] (C19) 若涉及实体位移/位置变化，SceneConfig 已定义为 ECS Resource（而非硬编码在 Canvas）？
- [ ] (C20) 若涉及 Canvas 绘制，设计已遵循元件化绘制（§4.5.4.4）——一个 CustomPainter 只绘制一种元件，Canvas 按元件分发绘制？
- [ ] (C21) 若涉及任何实验设计，本轮已识别该实验的全部**辅助物理概念元件**（法线、力箭头、力臂虚线、角弧、电流方向、水面线、支点标记等），并已在 `physics.json` 的 `conceptualAids` 段显式声明？（即便结论为"无 aid"也已声明 `[]` + `_aidsNote`）
- [ ] (C22) 每个辅助概念元件均已归入 §4.5.7.3 的 4 类（`geometric_reference` / `vector_indicator` / `annotation` / `physical_quantity`）之一，并附 `derivedFrom` 实物元件 kind 和 `sourceRef` 教材引用？
- [ ] (C23) Experiment Knowledge Retrieval Checklist 的 Q1 已拆为 Q1.A（实物元件）+ Q1.B（辅助概念元件）两行，且 Q1.B 已给出教材插图/教学视频等具体搜索证据？
- [ ] (C24) 本轮每个新增/修改实验的 Q8（预期现象）已回答，且每个关键状态都有 `expectBehaviorZh` + `expectVisualZh` + `expectTiming`？即便结论为"无特殊现象"也已声明 `phenomena: []` + `_phenomenaNote` + 搜索证据？
- [ ] (C25) `physics.json` 对应域已包含 `studentInteractions` 字段，且每个交互有 `interactionType` + `affectedComponent` + `physicalEffectZh`？即便结论为"无交互"也已声明 `studentInteractions: []` + `_interactionNote` + 搜索证据？
- [ ] (C26) 本轮每个新增/修改实验的 Q10（实验改造与组织）已回答，且改造和组织数据已写入实验 JSON 的 `adaptation` 和 `organization` 字段？即便结论为"无需改造"也已声明 `adaptation: {}` + `_adaptationNote` + 搜索证据？
- [ ] (C27) [EDD §1 元件清单] ANALYSE 阶段已输出 EDD 文档，且 Canvas 渲染的实体种类 FULLY 覆盖 EDD §1.1 表格中的 kind，无额外实体（多一个浮体 = 违反 C27）
- [ ] (C28) [EDD §1 元件数量] 每个实体的数量约束（minCount/maxCount）已在 EDD §1.1 中声明，且代码中不会生成超出 maxCount 的实体
- [ ] (C29) [EDD §2 元件关联与交互] 所有 Q3 元件关联规则已在 ECS components/connections 中体现，所有 Q4 物理交互关系已在 System 中实现且有对应 formula 引用
- [ ] (C30) [EDD §3 参数联动] EDD §3 的「参数联动声明」表已填写，所有参数变化已联动必要的守恒量（如密度不变 → 质量联动）。**参数分类必须遵循 §3.5 参数分类判定法**——派生量不得作为 Component 独立字段存储，本征量变化时必须联动所有依赖它的派生量。**物体变大导致下沉 = 违反 C30**（把派生量 averageDensity 当本征量，参数变化未联动守恒量导致物理逻辑错误）
- [ ] (C31) [EDD §5 Q8 预期现象] EDD §5 中每个 CRITICAL 现象都有 `testableCriterion`，且 CODE 阶段能据此写测试
- [ ] (C32) [EDD §6 Q9 学生交互] EDD §6 中每个交互的 `interactionType` 已对应到正确的 UI 控件（drag→拖动, slider→滑块, toggle→开关, click→离散动作），无类型错配
- [ ] (C33) [§3.6 物理常数覆盖完整性] `<domain>.json` 的 `constants` 数组已覆盖该域所有使用的物理常数（非空验证），空 `constants: []` 必须附理由声明。**代码中使用了物理常数但知识库 constants 为空 = 违反 C33**（如 lever 域代码使用 gravity=9.8 但 constants 为空数组）
- [ ] (C34) [§3.6 常数值来源引用] 每个 `<Domain>EnvironmentComponent` 中的常数字段默认值已附 `// Source: <domain>.json <constantName>` 来源注释，Factory 构造器默认值同理。**无来源注释的物理常数默认值 = 违反 C34**
- [ ] (C35) [§9 Reference Simulation Review] 本轮每个新增/修改实验的参考项目来源均为 §4.6 搜索策略列出的权威来源（PhET / OSP / CircuitJS / NetLogo / GeoGebra / Concord / HyperPhysics / 教材配套仿真等），非权威来源不可作为唯一参考。**参考项目来源不权威 = 违反 C35**
- [ ] (C36) [§9 Reference Simulation Review] 本轮每个新增/修改实验的现象验收用例（§9.6）均可客观验证（非主观判断），且预期结果有具体参考来源。**现象验收用例不可客观验证 = 违反 C36**
- [ ] (C37) [≥2 真实用例硬门禁 · §3.4 YAGNI 兑底可执行化] 本轮新引入的每个 class / abstract class / interface / mixin 都明确列出了 lib/ 内部 **≥2 个真实业务用例**（不含本身定义文件的 self-references），或已明确标记为未来扩展点并附兑底诠求。**0 用例的抽象 = 违反 C37**（如 EGPLab 2026-05 发现的 5 个 0-消费者模块：`MechanicsResultEnhanced` / `StateMigrationTool` / `EgpspaceComplianceChecker` / `RenderPerformanceOptimizer` / `ArchitectureMetrics`，共 142KB 死代码）。检测方法：本项目全局 grep 导入语句、调用语句、类名字面量字符串。**有常错误**：只检查接口实现数≥1，忘了检查使用方数≥2。
- [ ] (C38) [§4.7 第三方引擎接入] 若引入第三方引擎，设计方案是否遵循了“外部无状态，内部可缓存”的 Adapter 模式？
- [ ] (C39) [§4.7 第三方引擎接入] 是否设计了独立的 Mapper 类处理 ECS 与引擎状态的双向同步？

**任一 FAIL**：必须在输出文档中显式声明豁免理由 + 在对抗自审 §中给出证据；否则阻塞进入 PLAN 阶段。

---

## §7 CODE 阶段自检清单（强制勾选）

实现完成后、进入 TEST 阶段前，Agent 必须逐条评估：

```
- [ ] (D1) 新增的 system 文件名、职责与 ARCHITECT 文档中三轴矩阵一致？
- [ ] (D2) 未出现 god system 命名模式（...AndXxx / ...OrXxx）？
- [ ] (D3) 临时跨 system 组件数 ≤ 正式组件数？
- [ ] (D4) 单 system 测试文件能在 < 100 行代码内跑起来？
- [ ] (D5) 新增 YAML 文件只含声明式数据，无函数名 / 条件分支 / 公式字符串？
- [ ] (D6) 新增接口有真实 ≥ 3 个实现或第 2 个即将出现的实用例？
- [ ] (D7) 新增/修改实验有公式、行为、视觉、时序、异常路径测试中的至少对应覆盖项？
- [ ] (D8) 没有把跨学科基础设施硬编码到某个具体 domain？
- [ ] (D9) 没有把科学常识规则散落为不可审查的 magic number / canvas 私有逻辑 / test-only 断言？
- [ ] (D10) 实验配置 JSON（assets/experiments/*.json）包含 objectives 和 procedure 字段（不允许只放在 analysis.md/architecture.md）？
- [ ] (D11) physics.json 对应域的 components / interactions / connections 段已补充本次新增的元件和规则？
- [ ] (D12) 实验目标中提到的公式名和流程步骤中关联的元件 kind 在 physics.json 中均有对应条目？
- [ ] (D13) Canvas 中无物理计算 / 边界约束 / 位置决策逻辑（§4.5.4 原子化绘图 + §4.5.5 EGPSpace）——不含 `clamp / min / max / if (y > bottom) / density * volume * gravity`？
- [ ] (D14) 若涉及实体位移，ResultWriteSystem（或等效 System）已计算 objRenderX/Y 并在 postProcess 阶段写入 BodyReport？
- [ ] (D15) SceneConfig 已定义为不可变类并注册为 ECS Resource，而非硬编码在 Canvas？
- [ ] (D16) Canvas 遵循元件化绘制（§4.5.4.4）——一个 CustomPainter 只绘制一种元件，Canvas 按元件分发绘制，无"超级 Painter"在一个 paint() 中绘制多种异构元件？
- [ ] (D17) 涉及实验的 domain 已在 `assets/knowledge/physics.json` 中显式声明 `conceptualAids` 字段（含空数组场景），且每个 aid 含 `kind` / `labelZh` / `category` / `derivedFrom` / `sourceRef` 5 项，并已实现 ECS 层 `ConceptualAid` 元件契约？
- [ ] (D18) `KnowledgeBackedValidator` 三项校验（`validateAidsDeclaration` / `validateAidDerivation` / `validateAidPainterCoverage`）已接入应用启动期，且对当前 4 个域均通过？任何 aid kind 在 Canvas 中都有对应 sub-painter（不存在"声明却不画"或"画却不声明"）？
- [ ] (D19) `physics.json` 对应域已包含 `studentInteractions` 字段，且每个交互有 `interactionType` + `affectedComponent` + `physicalEffectZh`？交互类型与 UI 控件一致（drag→直接拖动, slider→范围滑块, toggle→开关, click→离散动作）？
- [ ] (D20) 实验 JSON 已包含 `adaptation` 和 `organization` 字段？`adaptation` 包含器材替代方案和难度分级策略，`organization` 包含小组规模、角色分工和安全规程？
- [ ] (D21) [EDD §1 元件清单] `buildEntityWidgets()` 只遍历 EDD §1.1 表格中的 kind，用 `has<XComponent>()` 过滤，不会误渲染非责任实体。**多一个浮体 = 违反 D21**
- [ ] (D22) [EDD §1 数量约束] 实体生成逻辑遵守 EDD §1.1 的 minCount/maxCount，不会生成超出 maxCount 的实体
- [ ] (D23) [EDD §3 参数联动] 参数变化回调（如 `_commitBodyVolume`）已联动 EDD §3 参数联动声明表中声明的所有守恒量（密度不变 → 质量联动），无孤立参数变化导致物理错误。**派生量不得作为 Component 独立字段（违反 §3.5 参数分类判定法）**。**物体变大导致下沉 = 违反 D23**
- [ ] (D24) [EDD §5 Q8 现象] EDD §5 中每个 CRITICAL 现象的 `testableCriterion` 已有对应测试，且测试通过
- [ ] (D25) [EDD §6 Q9 交互] 每个交互的 `interactionType` 已对应到正确的 UI 控件（drag→拖动, slider→滑块, toggle→开关, click→离散动作），无类型错配
- [ ] (D26) [EDD §4 Q6/Q7 目标流程] 实验 JSON 的 `objectives` / `procedure` 字段已写入，且 `procedure` 每个步骤引用了具体的 `objective`
- [ ] (D27) [EDD §7 Q10 改造组织] 实验 JSON 的 `adaptation` / `organization` 字段已写入，且 `adaptation` 引用了课程标准/教师用书作为来源
- [ ] (D28) [§3.6 无裸物理常数硬编码] 代码中不存在无来源的裸物理常数（magic number）。所有物理常数值必须从 `<Domain>EnvironmentComponent` 读取；System 中 `?? defaultValue` fallback 必须附 `// Fallback: when <condition>` 注释。**`gravity: 9.8` 无来源注释 = 违反 D28**（违反 §3.6 物理常数单一来源原则）
- [ ] (D29) [§3.6 关键公式单位分析] 关键物理公式的实现已附单位分析注释（如 `// [kg/m³] × [m/s²] × [m³] = [N]`），确保量纲一致。**浮力公式无单位注释 = 违反 D29**
- [ ] (D30) [§9 Reference Simulation Review] 实验 JSON 的 `referenceReview` 字段已写入，且引用的参考项目在知识库或公网可验证。**参考项目引用不存在 = 违反 D30**
- [ ] (D31) [§9 Reference Simulation Review] §9.6 中的每个现象验收用例均有对应测试且通过。**现象验收测试未通过 = 违反 D31**
- [ ] (D32) [§4.7 第三方引擎接入] 求解器是否实现了 `reset()` 方法以彻底清空引擎内部状态？
- [ ] (D33) [§4.7 第三方引擎接入] 引擎计算结果是否严格写回 ECS，且引擎代码未直接参与 Canvas 渲染？
```

---

## §8 豁免流程（唯一合法绕过通道）

若确有合理理由违反本准则，必须：

1. 在 ARCHITECT 文档中开辟"豁免申请"小节
2. 明确列出：违反的具体条款 / 豁免理由 / 退出条件（何时废除豁免）
3. 在 Architecture Review Gate 前用户显式确认
4. 豁免条目登记到 `architecture.md` 决策索引（DEC- 编号）

**典型合法豁免**：
- 外部依赖接口不得不接受（如 Flutter Framework 强制某种 Widget 结构）
- 性能优化证据充分（benchmark 显示拆开慢 N 倍）
- 法规合规要求强制分离（如审计日志必须与业务 system 解耦）

**不合法豁免**：
- "直觉觉得拆开更好看"
- "以后可能会变化"（YAGNI 反模式）
- "其他项目都这么拆"（Cargo Cult）

---

## §9 项目内活证据（学习参考）

以下是已经通过三轴判定法产出的**正确范例**，未来设计时可参考：

### 正例 1：`MnaSolverSystem` 双层颗粒度
- **不拆**的决策：内部"拓扑 → 矩阵 → LU → 回写"四步合并
  - Axis 1：都因"求解算法变更"同步变化 → 合并
  - Axis 2：DCD 高（共享 matrix / rhs / solution 三个 transient）
- **拆开**的决策：MnaSolver vs OverloadCheck 拆成独立 system
  - Axis 1：变化理由不同（求解算法 vs 过载规则）
  - Axis 2：DCD 低（仅跨一个 CurrentComponent）

### 正例 2：浮力域 2-system 拆分（本轮）
- `BuoyancyEquilibriumSystem` vs `BuoyancyResultWriteSystem`
- Axis 1：物理计算 vs ECS 结果回写 —— 不同变化理由
- Axis 2：仅跨 `BuoyancyResult` 一个字段 —— DCD 低
- Axis 3：Equilibrium 可用假容器测；ResultWrite 可用假结果测 —— 真独立

### 正例 4：浮力域原子化绘图 + 描述/渲染分离（§4.5.4 + §4.5.5 合规）
- **描述场景**：`BuoyancyResultWriteSystem`（postProcess）
  - 读取 `BuoyancySceneConfig`（ECS Resource）中的容器边界、水面位置
  - 根据 `verticalState + submergedFraction` 计算渲染 Y 坐标
  - 执行 `clamp(waterSurfaceY - bodyHeight, containerBottomY - bottomPadding - bodyHeight)` 边界约束
  - 写入 `BuoyancyBodyReport(objRenderX, objRenderY, isInBounds)`
- **数据桥接**：`BuoyancySolveResult` → `BuoyancyRenderSnapshot.fromProvider()`
- **渲染场景**：`BuoyancyCanvas` 纯消费 `BuoyantBodySnapshot.position`，零物理/边界逻辑
- Axis 1：物理位置决策（因模型变更）vs 渲染绘制（因 UI 变更）—— 变化理由不同
- Axis 2：仅跨 `BodyReport` 一个数据结构 —— DCD 低
- Axis 3：System 可用假 SceneConfig 测；Canvas 可用假 Snapshot 测 —— 真独立

### 正例 5：电路域元件化绘制（§4.5.4.4 合规范本）
- **元件化分发**：`_CircuitComponentPainter` 遍历 `snapshot.components`，每个元件按 `ComponentKind` 分发
- **原子绘制函数**：每种元件有独立的 `PhysicsDraw.drawXxx()`（`drawBulb / drawSwitch / drawBattery / drawResistor / drawWire`）
- **零修改扩展**：新增元件类型只需 3 步：(a) Snapshot 加元件数据类；(b) 新增 `PhysicsDraw.drawXxx()`；(c) Canvas 加一个 switch case。不需修改任何已有元件的绘制逻辑
- **一个元件 = 一个 switch case = 一次 drawXxx() 调用**

### 正例 3：光学域 4-system 拆分（本轮）
- `RayEmit` / `RayIntersection` / `Reflection` / `Refraction`
- Axis 1：四者对应四个不同物理模型（光源 / 几何 / 反射律 / 折射律）—— 变化理由全异
- Axis 2：仅共享 `LightSegment` 一个 entity —— DCD 低
- Axis 3：每 system 可用 1 个实体独立跑测 —— 真独立

---

## §10 历史违规记录（可反向学习）

| 日期 | 违规点 | 检测手段 | 纠正 |
|------|-------|---------|-----|
| 2026-05-11 | ANALYSE 初版把浮力拆为 5 system（god system + 假独立） | 用户要求对抗审查 | 合并为 2 system，并固化三轴判定法 |
| 2026-05-11 | ANALYSE 初版未要求浮力/光学元件走 YAML（配置化越界反向违规） | 用户要求对抗审查 | 强制 user-facing 元件 YAML 化 |
| 2026-05-13 | 浮力 Canvas 内含物理计算和边界 clamp（违反 §4.5.4 原子化绘图 + §4.5.5 描述/渲染分离） | §4.5.4/§4.5.5 更新后回溯审查 | 将位置计算迁移到 BuoyancyResultWriteSystem，Canvas 改为纯消费 |
| 2026-05-14 | 杠杆域 `_LeverPainter` 统一绘制 beam + tickMarks + weights + fulcrum 四种异构元件 + Canvas 内含 clamp 边界逻辑（违反 §4.5.4.4 元件化绘制 + §4.5.4 原子化绘图） | 新增 §4.5.4.4 后回溯审查 | ✅ 已治理：拆分为 `_BeamPainter`/`_TickMarksPainter`/`_WeightPainter`/`_FulcrumPainter`，clamp 迁移到 `LeverResultWriteSystem` |
| 2026-05-14 | 浮力域 `_ContainerWallPainter` 同时绘制容器壁+刻度尺两种异构元件（违反 §4.5.4.4 元件化绘制） | 新增 §4.5.4.4 后回溯审查 | ✅ 已治理：拆分为 `_ContainerPainter` + `_RulerPainter`，力箭头移入 `buildPainters` |
| 2026-05-14 | 光学域 `_OpticsPainter` 同时绘制 mirrors + refractive + raySegments + lightSources 四种异构元件（违反 §4.5.4.4 元件化绘制） | 回溯审查 | ✅ 已治理：拆分为 `_MirrorPainter`/`_RefractiveSurfacePainter`/`_RaySegmentPainter`/`_LightSourcePainter` |

---

## §11 变更历史

| 版本 | 日期 | 变更内容 | 触发 |
|------|------|---------|------|
| v2.2 | 2026-05-24 | 新增 §4.7 第三方引擎接入规范（强制）：3 条强制要求（外部无状态内部可缓存 Adapter 模式 / 双向映射机制 Bidirectional Mapper / 渲染彻底解耦 EGPSpace Compliance）；§5 准入门禁 Step 1 追加 §4.7 引用；§6 新增 C38（Adapter 模式合规）+ C39（Mapper 类设计）；§7 新增 D32（reset() 方法实现）+ D33（引擎结果写回 ECS 且不直接渲染）。根因：Forge2D 与 ECS 的融合模式已经过验证，需要将其提炼为强制规范，确保未来所有第三方物理/化学引擎的接入都遵循相同的架构模式，防止架构腐化 | 用户要求将 Forge2D 与 ECS 的融合模式强制化，适用于所有未来引擎接入 |
| v2.1 | 2026-05-19 | 新增 §9 Reference Simulation Review（参考业界实现审查 · EDD 必答）：6 项必填（参考项目 / 对应知识点 / 可借鉴现象 / 不可照搬之处 / EGPLab 实现取舍 / 现象验收用例）；§4.6.7 EDD 闸门映射表新增 §9 行（C35/C36/D28/D29）；§6 新增 C35（参考项目来源权威性）+ C36（现象验收用例可客观验证）；§7 新增 D30（参考项目引用存在）+ D31（现象验收测试通过）。根因：EGPLab 实验设计长期缺少"参考业界实现"的系统性审查步骤，导致凭空设计实验、缺乏权威参考基线、现象验收缺乏客观验证等问题 | 建立 Reference Simulation Review 机制，将"参考业界实现"纳入工程流程 |
| v2.0 | 2026-05-18 | 新增 §3.6 物理常数单一来源原则（Physical Constant SSOT）：6 个违背物理本质子类定义（P1 物理常数硬编码 / P2 单位混淆 / P3 守恒律违反 / P4 量纲不一致 / P5 常数作用域泄漏 / P6 常数值过时）+ 7 条强制要求 + 跨学科适用示例；§6 新增 C33（constants 覆盖完整性）+ C34（常数值来源引用）；§7 新增 D28（无裸物理常数硬编码）+ D29（关键公式单位分析注释）。根因：多域代码审查发现 gravity=9.8 在 4 个文件 6 处硬编码、physics.json 中 lever/oscillator/circuit 域 constants 为空数组、Canvas 中 _defaultLiquidDensity=1000.0 无来源——§3.5 只覆盖本征/派生错位，无法防御此类更广泛的"违背物理本质"问题 | 治理"违背物理本质"问题类别（预防层：物理常数SSOT + 检测层：跨域反模式） |
| v1.9 | 2026-05-18 | 新增 §3.5 参数分类判定法（Intrinsic vs Derived）：三步分类流程（识别本征量 → 识别派生量 → 填写 EDD §3 联动声明表），含跨学科适用示例表和 C30/D23 违反判定标准；C30/D23 闸门增加 §3.5 交叉引用（派生量不得作为 Component 独立字段存储）。根因：浮力实验复盘发现 C30/D23 虽已声明"参数联动守恒量"，但缺少操作方法——Agent 不知道如何判断哪些参数是本征的、哪些是派生的 | 浮力阿基米德原理实验复盘（预防层：本征vs派生检查） |
| v1.8 | 2026-05-18 | 新增 §4.6.7 EDD 与 §6/§7 闸门映射表（EDD 节→C27-C32/D21-D27 对应关系）；§5 准入门禁新增 Step 11（ANALYSE 阶段必须输出 EDD）；§6 新增 C27-C32（EDD 合规闸门：元件种类覆盖/数量约束/元件关联/参数联动守恒量/CRITICAL现象testable/交互类型UI映射）；§7 新增 D21-D27（EDD 代码合规闸门：Canvas只遍历EDD kind/数量约束/参数联动回调/CRITICAL现象测试/交互UI控件一致/objectives+procedure写入/adaptation+organization写入）。根因：浮力实验"多一个浮体"Bug（C27/D21 防御）和"物体变大导致下沉"Bug（C30/D23 防御）暴露了 Q1-Q10 答案未成为硬性闸门项的流程缺陷 | 用户要求将 EDD（类比 GDD）与 §6/§7 闸门打通，形成 ANALYSE→ARCHITECT→CODE 闭环 |
| v1.7 | 2026-05-15 | 新增 §4.5.7 辅助物理概念元件化（强制）：4 类 schema（geometric_reference / vector_indicator / annotation / physical_quantity）+ ConceptualAid ECS 契约 + KnowledgeBackedValidator 启动期 3 项校验；§4.5.6 新增"辅助概念硬编码"反模式；§4.6.2 Q1 拆为 Q1.A（实物）+ Q1.B（辅助概念，必答禁跳过）；§4.6.4 Checklist 表 Q1 行同步拆分；§4.6.6 新增"跳过 Q1.B"和"辅助概念漏识别"反模式；§5 准入门禁 Step 1 追加 §4.5.7 引用，新增 Step 7 辅助概念合规声明；§6 增加 C21/C22/C23、§7 增加 D17/D18 检查项 | 用户指出光的反射/折射等实验中除光线外还有法线、角弧等辅助物理概念也必须作为元件，并要求推及所有实验。方案 A：搜索驱动 + 4 类归档 + 治理三层防御 |
| v1.6 | 2026-05-14 | 新增 §4.5.4.4 元件化绘制（Canvas 按元件分发 · 强制）+ §4.5.4.5 扩展合规检查表；§4.5.6 新增"超级 Painter"反模式；§6 增加 C20、§7 增加 D16 元件化检查项；§9 新增正例 5（电路域元件化绘制范本）；§10 记录杠杆域/浮力域统一绘制违规 | 用户指出"原子化绘图"的本质是"元件化绘制"——一个元件对应一个绘制单元，而非统一绘制函数 |
| v1.6.1 | 2026-05-14 | §10 新增光学域 `_OpticsPainter` 超级 Painter 违规记录及治理 | 4域合规审查：光学域是唯一仍违反 §4.5.4.4 的域 |
| v1.5 | 2026-05-14 | 拆分 §4.5.4 为两个独立条款：§4.5.4 原子化绘图（Canvas 纯消费原则）+ §4.5.5 描述/渲染分离（EGPSpace 模式）；原 §4.5.5 反模式→§4.5.6；更新所有交叉引用（§5/§6/§7/§9/§10） | 用户指出"原子化绘图"和"描述/渲染分离"是两个独立原则，不应混在一个标题下 |
| v1.4 | 2026-05-14 | 重写 §4.5.4：从"位移表现正确性（PositionReconciler）"升级为"原子化绘图：描述场景与渲染场景彻底分离（EGPSpace 模式 · 强制）"；新增 §4.5.4.1-4.5.4.4 四个子节；新增"Canvas 含物理逻辑"反模式；扩展 C5/C18/C19/D13-D15 自检项；补充 §9 正例 4 | EGPSpace 模式在浮力域落地验证，PositionReconciler 从未实际实现，旧 §4.5.4 与代码事实不符 |
| v1.3 | 2026-05-13 | 新增 §4.5.4：位移表现正确性（防穿模 + 平滑过渡）——PositionReconciler mixin 统一实现；新增"穿模"和"位移跳变"反模式 | 浮力实验物体多次穿底、密度变化时位移跳变 |
| v1.1 | 2026-05-12 | 新增 §4.5：横向学科扩展基础设施 + 纵向科学常识正确性门禁；扩展 C9-C13 / D7-D9 自检项 | 防止未来新学科与新实验再次出现"公式正确但现象/视觉/时序违背常识"的设计缺陷 |
| v1.0 | 2026-05-11 | 初版：四原则校准 + 三轴判定法 + 准入/准出清单 + 反模式清单 | 浮力光学 ARCHITECT 阶段两次违规 |
---

**本文件是硬性规范，不是说明文档。所有 Agent 在 ARCHITECT 阶段必须逐条自检 §6 清单，CODE 阶段必须逐条自检 §7 清单。**
