---
name: experiment-design
version: 1.4.0
type: domain-skill
domains: [experiment, science, education, knowledge-retrieval]
dependencies: [project-standards, EGPLab]
load_level: task
max_tokens: 2000
triggers:
  keywords:
    - experiment
    - lab
    - physics
    - chemistry
    - biology
    - geography
    - astronomy
    - buoyancy
    - lever
    - circuit
    - optics
    - reflection
    - refraction
    - reaction
    - cell
    - ecosystem
    - component
    - interaction
    - objective
    - procedure
    - knowledge
    - checklist
    - student-interaction
    - adaptation
    - organization
    - 元件
    - 实验
    - 目标
    - 流程
    - 交互操作
    - 改造
    - 组织
  roles:
    - analyst
    - architect
    - developer
description: "EGPLab experiment design skill (domain-agnostic): guides the 10-question knowledge retrieval process for ANY scientific discipline, provides templates for Experiment Knowledge Retrieval Checklist, maps Q1-Q5+Q8+Q9 to <domain>.json schema, maps Q6-Q7+Q10 to experiment JSON schema, and includes search strategies and best practices from completed experiments."
---

# Skill: EGPLab Experiment Design Guide

> **Type**: Domain Skill
> **Version**: 1.3.0
> **Mandatory Companion**: `output/architecture-principles.md` §4.6 (Experiment Knowledge Retrieval Gate)
> **Relationship**: §4.6 defines WHAT must be done (gate rules); this skill defines HOW to do it (operational guide)

---

## Overview

Every new or modified experiment in EGPLab must go through a structured knowledge retrieval process before design. This skill provides:

1. **10-Question Deep Dive** — how to answer each question with evidence (Q1-Q5: domain knowledge; Q6-Q7: pedagogical design; Q8: expected phenomena; Q9: student interactions; Q10: experiment adaptation & organization)
2. **Data Mapping** — which JSON field each answer maps to
3. **Search Strategy** — where to find reliable scientific sources
4. **Filled Templates** — real examples from completed experiments
5. **Common Pitfalls** — lessons from past experiment designs

---

## 1. Ten Questions Deep Dive

### Q1.A: What experimental components does the experiment have?

**How to answer**:
1. Search for the apparatus used in the experiment (e.g., "Archimedes principle experiment apparatus" or "acid-base titration apparatus")
2. Identify each physical object that the student interacts with or observes
3. Map each to a `kind` string in `<domain>.json` → `components`

**Data mapping**:
```
<domain>.json → components[].kind        = component identifier (e.g., "block", "lever_beam", "beaker", "microscope")
<domain>.json → components[].labelZh     = Chinese display name
<domain>.json → components[].description = scientific purpose
```

**Search strategy**:
- Wikipedia: search "[experiment name] apparatus" or "[scientific law] experiment setup"
- Khan Academy: look for lab simulations or interactive demos
- Textbook: check the "实验" section in 人教版 textbook for the relevant chapter

**Example (Buoyancy)**:
| kind | labelZh | Scientific Purpose |
|------|---------|-------------------|
| block | 物块 | Object whose buoyancy is measured; varies in density/volume |
| water_container | 水槽 | Provides fluid medium for displacement |
| spring_balance | 弹簧测力计 | Measures apparent weight loss (= buoyant force) |

---

### Q1.B: What conceptual aid components does the experiment have? (MANDATORY · NEVER SKIP)

> **Why this question is mandatory** (architecture-principles.md §4.5.7): physical experiments visualize laws through more than just instruments. Normal lines, force arrows, lever-arm dashed lines, angle arcs, current-direction arrows, water-surface lines, and field visualizations are also components. Hard-coding them in Canvas violates §4.5.4.4 element-based rendering. Q1.A captures **instruments** (what students place); Q1.B captures **conceptual aids** (what reveals the physical law).

**5-Step SOP (must execute all 5)**:

#### Step 1 — Search for textbook illustrations
Search for the canonical figure of the experiment in authoritative sources:

| Source Type | Where to look | What you are looking for |
|------------|---------------|------------------------|
| 人教版教材 | 相应学科课本相应章节插图 | 教材里实际画出的所有非实物元素（虚线、箭头、弧、字母标注） |
| 国家中小学智慧教育平台 | 教学视频 + 板书截图 | 教师讲解时手绘的辅助线/箭头 |
| 教师用书 / 课程标准 | 实验探究小节 | "应当画出"的明确指引 |
| HyperPhysics / ChemGuide / BioGuide | concept-visualization 页 | 国际通行的 aid 画法 |

**Output of Step 1**: a list of figure URLs/textbook page numbers.

#### Step 2 — Enumerate every non-instrument visual element from the figures
For each figure collected in Step 1, list every visual element that is NOT an instrument from Q1.A. Include:

- Geometric reference lines (虚线 / 法线 / 水平线 / 对称轴)
- Arrows (箭头) labeled with letters/symbols (G, F, F₁, F₂, I 等)
- Angle arcs (弧形, often labeled θ)
- Position markers (O / fulcrum dot)
- Field visualizations (color gradients, contour lines)

**Output of Step 2**: a flat list of "<element name> in <figure URL>".

#### Step 3 — Classify each element into one of 4 categories
Apply the classification rules from §4.5.7.3:

| Category | When to use | Already-known examples |
|---------|-----------|----------------------|
| `geometric_reference` | The element provides a coordinate reference (vertical/horizontal/symmetric axis). Removing it would not change forces but would make positions un-readable. | normal_line (reflection), water_surface_line (buoyancy), 铅垂线, 支撑面 |
| `vector_indicator` | The element shows direction + magnitude of a physical vector (force, current, field). | gravity_arrow, buoyancy_arrow, force_arrow_F1/F2 (lever), current_direction_arrow |
| `annotation` | The element marks an angle, a distance, an arm, or labels a key location. Removing it leaves the geometry intact but the law un-explainable. | incidence_angle_arc, reflection_angle_arc, arm_dashed_L1/L2 (lever), fulcrum_marker |
| `physical_quantity` | The element maps an invisible scalar/vector field to a visible scale (color/contour/grid). | temperature color-scale, electric potential contour, magnetic field intensity |

If an element resists classification, **do NOT invent a new category**. File a `/wf` governance task to extend §4.5.7.3.

**Output of Step 3**: a table `aid kind | labelZh | category | derivedFrom (Q1.A kinds) | sourceRef`.

#### Step 4 — Cite textbook evidence for each aid
Every aid row must have a `sourceRef` containing **publisher + grade + chapter + figure number**.

✅ Good: `"sourceRef": "人教版八年级上册 §4.2 光的反射 图 4.2-3"`
❌ Bad: `"sourceRef": "光学教材"` or `"sourceRef": "general physics"`

#### Step 5 — Declare exit if aids are absent (still mandatory)
If after Steps 1-4 you conclude the experiment genuinely has NO conceptual aids (e.g. introductory series circuit at junior high), you MUST still:

1. Set `"conceptualAids": []` in `physics.json`
2. Add `"_aidsNote": "<textbook search evidence + physical reason for absence>"`
3. Do NOT silently omit the field — silence = miss = §4.6.6 anti-pattern (Skip Q1.B)

**Worked exit-declaration example** (circuit_series at junior-high level):
```jsonc
"circuit_series": {
  ...
  "conceptualAids": [],
  "_aidsNote": "初中起步阶段串联电路不引入辅助概念元件：(1) 电流方向是符号约定，人教版九年级§15.3中只在电路图约定箭头朝向作文字说明，未作为独立 aid 画出；(2) 电场、磁场等场可视化在初中不引入；(3) 串联拓扑不需要额外几何参考线。若后续升级到高中阶段或引入电场可视化，需重新走 Q1.B 检索。资料来源：人教版初中物理九年级 §15.3 串联和并联。"
}
```

**Data mapping**:
```
<domain>.json → conceptualAids[].kind         = aid identifier (snake_case, globally unique)
<domain>.json → conceptualAids[].labelZh      = Chinese display name
<domain>.json → conceptualAids[].category     = one of 4 enums (see §4.5.7.3)
<domain>.json → conceptualAids[].derivedFrom  = Q1.A kinds this aid is attached to
<domain>.json → conceptualAids[].sourceRef    = publisher+grade+chapter+figure
<domain>.json → conceptualAids[].renderHint   = optional visual hint (color/stroke/label) — NO position math
```

---

### Q2: How many of each component is needed?

**How to answer**:
1. Determine the minimum count needed to demonstrate the core physical law
2. Determine the maximum count that is pedagogically useful without cluttering
3. Cite the specific experiment setup in your source

**Data mapping**:
```
<domain>.json → components[].minCount = minimum number (usually 1)
<domain>.json → components[].maxCount = maximum number (scientific + UX constraint)
```

**Search strategy**:
- Look at standard lab kits: how many blocks, how many containers are provided?
- Check curriculum standards: does the experiment require comparison (≥2 objects)?

**Example (Lever)**:
- `lever_beam`: minCount=1, maxCount=1 (one fulcrum system per experiment)
- `weight`: minCount=1, maxCount=6 (need at least 1 to apply force; 6 allows torque balance exploration)
- `fulcrum`: minCount=1, maxCount=1 (single pivot point)

---

### Q3: How are components connected?

**How to answer**:
1. Identify physical connection points (ports) on each component
2. Define which ports can connect to which other ports
3. Specify the topology (series, parallel, tree, mesh)
4. Describe the physical meaning of each connection

**Data mapping**:
```
<domain>.json → connections[].fromKind  = source component kind
<domain>.json → connections[].fromPort  = source port name
<domain>.json → connections[].toKind    = target component kind
<domain>.json → connections[].toPort    = target port name
<domain>.json → connections[].type      = "physical" | "logical" | "energy_flow"
<domain>.json → connections[].description = what flows through this connection
```

**Search strategy**:
- Find circuit diagrams (for circuit experiments) or apparatus schematics
- Look for labeled diagrams showing which parts connect where

**Example (Circuit Series)**:
| fromKind | fromPort | toKind | toPort | type | description |
|----------|----------|--------|--------|------|-------------|
| battery | positive | wire | end_a | physical | Current flows from battery+ |
| wire | end_b | bulb | terminal_a | physical | Wire carries current to bulb |
| bulb | terminal_b | bulb | terminal_a | physical | Series connection point |
| switch | contact_b | battery | negative | physical | Circuit completion path |

---

### Q4: How do components interact?

**How to answer**:
1. Identify causal relationships: "When X changes, Y responds because of Z"
2. Specify the physical law governing each interaction
3. Determine if the interaction is direct (contact) or indirect (field/medium)

**Data mapping**:
```
<domain>.json → interactions[].source   = component kind that initiates
<domain>.json → interactions[].target   = component kind that responds
<domain>.json → interactions[].mechanism = scientific law or process
<domain>.json → interactions[].formula  = mathematical relationship (reference to formulas[])
<domain>.json → interactions[].direction = "positive" | "negative" | "bidirectional"
```

**Search strategy**:
- Search "[scientific law] cause and effect" or "[phenomenon] mechanism"
- Wikipedia sections usually list the causal chain for the relevant topic
- HyperPhysics (hyperphysics.phy-astr.gsu.edu) for physics; ChemGuide for chemistry; BioGuide for biology
- Khan Academy for cross-discipline interactive explanations

**Example (Buoyancy)**:
| source | target | mechanism | formula | direction |
|--------|--------|-----------|---------|-----------|
| water_container | block | Archimedes' principle: displaced fluid exerts upward force | F_buoyancy = ρ_fluid × V_displaced × g | positive |
| block | water_container | Block displaces fluid equal to submerged volume | V_displaced = V_submerged | bidirectional |
| spring_balance | block | Measures net force (gravity minus buoyancy) | F_apparent = m×g - F_buoyancy | negative |

---

### Q5: Which properties are adjustable?

**How to answer**:
1. List ALL physical properties of each component
2. Classify as: user-adjustable (slider/drag), simulation-adjustable (auto), or fixed
3. For adjustable properties, define: min, max, default, step, unit
4. Cite the physically valid range from textbooks or engineering data

**Data mapping**:
```
<domain>.json → parameters[].kind      = which component
<domain>.json → parameters[].name      = property name (e.g., "density", "length", "concentration")
<domain>.json → parameters[].min       = minimum value
<domain>.json → parameters[].max       = maximum value
<domain>.json → parameters[].default   = default value
<domain>.json → parameters[].step      = slider step
<domain>.json → parameters[].unit      = scientific unit
<domain>.json → parameters[].adjustable = true | false
```

**Search strategy**:
- Check textbook example problems: what values do they use?
- Look up material property tables (density of common materials, etc.)
- Curriculum constraints: what range is appropriate for the target grade level?

**Example (Lever)**:
| kind | name | min | max | default | unit | adjustable | Source |
|------|------|-----|-----|---------|------|-----------|--------|
| weight | mass | 0.05 | 5.0 | 1.0 | kg | true | 人教版八年级杠杆实验 |
| weight | position | 0.0 | 1.0 | 0.5 | ratio | true | Beam length ratio |
| lever_beam | length | 0.5 | 2.0 | 1.0 | m | false | Fixed beam |

---

### Q6: What are the experiment objectives?

**How to answer**:
1. Search the national curriculum standard (课程标准) for the relevant chapter
2. Extract three-dimensional objectives: 知识目标, 能力目标, 素养目标
3. Ensure each objective references specific formulas or components from Q1-Q5

**Data mapping**:
```
experiment.json → objectives.knowledge[] = 知识目标 (what students should understand)
experiment.json → objectives.ability[]   = 能力目标 (what students should be able to do)
experiment.json → objectives.literacy[]  = 素养目标 (scientific thinking/values)
```

**Search strategy**:
- **Primary source**: 《义务教育课程标准》or 《普通高中课程标准》(for the relevant discipline)
- **Secondary source**: 人教版教师用书 (Teacher's Guide) for the relevant chapter
- **Tertiary source**: 优秀教案 from education resource sites (学科网, 菁优网)

**Example (Lever - 杠杆)**:
- 知识目标: "理解杠杆平衡条件 F₁L₁ = F₂L₂，能分析简单杠杆类工具"
- 能力目标: "能通过实验探究杠杆平衡条件，会记录和处理实验数据"
- 素养目标: "体会从具体到抽象的科学思维方法，认识杠杆在生活中的广泛应用"

---

### Q7: What is the experiment procedure?

**How to answer**:
1. Reference a standard experiment procedure from textbook or teacher's guide
2. Break into 5 canonical phases: 导入 → 猜想 → 探究 → 验证 → 总结
3. Each step should reference specific components and interactions from Q1-Q4
4. Each step should identify which objective from Q6 it serves

**Data mapping**:
```
experiment.json → procedure[].phase         = "intro" | "hypothesis" | "explore" | "verify" | "conclude"
experiment.json → procedure[].title         = step title
experiment.json → procedure[].description   = detailed instruction
experiment.json → procedure[].relatedFormulas[] = formula names from physics.json
experiment.json → procedure[].relatedComponents[] = component kinds from physics.json
experiment.json → procedure[].objectivesServed[] = which objectives this step serves
```

**Search strategy**:
- Check textbook "实验探究" section for step-by-step procedure
- Teacher's guide often has detailed procedure with time estimates
- Look for video demos on education platforms (国家中小学智慧教育平台)

**Example (Lever - simplified)**:
| phase | title | relatedFormulas | relatedComponents | objectivesServed |
|-------|-------|----------------|-------------------|-----------------|
| intro | 认识杠杆 | lever_balance | lever_beam, fulcrum | 知识目标[0] |
| hypothesis | 猜想平衡条件 | lever_balance | weight, lever_beam | 能力目标[0] |
| explore | 探究杠杆平衡 | lever_balance | weight, lever_beam, fulcrum | 能力目标[0], 知识目标[0] |
| verify | 验证平衡条件 | lever_balance | weight, lever_beam | 知识目标[0] |
| conclude | 总结与应用 | lever_balance | all | 素养目标[0], 知识目标[1] |

---

### Q8: What are the expected phenomena for each key state? (§4.5.2 behavior + visual + timing + exception)

> **Why this question exists**: Q1-Q7 answer "what exists" and "how it works logically", but they do NOT answer "what it should LOOK like and BEHAVE like in motion". Without Q8, implementers guess at animation speed, transition behavior, and visual feedback — leading to teleporting objects, missing labels, incorrect tilt angles, and other violations of §4.5.2's three-layer correctness (formula / behavior / visual).

**How to answer**:
1. Search PhET Simulations / textbook experiment videos / real experiment recordings for this experiment type
2. Observe what actually happens in each key state — focus on: motion direction, speed, transition smoothness, what labels/values are displayed, what should NOT appear
3. For each key state, fill one row in the Phenomena Table below
4. Every declaration must have a source (PhET sim name + URL, textbook chapter + figure, or video URL)
5. If no phenomenon can be found for a state, declare `_phenomenaNote` with the search evidence

**Data mapping**:
```
<domain>.json → phenomena[].id               = unique identifier (e.g., "PH-B1")
<domain>.json → phenomena[].when             = trigger condition (e.g., "rho_object > rho_fluid")
<domain>.json → phenomena[].expectBehavior   = expected behavior (English)
<domain>.json → phenomena[].expectBehaviorZh = expected behavior (Chinese)
<domain>.json → phenomena[].expectVisual     = expected visual appearance (English)
<domain>.json → phenomena[].expectVisualZh   = expected visual appearance (Chinese)
<domain>.json → phenomena[].expectTiming     = expected timing/duration (e.g., "0.5-2s")
<domain>.json → phenomena[].expectException  = expected handling of extreme/boundary cases
<domain>.json → phenomena[].severity         = "CRITICAL" | "MAJOR" | "MINOR"
<domain>.json → phenomena[].sourceRef        = textbook/simulation source reference
```

**Search strategy**:
- **PhET Simulations** (phet.colorado.edu) — covers physics, chemistry, biology, earth science; observe animation behavior for each parameter change; note transition speed, label visibility, visual feedback
- **ChemCollective** (chemcollective.org) — virtual chemistry labs; observe reaction phenomena, color changes, precipitate formation timing
- **BioInteractive** (biointeractive.org) — biology simulations; observe cell processes, ecological dynamics, molecular interactions
- **人教版教材配套实验视频** — observe real experiment timing, motion speed, and visual elements for any discipline
- **Algodoo / Physics Sandbox** — compare physical simulation motion behavior
- **YouTube / B站 实验演示视频** — observe real-world object motion speed and behavior across all disciplines
- **Khan Academy** — observe how interactive exercises present visual feedback

**4-step SOP for each key state**:
1. **Identify the state**: What parameter condition triggers this state? (e.g., ρ_object > ρ_fluid)
2. **Search real behavior**: Watch PhET/video — what does the object actually DO? How fast? What labels appear?
3. **Declare expected phenomenon**: Write exact expected behavior, visual, timing in the table
4. **Cite source**: Record which PhET sim / textbook figure / video at timestamp

**Phenomena Table template**:
| id | when (trigger condition) | expectBehaviorZh | expectVisualZh | expectTiming | severity | sourceRef |
|----|--------------------------|-----------------|---------------|-------------|----------|-----------|

**Example (Buoyancy — 浮力)**:
| id | when | expectBehaviorZh | expectVisualZh | expectTiming | severity | sourceRef |
|----|------|-----------------|---------------|-------------|----------|-----------|
| PH-B1 | ρ物体>ρ液体 | 物体下沉至容器底部 | 物体从水面匀速下移至底，无瞬移 | 0.5-2秒完成下沉 | CRITICAL | PhET Buoyancy sim + 人教版八下§10.1 |
| PH-B2 | ρ物体<ρ液体 | 物体漂浮，部分露出水面 | 物体先下沉再上浮再稳定，部分露出 | 轻微晃动后0.3-1秒稳定 | CRITICAL | PhET Buoyancy sim |
| PH-B3 | ρ物体==ρ液体 | 物体悬浮在液体中任意深度 | 物体停留在液体中任意位置 | 直接稳定，无振荡 | MAJOR | PhET Buoyancy sim |
| PH-B4 | 密度参数突变 | 物体平滑过渡到新位置 | 无瞬移，有平滑动画过渡 | 过渡时间0.3-1秒 | CRITICAL | §4.5.4.3 合规检查表 |
| PH-B5 | 物体浸入水中 | 水面上升 | 水面线随浸入体积上升，排开体积可见 | 同步于物体下沉 | MAJOR | 人教版八下§10.1 阿基米德原理图 |
| PH-B6 | 弹簧秤悬挂物体 | 弹簧秤示数变化 | 浸入后弹簧秤读数减小，浮力=重力-视重 | 同步于物体浸入 | CRITICAL | 人教版八下§10.1 称重法测浮力 |

**Example (Lever — 杠杆)**:
| id | when | expectBehaviorZh | expectVisualZh | expectTiming | severity | sourceRef |
|----|------|-----------------|---------------|-------------|----------|-----------|
| PH-L1 | F₁L₁ > F₂L₂ | 杠杆向力矩大的一侧倾斜 | 倾斜角度与力矩差成比例，至少5°可感知 | 0.3-1秒过渡 | CRITICAL | PhET Balancing Act sim |
| PH-L2 | F₁L₁ == F₂L₂ | 杠杆水平平衡 | 杠杆呈水平状态，无倾斜 | 直接稳定 | CRITICAL | 人教版八下§12.1 杠杆平衡条件 |
| PH-L3 | 砝码挂载/移除 | 杠杆平滑过渡到新平衡位 | 无瞬移，有过渡动画 | 0.3-1秒 | CRITICAL | §4.5.4.3 合规检查表 |
| PH-L4 | 砝码挂载 | 力臂虚线和力箭头显示 | 动力/阻力箭头沿力的方向，力臂虚线从支点到力的作用线垂直 | 立即显示 | MAJOR | 人教版八下§12.1 图12.1-3 |
| PH-L5 | 力矩不平衡 | 力矩值（F×L）在杠杆臂上可见显示 | 力矩数值标注在对应侧 | 立即显示 | MAJOR | PhET Balancing Act sim |

**Example (Optics Reflection — 光的反射)**:
| id | when | expectBehaviorZh | expectVisualZh | expectTiming | severity | sourceRef |
|----|------|-----------------|---------------|-------------|----------|-----------|
| PH-R1 | 光线射入镜面 | 反射光线按反射定律射出 | 入射角=反射角，法线垂直于镜面 | 即时，无延迟 | CRITICAL | PhET Bending Light sim |
| PH-R2 | 调整入射角 | 反射角同步变化 | 入射角弧和反射角弧同步更新，保持相等 | 即时同步 | CRITICAL | 人教版八上§4.2 反射定律 |
| PH-R3 | 入射角=0° | 光线沿法线方向反射 | 入射光线和反射光线均沿法线，重合 | 即时 | MAJOR | 教材特殊角度演示 |

**Example (Circuit Series — 串联电路)**:
| id | when | expectBehaviorZh | expectVisualZh | expectTiming | severity | sourceRef |
|----|------|-----------------|---------------|-------------|----------|-----------|
| PH-C1 | 开关闭合 | 电路通路，灯泡发光 | 灯泡由暗变亮，无瞬亮 | 0.1-0.3秒亮起 | CRITICAL | PhET Circuit Construction Kit sim |
| PH-C2 | 开关断开 | 电路断路，灯泡熄灭 | 灯泡由亮变暗，无瞬灭 | 0.1-0.3秒熄灭 | CRITICAL | PhET Circuit Construction Kit sim |
| PH-C3 | 增加电阻 | 电流减小，灯泡变暗 | 灯泡亮度渐变，电流表/电压表示数同步变化 | 0.1-0.3秒过渡 | CRITICAL | 欧姆定律演示实验 |
| PH-C4 | 灯泡烧毁 | 该支路断路 | 灯泡变黑/暗，电流为零 | 即时 | MAJOR | PhET Circuit sim |

---

### Q9: What operations can students perform? (Student Interactions)

> **Why this question exists**: Q1-Q5 answer "what exists and how it works physically", Q6-Q7 answer "what students should learn and how to do it", Q8 answers "what it should look and behave like". But they do NOT answer **how students actually interact with the experiment** — what actions can they perform to explore the physics? Without Q9, implementers risk building a passive simulation where students can only watch, not manipulate — violating PhET's core design principle of "direct manipulation for learning."

**How to answer**:
1. Search PhET Simulations / ChemCollective / BioInteractive / interactive experiment platforms for this experiment type
2. Observe what interactions are available: drag, slider, radio button, checkbox, click, double-click, pinch/zoom
3. For each interactive element, describe: the action, the object it affects, the scientific consequence, and the interaction type
4. Reference PhET's design principle: "Interactives should support direct manipulation of the phenomenon being studied"

**Data mapping**:
```
<domain>.json → studentInteractions[].id                = unique identifier (e.g., "SI-B1")
<domain>.json → studentInteractions[].labelZh            = Chinese display name (e.g., "拖动物块入水")
<domain>.json → studentInteractions[].interactionType    = "drag" | "slider" | "radio" | "checkbox" | "click" | "double_click" | "pinch_zoom" | "toggle"
<domain>.json → studentInteractions[].affectedComponent  = Q1.A component kind(s) this interaction affects
<domain>.json → studentInteractions[].affectedParameter  = Q5 parameter kind(s) this interaction adjusts (if applicable)
<domain>.json → studentInteractions[].physicalEffectZh   = Chinese description of scientific consequence (e.g., "改变物块密度，观察浮沉状态")
<domain>.json → studentInteractions[].sourceRef          = PhET/ChemCollective/BioInteractive sim name + URL / textbook interactive demo reference
```

**Search strategy**:
- **PhET Simulations** — primary source for interaction design across physics, chemistry, biology, earth science; each sim clearly shows draggable objects, sliders, and buttons
- **ChemCollective** — virtual chemistry lab interactions: drag reagents, adjust concentrations, control temperature
- **BioInteractive** — biology simulation interactions: adjust variables, run simulations, explore datasets
- **人教版教材配套交互资源** — national smart education platform interactive demos for all disciplines
- **Khan Academy exercises** — observe interaction patterns (drag, select, input) across all subjects
- **NOVA Labs / Algodoo** — observe sandbox-style free exploration interactions

**Interaction Table template**:
| id | labelZh | interactionType | affectedComponent | affectedParameter | physicalEffectZh | sourceRef |
|----|---------|----------------|-------------------|-------------------|------------------|-----------|

**Example (Buoyancy — 浮力)**:
| id | labelZh | interactionType | affectedComponent | affectedParameter | physicalEffectZh | sourceRef |
|----|---------|----------------|-------------------|-------------------|------------------|-----------|
| SI-B1 | 拖动物块入水 | drag | block | position | 将物块放入水槽中，观察浮沉状态 | PhET Buoyancy sim |
| SI-B2 | 调整物块密度 | slider | block | density | 改变物块密度（500-11000 kg/m³），观察浮沉变化 | PhET Buoyancy sim |
| SI-B3 | 调整液体密度 | slider | water_container | fluid_density | 改变液体密度（700-13600 kg/m³），观察物体浮沉变化 | PhET Buoyancy sim |
| SI-B4 | 切换物块材质 | radio | block | density (preset) | 选择不同材质（软木/木/铁/铜），密度自动设置 | PhET Buoyancy sim |
| SI-B5 | 读取弹簧秤 | click/read | spring_balance | reading | 点击弹簧秤读取视重，计算浮力 | 人教版八下§10.1 称重法 |

**Example (Lever — 杠杆)**:
| id | labelZh | interactionType | affectedComponent | affectedParameter | physicalEffectZh | sourceRef |
|----|---------|----------------|-------------------|-------------------|------------------|-----------|
| SI-L1 | 拖动砝码到杠杆 | drag | weight | position | 将砝码挂到杠杆臂上指定位置 | PhET Balancing Act sim |
| SI-L2 | 调整砝码质量 | slider | weight | mass | 改变砝码质量（0.05-5kg），观察平衡变化 | PhET Balancing Act sim |
| SI-L3 | 移动支点 | drag | fulcrum | position | 改变支点位置，观察杠杆倾斜和平衡变化 | PhET Balancing Act sim |
| SI-L4 | 切换力/力臂显示 | toggle | — | — | 显示/隐藏力箭头和力臂虚线 | PhET Balancing Act sim |

**Example (Optics Reflection — 光的反射)**:
| id | labelZh | interactionType | affectedComponent | affectedParameter | physicalEffectZh | sourceRef |
|----|---------|----------------|-------------------|-------------------|------------------|-----------|
| SI-R1 | 调整入射角 | slider | light_source | incidenceAngle | 改变入射角（0-90°），观察反射角变化 | PhET Bending Light sim |
| SI-R2 | 移动光源位置 | drag | light_source | position | 拖动光源改变入射方向，观察反射方向变化 | PhET Bending Light sim |
| SI-R3 | 切换镜面类型 | radio | mirror | curvature | 选择平面镜/凹面镜/凸面镜，观察不同反射效果 | PhET Bending Light sim |

**Example (Circuit Series — 串联电路)**:
| id | labelZh | interactionType | affectedComponent | affectedParameter | physicalEffectZh | sourceRef |
|----|---------|----------------|-------------------|-------------------|------------------|-----------|
| SI-C1 | 闭合/断开开关 | click | switch | state | 控制电路通断，观察灯泡亮灭 | PhET Circuit Construction Kit sim |
| SI-C2 | 拖动电池 | drag | battery | position | 在电路中添加/移动电池 | PhET Circuit Construction Kit sim |
| SI-C3 | 调整电压 | slider | battery | voltage | 改变电源电压（1-12V），观察灯泡亮度和电表读数变化 | PhET Circuit Construction Kit sim |
| SI-C4 | 调整电阻 | slider | resistor | resistance | 改变电阻值（1-100Ω），观察电流和灯泡亮度变化 | PhET Circuit Construction Kit sim |
| SI-C5 | 拖动电表 | drag | ammeter/voltmeter | position | 在电路中接入电流表/电压表，测量电流和电压 | PhET Circuit Construction Kit sim |

---

### Q10: How to adapt and organize the experiment? (Experiment Adaptation & Organization)

> **Why this question exists**: Q1-Q9 answer "what the experiment IS and how students interact with it", but they do NOT answer **how to adapt the experiment for different teaching contexts and how to organize it effectively**. Real science teaching involves: adapting experiments to available equipment, modifying difficulty for different grade levels, organizing group collaboration, and connecting to real-world applications. Without Q10, implementers risk building a rigid, one-size-fits-all experiment that doesn't adapt to actual classroom needs.

**How to answer**:
1. Search curriculum standards and teacher's guides for experiment adaptation guidelines
2. Identify the dimensions of adaptation: equipment substitution, difficulty scaling, time management
3. Describe the organization pattern: individual vs. group, roles, collaboration model
4. Connect to real-world applications and cross-disciplinary extensions

**Data mapping**:
```
experiment.json → adaptation.equipmentSubstitution[]  = alternative equipment when standard apparatus is unavailable
experiment.json → adaptation.difficultyScaling[]       = how to simplify or complicate the experiment for different levels
experiment.json → adaptation.timeManagement            = suggested duration and time allocation for each phase
experiment.json → adaptation.realWorldConnections[]    = real-world applications and cross-disciplinary links

experiment.json → organization.mode                    = "individual" | "pair" | "group" | "whole_class"
experiment.json → organization.groupSize               = number of students per group (if group mode)
experiment.json → organization.roles[]                 = roles within the group (e.g., "实验操作员", "数据记录员", "安全监督员", "汇报员")
experiment.json → organization.collaborationModel      = "sequential" | "parallel" | "round_robin" | "jigsaw"
experiment.json → organization.safetyProtocols[]       = safety rules specific to this experiment
```

**Search strategy**:
- **人教版教师用书** — primary source for experiment organization (group size, roles, time allocation) across all disciplines
- **国家中小学智慧教育平台** — experiment adaptation guidelines and alternative setups for all subjects
- **实验改进与创新 literature** — equipment substitution and difficulty scaling strategies (e.g., 《初中物理实验改进与创新》, 《化学实验改进与设计》)
- **课程标准** — grade-appropriate requirements and safety protocols for each discipline

**Adaptation Table template**:
| dimension | item | description | sourceRef |
|-----------|------|-------------|-----------|

**Organization Table template**:
| field | value | sourceRef |
|-------|-------|-----------|

**Example (Buoyancy — 浮力)**:

Adaptation:
| dimension | item | description | sourceRef |
|-----------|------|-------------|-----------|
| equipment | 弹簧秤替代 | 若无弹簧秤，可用橡皮筋+刻度尺自制测力计 | 人教版八下§10.1 教师用书 |
| equipment | 量筒替代 | 若无量筒，可用刻度尺+规则容器计算体积 | 初中物理实验改进 |
| difficulty | 初中入门版 | 只做"称重法测浮力"，不引入阿基米德公式 | 课程标准·基础要求 |
| difficulty | 进阶版 | 同时用称重法和阿基米德原理法，验证二者一致 | 课程标准·提高要求 |
| difficulty | 拓展版 | 探究浮力与液体密度的关系，引入不同液体 | 课程标准·拓展要求 |
| time | 标准课时 | 1课时（45分钟）：导入5min→猜想5min→探究20min→验证10min→总结5min | 教师用书 |
| time | 缩减课时 | 0.5课时：简化导入和猜想，快速进入探究 | 课时不足时应急方案 |
| realWorld | 轮船浮力 | 轮船用空心结构增大排水体积来实现漂浮 | 人教版八下§10.3 |
| realWorld | 潜艇浮沉 | 潜艇通过注水/排水改变自身密度实现浮沉 | 人教版八下§10.3 |
| realWorld | 热气球 | 热空气密度小于冷空气，提供浮力升空 | 跨学科·热学 |

Organization:
| field | value | sourceRef |
|-------|-------|-----------|
| mode | group | 人教版教师用书·浮力实验 |
| groupSize | 3-4人 | 人教版教师用书·分组建议 |
| roles[0] | 实验操作员 — 负责放置物块、读取弹簧秤 | 教师用书 |
| roles[1] | 数据记录员 — 记录物块密度、弹簧秤读数、浮力值 | 教师用书 |
| roles[2] | 安全监督员 — 确保水不溢出、弹簧秤不超量程 | 教师用书 |
| roles[3] | 汇报员 — 总结实验结论并汇报 | 教师用书 |
| collaborationModel | parallel（各组独立探究不同密度物块的浮沉） | 教师用书 |
| safetyProtocols[0] | 水槽放置平稳，防止倾倒 | 实验安全规范 |
| safetyProtocols[1] | 弹簧秤竖直使用，避免横向拉扯损坏 | 弹簧秤使用规范 |
| safetyProtocols[2] | 物块轻拿轻放，防止溅水 | 实验安全规范 |

**Example (Lever — 杠杆)**:

Adaptation:
| dimension | item | description | sourceRef |
|-----------|------|-------------|-----------|
| equipment | 均匀刻度尺替代杠杆 | 若无专用杠杆，可用均匀刻度尺+支点架 | 初中物理实验改进 |
| equipment | 硬币替代砝码 | 若无标准砝码，可用硬币叠放作为重物 | 教师用书·替代方案 |
| difficulty | 入门版 | 只探究等臂天平式平衡（F₁L₁ = F₂L₂ 且 L₁=L₂） | 课程标准·基础要求 |
| difficulty | 进阶版 | 探究不等臂平衡，理解力矩概念 | 课程标准·提高要求 |
| difficulty | 拓展版 | 杠杆分类（省力/费力/等臂）和生活应用 | 课程标准·拓展要求 |
| time | 标准课时 | 1课时（45分钟）：认识5min→猜想5min→探究20min→验证10min→总结5min | 教师用书 |
| realWorld | 剪刀 | 省力杠杆（中间支点） | 人教版八下§12.2 |
| realWorld | 钓鱼竿 | 费力杠杆（省距离） | 人教版八下§12.2 |
| realWorld | 天平 | 等臂杠杆 | 人教版八下§12.2 |

Organization:
| field | value | sourceRef |
|-------|-------|-----------|
| mode | group | 人教版教师用书·杠杆实验 |
| groupSize | 2-3人 | 人教版教师用书·分组建议 |
| roles[0] | 实验操作员 — 负责挂砝码、移动支点 | 教师用书 |
| roles[1] | 数据记录员 — 记录力、力臂、力矩数据 | 教师用书 |
| roles[2] | 汇报员 — 总结平衡条件并汇报 | 教师用书 |
| collaborationModel | sequential（先挂一侧砝码，再加另一侧，逐步接近平衡） | 教师用书 |
| safetyProtocols[0] | 杠杆平衡螺母先调平 | 杠杆使用规范 |
| safetyProtocols[1] | 砝码挂稳后放手，防止滑落 | 实验安全规范 |
| safetyProtocols[2] | 杠杆转动范围有限，避免大力推转 | 实验安全规范 |

**Example (Optics Reflection — 光的反射)**:

Adaptation:
| dimension | item | description | sourceRef |
|-----------|------|-------------|-----------|
| equipment | 激光笔替代光源 | 若无光学实验箱光源，可用激光笔+支架 | 初中光学实验改进 |
| equipment | 平面镜替代 | 可用任何光滑平面（如玻璃、不锈钢板）替代 | 教师用书·替代方案 |
| difficulty | 入门版 | 只验证反射角=入射角，不引入法线概念 | 课程标准·基础要求 |
| difficulty | 进阶版 | 引入法线概念，理解"三线共面、法线居中" | 课程标准·提高要求 |
| difficulty | 拓展版 | 探究镜面反射与漫反射的区别 | 课程标准·拓展要求 |
| time | 标准课时 | 1课时（45分钟）：猜想5min→设计5min→探究20min→验证10min→总结5min | 教师用书 |
| realWorld | 后视镜 | 汽车后视镜利用反射定律扩大视野 | 人教版八上§4.3 |
| realWorld | 潜望镜 | 两次90°反射实现视线转向 | 人教版八上§4.3 |
| realWorld | 光纤通信 | 全反射原理实现光信号远距离传输 | 跨学科·信息技术 |

Organization:
| field | value | sourceRef |
|-------|-------|-----------|
| mode | pair | 光学实验适合两人一组，一人操作光源一人观察 | 教师用书 |
| groupSize | 2人 | 教师用书·分组建议 |
| roles[0] | 光源操作员 — 调整入射角、移动光源 | 教师用书 |
| roles[1] | 观察记录员 — 观察反射方向、测量角度、记录数据 | 教师用书 |
| collaborationModel | pair（一人操作、一人记录，轮流交换） | 教师用书 |
| safetyProtocols[0] | 激光笔勿直射眼睛 | 激光安全规范 |
| safetyProtocols[1] | 光学元件轻拿轻放，避免触摸镜面 | 光学实验规范 |
| safetyProtocols[2] | 暗室环境注意行走安全 | 实验安全规范 |

**Example (Circuit Series — 串联电路)**:

Adaptation:
| dimension | item | description | sourceRef |
|-----------|------|-------------|-----------|
| equipment | 干电池替代稳压电源 | 若无稳压电源，可用1-2节干电池串联（1.5-3V） | 教师用书·替代方案 |
| equipment | 小灯泡替代 | 若无标准灯泡，可用LED+限流电阻替代 | 初中电学实验改进 |
| difficulty | 入门版 | 只连接基本串联电路（一电池一灯一开关），观察通断 | 课程标准·基础要求 |
| difficulty | 进阶版 | 加入电流表/电压表，测量并验证欧姆定律 | 课程标准·提高要求 |
| difficulty | 拓展版 | 探究串联电路电流处处相等、电压分配规律 | 课程标准·拓展要求 |
| time | 标准课时 | 1课时（45分钟）：连接10min→测量15min→分析10min→总结10min | 教师用书 |
| realWorld | 手电筒 | 串联电路的简单应用 | 人教版九年级§15.1 |
| realWorld | 家用照明 | 串联开关控制照明电路通断 | 人教版九年级§15.4 |
| realWorld | 节日彩灯 | 串联彩灯：一个熄灭全部熄灭（缺点），并联改进 | 人教版九年级§15.3 |

Organization:
| field | value | sourceRef |
|-------|-------|-----------|
| mode | group | 人教版教师用书·电路实验 |
| groupSize | 2-3人 | 人教版教师用书·分组建议 |
| roles[0] | 电路连接员 — 负责按电路图连接元件 | 教师用书 |
| roles[1] | 数据记录员 — 记录电流/电压读数 | 教师用书 |
| roles[2] | 安全监督员 — 检查电路后再闭合开关，防止短路 | 教师用书 |
| collaborationModel | sequential（先连接电路，检查无误后通电，依次测量各点电流/电压） | 教师用书 |
| safetyProtocols[0] | 连接电路时开关必须断开 | 电学实验规范 |
| safetyProtocols[1] | 连接完成后必须检查无短路再通电 | 电学实验规范 |
| safetyProtocols[2] | 电流表串联、电压表并联，量程选择正确 | 仪表使用规范 |

---

## 2. Knowledge Retrieval Checklist Template

Copy this template for every new/modified experiment. Fill ALL cells — empty cells = gate violation.

```markdown
### Experiment Knowledge Retrieval Checklist: <experiment_name>

| # | Question | Answer | Source | <domain>.json Coverage |
|---|----------|--------|--------|----------------------|
| Q1.A | Experimental components | <list all kind + labelZh> | <URL/book> | <components covered? / needs addition> |
| Q1.B | **Conceptual aid components (MANDATORY)** | <list all aid kind + labelZh + 4-category + derivedFrom; if no aid, declare `[]` + `_aidsNote` with textbook search evidence> | <textbook figure URL/page + chapter> | <conceptualAids covered? / list gaps> |
| Q2 | Component counts | <minCount/maxCount + rationale> | <curriculum ref> | <components.minCount/maxCount> |
| Q3 | Component connections | <port topology + rules> | <schematic ref> | <connections covered? / needs addition> |
| Q4 | Component interactions | <causal relationships> | <law source> | <interactions covered? / needs addition> |
| Q5 | Adjustable properties | <prop + range + constraint> | <textbook ref> | <parameters covered? / needs addition> |
| Q6 | Experiment objectives | <knowledge/ability/literacy> | <curriculum standard ref> | <objectives go to experiment JSON> |
| Q7 | Experiment procedure | <step-by-step flow> | <teacher's guide ref> | <procedure goes to experiment JSON> |
| Q8 | **Expected phenomena (MANDATORY)** | <list phenomena for each key state; if none, declare `[]` + `_phenomenaNote`> | <PhET/ChemCollective/BioInteractive/textbook video/real experiment URL + timestamp> | <phenomena covered? / list gaps> |
| Q9 | **Student interactions (MANDATORY)** | <list all interaction operations: drag/slider/radio/checkbox/click/toggle + affected component + scientific effect> | <PhET/ChemCollective/BioInteractive sim URL / textbook interactive demo reference> | <studentInteractions covered? / list gaps> |
| Q10 | **Experiment adaptation & organization (MANDATORY)** | <adaptation: equipment substitution, difficulty scaling, time management, real-world connections; organization: mode, group size, roles, collaboration model, safety protocols> | <teacher's guide / curriculum standard ref> | <adaptation + organization go to experiment JSON> |

Sources:
- [1] <source 1: URL / book / chapter>
- [2] <source 2: ...>

<domain>.json coverage: Complete / Needs addition (list gaps) / N/A (new domain needs new JSON)
```

---

## 3. Completed Experiment Examples

### Buoyancy (浮力) — Reference Checklist

| # | Answer Summary | Source |
|---|---------------|--------|
| Q1.A | water, cork, wood, stone, iron_block, spring_balance | 人教版八年级下册 §10.1 浮力 |
| Q1.B | **3 aids**: water_surface_line(geometric_reference ← water), gravity_arrow(vector_indicator ← cork/wood/stone/iron_block), buoyancy_arrow(vector_indicator ← cork/wood/stone/iron_block) | 人教版八年级下册 §10.1 图10.1-3 + 二力平衡分析示意图 |
| Q2 | block(1-3), water_container(1), spring_balance(1-2) | 标准浮力实验装置 |
| Q3 | spring_balance↔block(suspend), block↔water_container(immerse) | 实验装置图 |
| Q4 | fluid→block(Archimedes), block→fluid(displacement) | 阿基米德原理 |
| Q5 | density(500-11000 kg/m³), volume, fluid_density | 物理常数表 |
| Q6 | 理解浮力成因/阿基米德原理, 会测量浮力, 科学探究意识 | 课标要求 |
| Q7 | 观察→猜想→探究→验证→总结 | 教师用书实验步骤 |
| Q8 | **6 phenomena**: PH-B1(下沉0.5-2s), PH-B2(漂浮0.3-1s稳定), PH-B3(悬浮直接稳定), PH-B4(参数突变平滑过渡), PH-B5(水面上升同步), PH-B6(弹簧秤示数同步变化) | PhET Buoyancy sim + 人教版八下§10.1 |
| Q9 | **5 interactions**: SI-B1(拖动物块入水), SI-B2(滑块调密度), SI-B3(滑块调液体密度), SI-B4(单选切换材质), SI-B5(点击读取弹簧秤) | PhET Buoyancy sim |
| Q10 | **adaptation**: 弹簧秤→橡皮筋测力计, 量筒→刻度尺+规则容器; 初级只称重法, 进阶加阿基米德, 拓展探究密度关系; 1课时分配; 轮船/潜艇/热气球 · **organization**: 小组3-4人, 角色:操作员/记录员/安全员/汇报员, 并行探究 | 人教版教师用书·浮力 |

### Optics Reflection (光的反射) — Reference Checklist

| # | Answer Summary | Source |
|---|---------------|--------|
| Q1.A | light_source, mirror | 人教版八年级上册 §4.2 光的反射 |
| Q1.B | **3 aids**: normal_line(geometric_reference ← mirror), incidence_angle_arc(annotation ← light_source+mirror), reflection_angle_arc(annotation ← mirror) | 人教版八年级上册 §4.2 图4.2-3（过入射点垂直于镜面的虚线 + 入射/反射角标注） |
| Q2 | light_source(1-3), mirror(1-2) | 标准光学实验装置 |
| Q3 | light_source→mirror(energy_flow) | 光线传播示意图 |
| Q4 | light_source→mirror(反射定律) | Wikipedia Specular reflection |
| Q5 | incidenceAngle(0-90°) | 人教版八年级上册 |
| Q6 | 理解反射定律, 会画反射光路图, 科学思维 | 课标要求 |
| Q7 | 猜想→设计→探究→验证→总结 | 教师用书实验步骤 |
| Q8 | **3 phenomena**: PH-R1(反射即时无延迟), PH-R2(角度同步变化), PH-R3(零度角法线重合) | PhET Bending Light sim + 人教版八上§4.2 |
| Q9 | **3 interactions**: SI-R1(滑块调入射角), SI-R2(拖动光源位置), SI-R3(单选切换镜面类型) | PhET Bending Light sim |
| Q10 | **adaptation**: 激光笔→光源, 平面镜→光滑平面替代; 初级只验证反射角=入射角, 进阶引入法线, 拓展区分镜面/漫反射; 1课时分配; 后视镜/潜望镜/光纤 · **organization**: 两人一组, 角色:光源操作员/观察记录员, 轮流交换, 激光勿直射眼 | 教师用书 |

### Lever (杠杆) — Reference Checklist

| # | Answer Summary | Source |
|---|---------------|--------|
| Q1.A | lever_beam, fulcrum, weight | 人教版八年级下册 §12.1 杠杆 |
| Q1.B | **5 aids**: force_arrow_F1(vector_indicator ← weight+lever_beam), force_arrow_F2(vector_indicator ← weight+lever_beam), arm_dashed_L1(annotation ← fulcrum+weight), arm_dashed_L2(annotation ← fulcrum+weight), fulcrum_marker(annotation ← fulcrum) | 人教版八年级下册 §12.1 图12.1-3（动力/阻力与动力臂/阻力臂示意图） |
| Q2 | lever_beam(1), fulcrum(1), weight(1-6) | 标准杠杆实验装置 |
| Q3 | fulcrum→beam(support), weight→beam(hang at position) | 杠杆示意图 |
| Q4 | weight→beam(gravity torque), beam→balance(lever principle) | 杠杆平衡条件 |
| Q5 | mass(0.05-5kg), position(0-1 ratio), beam_length(0.5-2m) | 教材示例参数 |
| Q6 | 理解杠杆平衡条件, 会探究平衡条件, 体会科学思维 | 课标要求 |
| Q7 | 认识→猜想→探究→验证→总结 | 教师用书实验步骤 |
| Q8 | **5 phenomena**: PH-L1(倾斜与力矩成比例≥5°), PH-L2(水平平衡), PH-L3(砝码变化平滑过渡0.3-1s), PH-L4(力臂虚线力箭头立即显示), PH-L5(力矩值可见) | PhET Balancing Act sim + 人教版八下§12.1 |
| Q9 | **4 interactions**: SI-L1(拖动砝码到杠杆), SI-L2(滑块调砝码质量), SI-L3(拖动支点位置), SI-L4(切换力/力臂显示) | PhET Balancing Act sim |
| Q10 | **adaptation**: 刻度尺→杠杆, 硬币→砝码; 初级只等臂天平式, 进阶不等臂力矩, 拓展杠杆分类生活应用; 1课时分配; 剪刀/钓鱼竿/天平 · **organization**: 小组2-3人, 角色:操作员/记录员/汇报员, 顺序探究(先挂一侧再加另一侧) | 教师用书 |

### Circuit Series (串联电路) — Reference Checklist

| # | Answer Summary | Source |
|---|---------------|--------|
| Q1.A | battery, wire, bulb, resistor, switch | 人教版九年级§15.3 串联和并联 |
| Q1.B | **0 aids · explicit exit declaration** — `conceptualAids: []` + `_aidsNote`：(1) 电流方向在人教版九年级是符号约定未作独立 aid 画出；(2) 初中不引入电场/磁场可视化；(3) 串联拓扑不需额外几何参考线。若后续升级需重走 Q1.B | 人教版九年级 §15.3 |
| Q2 | battery(1-2), wire(3-10), bulb(1-3), switch(1-2) | 串联电路实验装置 |
| Q3 | battery+→wire→bulb→bulb→switch→battery- (series topology) | 电路图 |
| Q4 | battery→current(V=IR), current→bulb(P=I²R) | 欧姆定律, 焦耳定律 |
| Q5 | voltage(1-12V), resistance(1-100Ω), power_rating(1-60W) | 教材电路参数 |
| Q6 | 理解串联电路特点, 会连接串联电路, 安全用电意识 | 课标要求 |
| Q7 | 连接→测量→分析→比较→总结 | 教师用书实验步骤 |
| Q8 | **4 phenomena**: PH-C1(开关闭合灯泡0.1-0.3s亮起), PH-C2(断开0.1-0.3s熄灭), PH-C3(电阻变化灯泡渐变0.1-0.3s), PH-C4(灯泡烧毁即时变暗) | PhET Circuit Construction Kit sim |
| Q9 | **5 interactions**: SI-C1(点击通断开关), SI-C2(拖动电池), SI-C3(滑块调电压), SI-C4(滑块调电阻), SI-C5(拖动电表) | PhET Circuit Construction Kit sim |
| Q10 | **adaptation**: 干电池→稳压电源, 小灯泡→LED+限流电阻; 初级只连基本串联, 进阶加电表验证欧姆定律, 拓展探究电流/电压分配; 1课时分配; 手电筒/照明/节日彩灯 · **organization**: 小组2-3人, 角色:连接员/记录员/安全员, 先连电路检查后通电 | 教师用书 |

---

## 4. Search Strategy by Domain

| Domain | Primary Search | Secondary Search | Chinese Resources |
|--------|---------------|-----------------|-------------------|
| Mechanics (力学) | HyperPhysics, Khan Academy | Wikipedia "Classical mechanics" | 人教版八年级, 物理课本吧 |
| Electromagnetism (电磁学) | PhET Simulations, HyperPhysics | All About Circuits | 人教版九年级, 电路城 |
| Optics (光学) | Khan Academy Optics, HyperPhysics | Wikipedia "Optics" | 人教版八年级, 光学实验 |
| Thermodynamics (热学) | HyperPhysics, Khan Academy | Wikipedia "Thermodynamics" | 人教版九年级, 热学实验 |
| Chemistry (化学) | ChemCollective, PhET Chemistry | Wikipedia "Chemistry experiments", RSC Learn Chemistry | 人教版九年级, 化学实验 |
| Biology (生物) | BioInteractive (HHMI), PhET Biology | Wikipedia "Biology experiments", NCBI | 人教版七/八年级, 生物实验 |
| Earth Science (地球科学) | PhET Earth Science, NOAA | Wikipedia "Earth science" | 人教版地理, 地球科学 |
| Astronomy (天文) | PhET Astronomy, NASA Wavelength | Wikipedia "Astronomy" | 人教版地理, 天文科普 |

### General Search Workflow (applies to ALL disciplines)
1. Start with English Wikipedia for accurate scientific formulas and relationships
2. Cross-reference with discipline-specific reference sites (HyperPhysics for physics, ChemGuide for chemistry, BioGuide for biology)
3. Search Chinese curriculum standard for pedagogical objectives and grade-appropriate parameters
4. Check Khan Academy / PhET / ChemCollective / BioInteractive for interactive demo reference
5. Record ALL sources in the checklist

---

## 5. Common Pitfalls (Lessons from Past ExGPLab Experiments)

| Pitfall | What Happened | How to Avoid |
|---------|--------------|-------------|
| God System | Buoyancy was initially designed as 1 system handling everything | Apply three-axis test from §3; always split by physics responsibility |
| Missing Reflection Law | Optics experiment was discussed without incorporating reflection law | Answer Q4 with explicit formula references; every interaction must cite a law |
| Hardcoded Ranges | Component properties had arbitrary min/max values | Answer Q5 with textbook-sourced parameter ranges |
| Objectives Not in JSON | Experiment objectives only in analysis.md, lost after next /wf | Q6/Q7 MUST go to experiment JSON files, NOT workflow output docs |
| No Curriculum Reference | Objectives invented without checking curriculum standards | Q6 MUST cite 国家课程标准 or 教师用书 |
| Procedure-Objective Mismatch | Procedure steps didn't serve stated objectives | Each procedure step must reference which objective it serves |
| Missing Component in physics.json | New component used in experiment but not registered in domain knowledge | Q1-Q5 answers must check physics.json coverage BEFORE architecture design |
| Reverse Dependency Count | 8→0 reverse deps after removing ComponentMeta | Check architecture-principles.md §4 anti-patterns before finalizing design |
| Derived Treated as Intrinsic | Buoyancy `averageDensity = mass/volume` treated as independent field; adjusting volume changed density, causing "object grows then sinks" bug | Classify every Q5 parameter as Intrinsic (material constant or independently adjustable) vs Derived (computed from Intrinsic); Derived values must NOT be stored as Component fields — compute them on read. Follow §3.5 Intrinsic vs Derived Parameter Classification in architecture-principles.md |

---

## 6. Two-Location Data Rule (Critical)

| Data Type | Location | Why | Risk if Wrong |
|-----------|----------|-----|--------------|
| Q1-Q5 answers | `assets/knowledge/<domain>.json` | Cross-experiment reuse;不会被 /wf 覆盖 | Data lost on next workflow run |
| Q6-Q7 answers | `assets/experiments/<name>.json` | Per-experiment customization;不会被 /wf 覆盖 | Data lost on next workflow run |
| Q8 answers (phenomena) | `assets/knowledge/<domain>.json` → phenomena[] | Domain-level phenomena shared across experiments;不会被 /wf 覆盖 | Behavior/visual/timing errors go undetected |
| Q9 answers (studentInteractions) | `assets/knowledge/<domain>.json` → studentInteractions[] | Domain-level interaction patterns shared across experiments;不会被 /wf 覆盖 | Interaction design lost; students cannot effectively explore |
| Q10 answers (adaptation + organization) | `assets/experiments/<name>.json` → adaptation + organization | Per-experiment customization;不会被 /wf 覆盖 | Experiment cannot adapt to classroom contexts |
| Design evidence | `output/analysis.md`, `output/architecture.md` | Traceability only;会被 /wf 覆盖 | No lasting damage, just lost trail |

**Rule**: If it's data, put it in JSON. If it's design reasoning, put it in output/. Never the reverse.

---

## 7. Integration with architecture-principles.md

| §4.6 Gate Rule | This Skill Provides |
|----------------|-------------------|
| "Must answer Q1-Q7" | Detailed answering methodology for each question |
| "Must answer Q8 (phenomena)" | Phenomena Table methodology: 4-step SOP, search strategy (PhET/textbook/video), data mapping to physics.json phenomena[] |
| "Must answer Q9 (student interactions)" | Interaction Table methodology: 4-step SOP, search strategy (PhET/interactive demos), data mapping to physics.json studentInteractions[] |
| "Must answer Q10 (adaptation & organization)" | Adaptation + Organization Tables methodology: search strategy (teacher's guide/curriculum standards), data mapping to experiment JSON adaptation + organization fields |
| "Must have reliable sources" | Search strategy by domain + resource list |
| "Must have Experiment Knowledge Retrieval Checklist" | Filled template + 4 completed examples (now with Q8+Q9+Q10) |
| "Must align with <domain>.json" | Explicit data mapping from each Q to JSON fields |
| "Objectives/procedure must be in experiment JSON" | JSON schema examples for objectives and procedure |
| "Phenomena must be in <domain>.json phenomena[]" | Phenomena data mapping schema + 4 domain examples |
| "Student interactions must be in <domain>.json studentInteractions[]" | Student interaction data mapping schema + 4 domain examples |
| "Adaptation/organization must be in experiment JSON" | Adaptation + organization data mapping schema + 4 domain examples |
| "Must not trigger anti-patterns" | Pitfalls table with real EGPLab examples |

---

## 8. Experiment Design Document (EDD) Template（MANDATORY 输出）

> **类比 GDD（Game Design Document）**：每个实验必须输出一份完整的实验设计文档，作为 ARCHITECT → CODE → TEST 阶段的唯一依据。这份文档是"策划需求文档"，不是"架构设计文档"。

### 8.1 EDD 在工作流中的位置

```
ANALYSE 阶段 ──→ 填写 Q1-Q10 Checklist → 整合为 EDD 文档
                                            ↓
ARCHITECT 阶段 ──→ 架构设计 → C27-C32 对照 EDD 逐条勾选
                                            ↓
CODE 阶段 ──────→ 代码实现 → D21-D27 对照 EDD 逐条验证
                                            ↓
TEST 阶段 ──────→ 每个 CRITICAL 现象 → D24 对应测试通过
```

### 8.2 EDD 与 Experiment Knowledge Retrieval Checklist 的关系

| 对比项 | Checklist (§2) | EDD (本节) |
|--------|----------------|-----------|
| 产出时机 | ANALYSE 阶段 | ANALYSE 阶段（由 Checklist 整合而来） |
| 文档性质 | 10 个问题的碎片答案 | 结构化的完整设计文档 |
| 消费方式 | Agent 自行参考 | §6 C27-C32 / §7 D21-D27 逐条勾选 |
| 存储位置 | `output/analysis.md` 的一部分 | `output/analysis.md` 的一部分 + JSON 持久化 |
| 类比 | GDD 的调研笔记 | GDD 正文 |

**核心原则**：Checklist 是 EDD 的前置输入，EDD 是 Checklist 的结构化整合。填完 Checklist ≠ 完成 EDD；必须将碎片答案整合为可被 ARCHITECT/CODE 阶段逐条勾选的完整文档。

### 8.3 EDD 文档模板

每个新增/修改实验必须输出以下 8 节文档：

#### §1 元件清单（Q1.A + Q1.B）

**§1.1 实物元件**（instrument + consumable + apparatus + environment）

| kind | labelZh | type | minCount | maxCount | sourceRef |
|------|---------|------|----------|----------|----------|
| block | 物块 | instrument | 1 | 3 | 人教版教材 §10.1 |
| fluid | 液体 | environment | 1 | 1 | 人教版教材 §10.1 |
| container | 容器 | apparatus | 1 | 1 | 人教版教材 §10.1 |

> ⚠️ 此表是 §6 C27/C28 和 §7 D21/D22 的强制勾选依据。
> Canvas 渲染的实体种类 MUST 全在此表中，且数量在 [minCount, maxCount] 内。
> **多一个浮体 = 违反 C27/D21**（实体种类超出 EDD 声明）。

**§1.2 辅助概念元件**（aid）

| kind | labelZh | category | derivedFrom | sourceRef |
|------|---------|----------|-------------|----------|
| normal_line | 法线 | geometric_reference | ["mirror"] | 人教版教材 §4.2 图4.2-3 |
| force_arrow | 力的箭头 | vector_indicator | ["block"] | 人教版教材 §10.1 图10.1-2 |

> ⚠️ 此表是 §6 C21-C23 和 §7 D17-D18 的强制勾选依据。

#### §2 元件关联与交互（Q3 + Q4）

| from | to | relation | formula | sourceRef |
|------|----|----------|---------|----------|
| fluid | block | buoyancy force | Fb = ρ_fluid × V_submerged × g | Archimedes principle |
| gravity | block | gravity force | Fg = m × g = ρ_block × V × g | Newton's law of gravitation |

#### §3 可调属性 + 参数联动声明（Q5）

| param | component | min | max | default | unit |联动量 |联动公式 | sourceRef |
|-------|-----------|-----|-----|---------|------|-------|---------|----------|
| density | block | 500 | 11000 | 2000 | kg/m³ | mass | mass = density × volume | 物理常数表 |
| volume | block | 0.0001 | 0.01 | 0.001 | m³ | mass | mass = density × volume | 物理常数表 |

> ⚠️ 此表是 §6 C30 和 §7 D23 的强制勾选依据。
> **参数变化未联动守恒量 = 违反 C30/D23**。
> **物体变大导致下沉 = 典型的 C30/D23 违反**（volume 变化未联动 mass，导致密度隐式变化）。
> 当某个物理量在实验中被视为"守恒"（如密度不变），则其关联量必须联动：
> - 密度不变 → 体积变化时质量必须联动（mass = density × volume）
> - 质量不变 → 体积变化时密度必须联动（density = mass / volume）

#### §4 实验目标与流程（Q6 + Q7）

- **知识目标**：<列出知识目标>
- **能力目标**：<列出能力目标>
- **素养目标**：<列出素养目标>
- **实验流程**：
  1. Step 1：<描述> → 对应 objective: <ID>
  2. Step 2：<描述> → 对应 objective: <ID>
  3. ...

> ⚠️ 此表是 §7 D26 的强制勾选依据。

#### §5 预期现象声明（Q8 · 必答）

| id | name | trigger | expectBehaviorZh | expectVisualZh | expectTiming | severity | testableCriterion |
|----|------|--------|-----------------|----------------|-------------|----------|-------------------|
| PH-B1 | 物体下沉 | ρ_block > ρ_fluid | 物块下沉至触底 | 平滑下沉，无瞬移 | 0.5-2s | CRITICAL | block.bottom ≥ container.bottom |
| PH-B2 | 物体上浮 | ρ_block < ρ_fluid | 物块上浮至水面 | 平稳漂浮，无抖动 | 0.5-2s | CRITICAL | block.top ≤ fluid.surface |

> ⚠️ 此表是 §6 C31 和 §7 D24 的强制勾选依据。
> 缺 `expectTiming` 的 CRITICAL 现象声明 = 不完整。
> 缺 `testableCriterion` 的 CRITICAL 现象声明 = 不完整。

#### §6 学生交互操作（Q9 · 必答）

| id | labelZh | interactionType | affectedComponent | physicalEffectZh | sourceRef |
|----|---------|----------------|-------------------|-----------------|----------|
| SI-B1 | 拖动物块入水 | drag | block | 改变物块位置，触发浮力计算 | PhET Buoyancy sim |
| SI-B2 | 调节物块密度 | slider | block.density | 密度变化联动质量，改变浮沉状态 | 人教版教材 §10.1 |

> ⚠️ 此表是 §6 C32 和 §7 D25 的强制勾选依据。
> interactionType 必须对应到正确的 UI 控件：drag→拖动, slider→滑块, toggle→开关, click→离散动作。

#### §7 实验改造与组织（Q10 · 必答）

- **器材替代**：<描述替代方案>
- **难度分级**：<描述分级策略>
- **课时分配**：<描述课时安排>
- **小组规模**：<描述>
- **角色分工**：<描述>
- **安全规程**：<描述>

> ⚠️ 此表是 §7 D27 的强制勾选依据。

#### §8 资料来源汇总

- [1] 人教版教材 §10.1 浮力
- [2] PhET Buoyancy Simulation (https://phet.colorado.edu/...)
- [3] Archimedes principle - HyperPhysics
- ...

#### §9 Reference Simulation Review（参考业界实现审查 · 必答）

> **Why this section exists**: Q1-Q10 answer "what the experiment IS and how students interact with it", but they do NOT answer **whether the experiment design is grounded in proven, real-world implementations**. Without this review, implementers risk building an experiment from scratch that reinvents the wheel — or worse, repeats known mistakes that industry reference projects have already solved. This section bridges EGPLab's design to the broader ecosystem of educational simulation best practices.

**每个新增/修改实验必须逐一回答以下 6 项（不可跳过，不可留空）**：

##### §9.1 参考项目（Reference Projects）

列出本次实验设计所参考的业界教育仿真项目或开源系统（至少 1 个），并说明每个参考项目的具体实验/功能页面。

| 参考项目 | URL / 来源 | 参考的具体实验/功能 | 参考原因 |
|---------|------------|-------------------|---------|
| <项目1> | <URL> | <具体实验名/页面> | <为什么要参考它> |
| <项目2> | <URL> | <具体实验名/页面> | <为什么要参考它> |

> ⚠️ 参考项目必须来自 §4.6 的搜索策略列出的权威来源（PhET / OSP / CircuitJS / NetLogo / GeoGebra / Concord / HyperPhysics / 教材配套仿真等）。个人博客或非权威来源不可作为唯一参考。

##### §9.2 对应知识点（Corresponding Knowledge Points）

列出参考项目所对应的课标/教材知识点，并说明 EGPLab 实验如何映射到这些知识点。

| 参考项目 | 对应知识点（课标/教材引用） | EGPLab 映射方式 |
|---------|---------------------------|----------------|
| <项目1> | <课标条目 / 教材章节> | <如何映射> |
| <项目2> | <课标条目 / 教材章节> | <如何映射> |

> ⚠️ 知识点引用必须使用通用表述（如"《义务教育课程标准》"而非"《义务教育物理课程标准》"；"人教版教材"而非"人教版物理课本"），遵循 experiment-design skill 跨学科通用化原则。

##### §9.3 可借鉴现象（Borrowable Phenomena）

列出从参考项目中可以借鉴的可观察现象，并说明这些现象如何映射到 Q8 预期现象。

| 参考项目 | 可借鉴现象 | 映射到 Q8 现象 ID | 说明 |
|---------|-----------|-----------------|------|
| <项目1> | <现象描述> | <PH-XX-N> | <为什么可以借鉴> |
| <项目2> | <现象描述> | <PH-XX-N> | <为什么可以借鉴> |

> ⚠️ 可借鉴现象必须有具体来源（参考项目的截图/视频时间戳/交互演示 URL）。"凭感觉觉得应该有这个现象"不可接受。

##### §9.4 不可照搬之处（Non-Copy Boundary）

列出参考项目中**不可直接照搬**到 EGPLab 的内容，并说明原因。

| 参考项目 | 不可照搬内容 | 原因分类 | 详细说明 |
|---------|------------|---------|---------|
| <项目1> | <内容> | 许可证 / 技术栈 / 教学目标 / 复杂度 | <为什么不能照搬> |
| <项目2> | <内容> | 许可证 / 技术栈 / 教学目标 / 复杂度 | <为什么不能照搬> |

> **原因分类说明**：
> - **许可证**：参考项目使用的开源许可证不允许直接复用代码
> - **技术栈**：参考项目使用的技术栈（如 Java/Flash/Web）与 EGPLab（Flutter/Dart/ECS）不兼容
> - **教学目标**：参考项目的教学目标与 EGPLab 目标受众（初高中学生）不完全一致
> - **复杂度**：参考项目的实现过于复杂，超出初高中教学需求

##### §9.5 EGPLab 实现取舍（EGPLab Implementation Trade-offs）

基于以上分析，说明 EGPLab 最终选择何种 solver / 架构方案来实现该实验，以及取舍理由。

| 决策点 | 选项 | 最终选择 | 理由 |
|-------|------|---------|------|
| Solver 选择 | <选项A> / <选项B> / ... | <选择> | <为什么选这个> |
| 交互模型 | <选项A> / <选项B> / ... | <选择> | <为什么选这个> |
| Canvas 绘制策略 | <选项A> / <选项B> / ... | <选择> | <为什么选这个> |
| ... | ... | ... | ... |

> ⚠️ 取舍必须基于 §9.1-§9.4 的分析证据，而非主观偏好。

##### §9.6 现象验收用例（Phenomenon Acceptance Test Cases）

基于 §9.3 的可借鉴现象，列出 EGPLab 实现后必须通过的现象验收用例。这些用例对应 §5 预期现象中的 CRITICAL 现象。

| 验收用例 ID | 对应 §5 现象 ID | 验收步骤 | 预期结果 | 参考来源 |
|------------|----------------|---------|---------|---------|
| AT-XX-1 | PH-XX-N | <步骤> | <结果> | <参考项目的现象证据> |
| AT-XX-2 | PH-XX-N | <步骤> | <结果> | <参考项目的现象证据> |

> ⚠️ 现象验收用例必须有对应的 §5 CRITICAL 现象 ID，且预期结果必须可客观验证（非主观判断）。

### 8.4 EDD 输出检查项（ANALYSE 阶段自检）

在 ANALYSE 阶段输出 EDD 后，必须逐条确认以下检查项。**任一 FAIL = 阻塞进入 ARCHITECT 阶段**。

| # | Check | 对应 §6/§7 |
|---|-------|-----------|
| EDD-01 | §1.1 实物元件表已填写，且 kind 列无遗漏（Canvas 渲染的每种实体都在表中） | C27/D21 |
| EDD-02 | §1.1 minCount/maxCount 已填写，且数量约束合理 | C28/D22 |
| EDD-03 | §1.2 辅助概念元件表已填写（即便为空也须声明"无辅助概念"） | C21-C23/D17-D18 |
| EDD-04 | §2 元件关联与交互表已填写，formula 列无空白 | C29 |
| EDD-05 | §3 参数联动声明表已填写，所有"联动量"和"联动公式"无空白 | C30/D23 |
| EDD-06 | §4 实验目标与流程已填写，每个 step 有对应 objective | D26 |
| EDD-07 | §5 每个 CRITICAL 现象有 testableCriterion 和 expectTiming | C31/D24 |
| EDD-08 | §6 每个交互的 interactionType 对应到正确的 UI 控件 | C32/D25 |
| EDD-09 | §7 改造与组织已填写（即便"无需改造"也须声明） | D27 |
| EDD-10 | §8 资料来源至少 2 个可靠来源 | — |
