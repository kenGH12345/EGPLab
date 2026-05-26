# Experiment Design Document (EDD) — 并串联电路实验重构

> **实验 ID**: `series_basic`, `parallel_bulbs`
> **域**: `circuit`
> **设计时间**: 2026-05-26
> **遵循规范**: `output/architecture-principles.md` v1.9

---

## §1 Experiment Profile (实验档案)

| 字段 | `series_basic` | `parallel_bulbs` |
|------|-----------------|-------------------|
| **标题** | 串联电路入门 | 并联灯泡演示 |
| **描述** | 9V 电池 + 100Ω 电阻 + 0.5W 灯泡，单回路串联 | 9V 电池 + 两个 0.5W 灯泡并联 |
| **难度** | beginner | intermediate |
| **域** | circuit | circuit |
| **Solver Profile** | SOLVER-C1 | SOLVER-C1 |

---

## §2 Knowledge Retrieval Checklist (Q1-Q10)

### Q1.A — 实物元件清单 ✅

| 元件 | kind | labelZh | 现有？ |
|------|------|----------|--------|
| 电池 | `battery` | 电池 | ✅ |
| 导线 | `wire` | 导线 | ✅ |
| 灯泡 | `bulb` | 灯泡 | ✅ |
| 电阻 | `resistor` | 电阻 | ✅ |
| 开关 | `switch` | 开关 | ✅ |

**知识来源**: `physics.json` `circuit_series.components`

### Q1.B — 辅助物理概念元件 ✅

**结论**: 初中阶段不引入辅助概念元件。

**理由**:
1. 电流方向是符号约定，人教版九年级§15.3只在电路图约定箭头朝向作文字说明
2. 电场、磁场等场可视化在初中不引入
3. 串并联拓扑不需要额外几何参考线

**知识来源**: `physics.json` `circuit_series._aidsNote`

### Q2 — 元件数量 ✅

| 实验 | 电池 | 导线 | 灯泡 | 电阻 | 开关 |
|------|------|------|------|------|------|
| `series_basic` | 1 | 3+ | 1 | 1 | 0 |
| `parallel_bulbs` | 1 | 4+ | 2 | 0 | 0 |

**验证**: 符合 `physics.json` `minCount`/`maxCount` 约束。

### Q3 — 元件关联 ✅

**`series_basic` connections**:
```
battery/positive → resistor/a
resistor/b → bulb/a
bulb/b → battery/negative
```

**`parallel_bulbs` connections**:
```
battery/positive → bulb1/a
bulb1/b → battery/negative

battery/positive → bulb2/a
bulb2/b → battery/negative
```

### Q4 — 元件交互 ✅

| Source | Target | Mechanism | Formula |
|--------|--------|------------|----------|
| battery | wire | EMF 驱动电流 | Ohm's Law |
| wire | bulb | 电流流过，电能转换 | Joule heating |
| bulb | bulb | 串联：电流相等，电压分配 | Series resistance |
| switch | battery | 控制回路通断 | Ohm's Law |

**知识来源**: `physics.json` `circuit_series.interactions`

### Q5 — 可调属性（参数分类）✅

**参数分类判定法（§3.5）**:

| 参数 | 元件 | 分类 | 理由 |
|------|------|------|------|
| `voltage` | 电池 | **Intrinsic** | 独立可调，电源属性 |
| `resistance` | 电阻/灯泡 | **Intrinsic** | 独立可调，元件属性 |
| `ratedPower` | 灯泡 | **Intrinsic** | 独立可调，元件额定值 |
| `current` | 所有 | **Derived** | I = V/R，计算得出 |
| `power` | 灯泡 | **Derived** | P = I²R，计算得出 |

**改造说明**: 需要在 `physics.json` 的 `parameters` 中添加 `category: "intrinsic"` 或 `category: "derived"` 字段。

### Q6 — 实验目标 ✅

**知识目标**:
1. 理解串/并联电路特点
2. 理解欧姆定律
3. 知道串/并联电阻计算

**能力目标**:
1. 能识别和连接串/并联电路
2. 会比较灯泡亮度差异并解释原因

**素养目标**:
1. 安全用电意识
2. 体会科学方法

### Q7 — 实验流程 ✅

五阶段流程（`metadata.procedure`）:

| 阶段 | 标题 | 描述 |
|------|------|------|
| `intro` | 认识电路 | 观察电路结构 |
| `hypothesis` | 猜想 | 猜想电路规律 |
| `explore` | 探究 | 测量电流电压 |
| `verify` | 验证 | 验证定律/对比差异 |
| `conclude` | 总结 | 归纳特点，联系生活 |

### Q8 — 预期现象声明 ✅（必答）

| ID | When | Expect Behavior | Severity |
|----|------|-----------------|----------|
| PH-C1 | 开关闭合 | 电路通路，灯泡发光 | CRITICAL |
| PH-C2 | 开关断开 | 电路断路，灯泡熄灭 | CRITICAL |
| PH-C3 | 电阻增大 | 电流减小，灯泡变暗 | CRITICAL |
| PH-C4 | 灯泡烧毁 | 该支路断路 | MAJOR |
| **PH-C5** | **并联增加支路** | **干路电流增大，各支路独立** | **CRITICAL（需添加）** |

**补充 PH-C5**（并联电路特有现象）:

```json
{
  "id": "PH-C5",
  "when": "Adding parallel branches",
  "expectBehavior": "Total current increases, each branch operates independently",
  "expectBehaviorZh": "干路电流增大，各支路独立工作",
  "expectVisual": "Ammeter readings change, branch bulbs unaffected by other branches",
  "expectVisualZh": "电流表读数变化，各支路灯泡互不影响",
  "expectTiming": "Immediate",
  "expectException": "In parallel circuit, one branch failure does NOT affect other branches",
  "severity": "CRITICAL",
  "sourceRef": "PhET Circuit Construction Kit Simulation"
}
```

### Q9 — 学生交互操作 ✅（必答）

| 交互类型 | labelZh | 影响元件 | 物理效果 |
|----------|----------|----------|----------|
| drag | 拖动元件构建电路 | 所有 | 连接成回路 |
| click | 点击开关开/合 | switch | 通路/断路 |
| drag | 拖动电池调节电压 | battery | 改变电流 |
| drag | 拖动电阻调节阻值 | resistor | 改变电流 |
| toggle | 显示/隐藏电流方向 | wire | 辅助理解 |
| toggle | 显示/隐藏电压标注 | bulb/resistor | 辅助理解 |

### Q10 — 实验改造与组织 ✅

**改造策略**:

| 版本 | 描述 |
|------|------|
| `simplified` | 减少元件，固定电压，观察现象 |
| `extended` | 增加元件，引入不同阻值，测量验证 |
| `forSpecialNeeds` | 提供预设方案，减少操作 |

**组织方式**:
- 分组：2人一组
- 角色：接线员、读数记录员
- 时间：40分钟（intro 5 + hypothesis 5 + explore 15 + verify 10 + conclude 5）

---

## §3 参数联动声明表（Intrinsic/Derived 分类）

> 根据 §3.5 参数分类判定法

| 参数 | 分类 | 存储位置 | 计算方式 |
|------|------|----------|----------|
| `voltage` | Intrinsic | `battery.props.voltage` | 独立设置 |
| `resistance` | Intrinsic | `resistor.props.resistance` / `bulb.props.resistance` | 独立设置 |
| `ratedPower` | Intrinsic | `bulb.props.ratedPower` | 独立设置 |
| `current` | **Derived** | **不存储** | I = V/R_total |
| `power` | **Derived** | **不存储** | P = I²R |

**重要**: Derived 值不得作为 Component 独立字段存储。

---

## §4 Scientific Correctness Matrix (科学正确性矩阵)

| 门禁 ID | 问题 | 通过标准 | 严重性 | 状态 |
|---------|------|----------|--------|------|
| CS-C1 | 无源元件电阻是否非负？ | R >= 0 | MUST | ✅ PASS |
| CS-C2 | 电流方向是否从高电势到低电势？ | 常规电流方向正确 | MUST | ✅ PASS |
| CS-C3 | 无源元件功耗是否非负？ | P = I²R >= 0 | MUST | ✅ PASS |
| CS-C4 | 串联电路各元件电流是否相等？ | I_series 相同 | MUST | ✅ PASS |
| **CS-C5** | **并联电路各支路电压是否相等？** | **V_parallel 相同** | **MUST** | **需添加** |

**需要补充 CS-C5 门禁**（并联电路特有）。

---

## §5 EGPSpace 合规性声明 ✅

> 根据 §4.5.5 描述/渲染分离模式

**检查结果**:

1. **`CircuitCanvas` 继承自 `BaseExperimentCanvas`** ✅
   - 符合 EGPSpace 模式
   - 文件: `lib/domains/circuit/canvas/circuit_canvas.dart`

2. **使用 `CircuitRenderSnapshot.fromProvider(provider)`** ✅
   - 分离"描述场景"和"渲染场景"
   - `CircuitRenderSnapshot` 是纯数据类，不含物理计算

3. **`buildPainters()` 方法只负责绘制** ✅
   - `_ConnectionPainter` — 只绘制导线（消费 `WireSegment` 列表）
   - `_CircuitComponentPainter` — 绘制电路元件（消费 `CircuitRenderSnapshot`）
   - 零 ECS/Provider 知识

**结论**: 电路域 **已符合** EGPSpace 模式，无需修改。

---

## §6 元件化绘制合规性声明 ✅

> 根据 §4.5.4.4 元件化绘制 — 一个 CustomPainter 只绘制一种元件

**检查结果**:

| CustomPainter | 绘制内容 | 符合？ |
|---------------|------------|--------|
| `_ConnectionPainter` | 导线 | ✅ |
| `_CircuitComponentPainter` | 分发到 `PhysicsDraw` 静态方法 | ✅ |

**`PhysicsDraw` 静态方法检查**:

| 方法 | 绘制内容 | 符合？ |
|------|------------|--------|
| `PhysicsDraw.drawBulb()` | 灯泡 | ✅ |
| `PhysicsDraw.drawSwitch()` | 开关 | ✅ |
| `PhysicsDraw.drawBattery()` | 电池 | ✅ |
| `PhysicsDraw.drawResistor()` | 电阻 | ✅ |
| `PhysicsDraw.drawWire()` | 导线 | ✅ |

**结论**: 电路域 **已符合** 元件化绘制规范，无需修改。

---

## §7 三轴判定法分析 ✅

> 根据 §3 三轴判定法

**问题**: 重构并串联电路实验是否需要新增 System/Component？

| 轴 | 分析 | 结论 |
|----|------|------|
| **复杂性轴** | 现有 5 种元件足够，无需新增 | 不新增 Component |
| **变化轴** | 实验配置通过 JSON 驱动，无需新增 System | 不新增 System |
| **知识轴** | 初高中知识已覆盖，无需扩展 | 不扩展知识库 |

**结论**: 按照最小改动原则，只修改实验 JSON 和知识库，不新增 System/Component。

---

## §7 三轴判定法分析

> 根据 §3 三轴判定法

**问题**: 重构并串联电路实验是否需要新增 System/Component？

| 轴 | 分析 | 结论 |
|----|------|------|
| **复杂性轴** | 现有 5 种元件足够，无需新增 | 不新增 Component |
| **变化轴** | 实验配置通过 JSON 驱动，无需新增 System | 不新增 System |
| **知识轴** | 初高中知识已覆盖，无需扩展 | 不扩展知识库 |

**结论**: 按照最小改动原则，只修改实验 JSON 和知识库，不新增 System/Component。

---

## §8 待办事项（ARCHITECT 阶段）

1. **补充 PH-C5 现象** — 并联电路特有现象
2. **补充 CS-C5 门禁** — 并联电路电压相等门禁
3. **添加参数分类** — 在 `physics.json` 的 `parameters` 中添加 `category` 字段
4. **检查 EGPSpace 合规性** — 确认电路域是否符合描述/渲染分离
5. **检查元件化绘制合规性** — 确认 CustomPainter 是否一元件一绘制

---

## §9 参考资料

1. **人教版九年级物理** §15.3 串联和并联
2. **PhET Circuit Construction Kit Simulation** — https://phet.colorado.edu/sims/html/circuit-construction-kit-dc/latest/circuit-construction-kit-dc_en.html
3. **Wikipedia** — Ohm's Law: https://en.wikipedia.org/wiki/Ohm%27s_law
4. **Wikipedia** — Series and parallel circuits: https://en.wikipedia.org/wiki/Series_and_parallel_circuits
5. **架构准则** — `output/architecture-principles.md` v1.9

---

**EDD 版本**: v1.0
**审核状态**: 待审核
**下一步**: 进入 ARCHITECT 阶段
