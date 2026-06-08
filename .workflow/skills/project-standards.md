---
name: project-standards
version: 1.0.0
type: standards
domains: [standards, conventions, project]
dependencies: []
load_level: project
max_tokens: 1200
triggers:
  keywords: [standard, convention, style, lint, format, naming, structure]
  roles: [analyst, architect, developer, reviewer]
description: "Auto-discovered project conventions, coding standards, and toolchain configuration"
auto_discovered: true
discovery_signals: 1
discovery_method: rule-scan-only
---

# Skill: project-standards

> **Version**: 1.0.0
> **Description**: Auto-discovered project conventions, coding standards, and toolchain configuration
> **Domains**: standards, conventions, project
> **Auto-discovered**: ✅ (1 signals, method: rule-scan only)

---

<!-- LLM_SKIPPED: rule-only fallback, no LLM refinement -->

## 一级设计原则

1. **配置为单一真相源** — 尺寸/方向/颜色禁止硬编码，统一从 YAML/JSON 读
2. **计算单一化出口** — 同一公式只在一处实现（如 TopoComponent.portA/B）
3. **数据驱动渲染** — 渲染层只画不计算，布局层产出所有坐标
4. **原则可执行化** — 设计原则必须有 `assert(validate())`
5. **可调试性一等需求** — 端口用红点标记，截图 > 3 次就该加标记

## 坐标语义

- **PositionComponent.x/y 是中心坐标 (CENTER)**，不是 topLeft
- 所有消费方必须先转为 topLeft：`Offset(cx - w/2, cy - h/2)`
- PhysicsDraw / fromProvider / _portWorldPosition 三处统一转换

## 尺寸来源

- **VisualComponent 是唯一尺寸来源**（来自 YAML 配置）
- PhysicsDraw 使用比例坐标 (`w * 0.4`)，不硬编码 50/40
- 端口偏移使用 `h/2` 等比例值，不硬编码 20/25

## 端口计算

- **TopoComponent.portA/B 是端口计算的唯一实现**
- 禁止在其他模块重复实现端口计算（已删除 ECS 层的重复代码）
- 方向旋转逻辑在 TopoComponent 基类中统一处理

## 布局与渲染

- **布局层是几何坐标的唯一产出方** — 渲染层只消费不计算
- 布局层直接注入 `ConnectionLinesResource`（坐标），不传字符串连接声明
- componentProps 机制: JSON 配置 props 透传给布局层，无需手动传参

## 质量门禁

- **5原则 validate() 在 debug 模式下强制执行**
- 5原则: 点对点 / 无重叠 / 单一方向 / 无多余折弯 / 无悬空端口
- `CircuitAutoLayouter.layout()` 返回前自动 assert

## 验证先行原则（Verification-First）

**修改 validate 时序规则**：每次修改路由/布局逻辑时，必须先让新逻辑面对原始验证规则：

1. **改路由，不改验证** — 先让新逻辑产生的新输出暴露在旧验证下
2. **跑测试** — `validate()` 在 debug 模式自动 assert，哪些场景通过、哪些失败一目了然
3. **分析失败场景** — 区分"合法新需求触发误报" vs "新逻辑确实有问题"
4. **收窄范围优先放宽** — 能通过缩小新逻辑适用范围消除失败，就不要改验证规则
5. **最后才改验证** — 只有在不可缩减的合法场景确实需要时，才改 validate()，并记录原因+受益场景

> 反面案例（2026-06-08）：管道路由引入 3 段线时，**同步放宽** validateBendCount()（2→3），
> 导致验证失灵，未能在串联电路中检测到多余转折。正确流程：先让 3 段线命中旧验证 → assert 报错 →
> 分析发现只有电池源端口需要清障（其他场景不需要3段）→ 收窄后用 2 段路由自然通过验证 →
> 验证规则无需修改。

## 调试工具

- 红色圆点标记所有元件端口位置 (`_CircuitComponentPainter`)
- 横放: 红点在左右中 / 竖放: 红点在上下中
- 调试流程: 先验证数据层（红点 + 5原则），再改渲染层

## 目录结构
- Top-level directories: android, assets, docs, ios, lib, linux, macos, test, tools, web, windows _(from directory-scan)


## Evolution History

| Version | Date | Change |
|---------|------|--------|
| v1.0.0 | 2026-06-08 | Auto-discovered from project config files |