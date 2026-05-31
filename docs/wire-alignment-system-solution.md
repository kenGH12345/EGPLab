# 电路连线对齐系统性方案

> 从近期修复迭代中提炼，抽象为可复用的设计原则与工程规范。

## 1. 问题谱系

近几轮迭代解决了三类连线渲染缺陷，它们共享同一条渲染管线但根因各不相同：

| # | 表象 | 根因层级 | 定位 | 修复 |
|---|------|---------|------|------|
| P1 | 组件位置不在矩形边上 | 布局层 | `CircuitLayoutStrategy._placeRectangle` | 电池锚点左竖边中点，其余上下边等间距 |
| P2 | 导线两端微偏（斜线、台阶） | 端口-坐标映射层 | `ConnectionSystem._portWorldPosition` | 竖直电池端口中心化 `(x+20, y)` / `(x+20, y+48)` |
| P3 | 左侧上下两个多余折角 | 正交布线层 | `buildOrthogonalWirePath` | Z 形 (H-V-H) → L 形单折角贴边 |

三类问题从"组件在哪"到"端口在组件哪"再到"线怎么走"，逐层递进。单独修任何一层都不够——必须三层协同。

## 2. 渲染管线全景

```
AssemblySpec (JSON)                    ← 实验数据源
  │
  ▼
CircuitLayoutStrategy._placeRectangle  ← P1: 组件锚点 (x,y) 是 topLeft
  │  产出: Map<id, ComponentAnchor>
  ▼
ECS World (PositionComponent)          ← 锚点写入 ECS
  │
  ▼
ConnectionSystem._portWorldPosition    ← P2: 端口世界坐标 = topLeft + offset
  │  产出: ConnectionLinesResource {(x1,y1,x2,y2)...}
  │  含: _snapToAlignment (6px 阈值共线修正)
  ▼
CircuitRenderSnapshot.fromProvider     ← P3: 正交布线
  │  调用: buildOrthogonalWirePath(start, end) → List<Offset>
  │  产出: WireSegment (points 列表)
  ▼
_ConnectionPainter                     ← 最终绘制
  │  调用: PhysicsDraw.drawWire
  ▼
Canvas
```

**关键不变量**：每一层只消费上一层的输出，不回溯修改。布局定锚点 → 端口映射定引线 → 布线定拐点 → 画线。

## 3. 系统性解决方案：三层协同模型

### 3.1 布局层 — 矩形闭合回路拓扑

**原则**：组件锚点必须落在矩形边上，不能悬空。

**实现** (`CircuitLayoutStrategy._placeRectangle`)：
- 电池 → 左竖边中点 `(x=80, y=topY+loopHeight/2)`
- 前 N/2 个 → 上边 `(x=leftX+(i+1)*cellGap, y=topY)`
- 后 N/2 个 → 下边 `(x=rightX-j*cellGap, y=bottomY)`（右→左排列，闭合右竖边）
- 右竖边无组件时由导线自动闭合

**不变量**：
1. `_walkCycle` 验证度数 ≡ 2（简单环路必要条件）
2. `rightX = leftX + topCount * cellGap` → 右竖边 x 坐标精确对齐

**风险**：非简单环路（并联支路）走 `_scatter` 回退，不保证矩形。

### 3.2 端口-坐标映射层 — 精确对齐 + 自动共线修正

**原则**：端口世界坐标必须与渲染框几何严格一致，残留微差由 snap 修正。

**3.2.1 端口偏移表** (`_portWorldPosition`)：

| 组件朝向 | 正端口 (positive/a/anode) | 负端口 (negative/b/cathode) |
|---------|--------------------------|----------------------------|
| 水平 (默认) | `(x, y+20)` 左边中点 | `(x+50, y+20)` 右边中点 |
| 竖直电池 | `(x+20, y)` 顶中 | `(x+20, y+48)` 底中 |

其中 `x, y` 是 `PositionComponent` 的 topLeft，50×40 是水平组件框，40×50 是竖直电池框。

**3.2.2 共线修正** (`_snapToAlignment`, 阈值 6px)：

```
if dx ≤ 6 && dy > 6  →  两端 x 取均值，强制竖直导线
if dy ≤ 6 && dx > 6  →  两端 y 取均值，强制水平导线
if dx ≤ 6 && dy ≤ 6  →  两端取均值，退化为点
else                  →  留给正交布线器
```

**为什么需要**：布局算出的锚点在数学上共线，但端口偏移后（如竖直电池 `x+20` vs 水平组件 `y+20`）会产生微差。snap 确保视觉上 100% 笔直。

### 3.3 正交布线层 — 方向无关 L 形单折角

**原则**：折角数最小化；拐点必须贴边（矩形角点），不能悬空在中段。

**算法** (`buildOrthogonalWirePath`)：

```
输入: start, end (Offset)
if 同行或同列 → 直线 [start, end]
else:
  left  = min(start.dx, end.dx) 对应的端点
  right = 另一端点
  拐点 = (left.dx, right.dy)    ← 最左列 × 目标行 = 矩形角点
  输出: [start, 拐点, end]
```

**方向无关性证明**：
- `left` 由 `dx` 大小决定，与 start/end 参数顺序无关
- `拐点 (left.dx, right.dy)` 在正反调用下相同
- 这解决了一个关键问题：`connections` 是双向插入 + visited 去重，端点顺序不确定

**对比旧方案**：

| 方案 | 拐点数 | 拐点位置 | 方向有关? | 视觉效果 |
|------|--------|---------|----------|---------|
| 旧 Z 形 (H-V-H) | 2 | midX = (start+end)/2 | 否 | 电池右侧台阶 |
| 新 L 形 | 1 | left.dx, right.dy | 否 | 贴边矩形角 |

**几何直觉**：在矩形回路中，电池在左竖边，邻居在上下边。`left.dx` 恰好是左竖边的 x，`right.dy` 恰好是上/下边的 y → 拐点落在矩形角，竖直段贴左竖边，水平段贴上/下边。

## 4. 测试策略

| 层级 | 测试文件 | 覆盖 |
|------|---------|------|
| 布局 | `circuit_auto_layout_test.dart` | 矩形四边共线、右竖边 x 一致 |
| 端口映射 | (集成在 layout 测试中) | 竖直电池端口位置 |
| 布线 | `circuit_wire_path_test.dart` | 3 项：L 形单折角、方向无关、共线直线 |

**关键测试断言**：
1. `points.length == 3` — L 形恰好 3 个点
2. 每段 `dx==0 || dy==0` — 正交约束
3. `forward[1] == reverse[1]` — 方向无关
4. 右边组件 x 坐标一致 — 矩形闭合

## 5. 可复用设计模式

### 模式 A：三层分离 (Layout → Port → Route)

适用场景：任何需要"节点在网格上 + 连线沿网格走"的图渲染（电路图、流程图、管线图）。

```
Layout 层  → 网格锚点（节点在哪）
Port 层    → 端口偏移（连接点在节点的哪）+ snap 修正
Route 层   → 正交布线（线怎么拐弯到目标）
```

每一层可独立测试、独立替换（如 Route 层换成 A* 避障布线）。

### 模式 B：方向无关拐点

适用场景：连接关系双向存储（邻接表），端点顺序不确定。

```
拐点 = (min(left.dx, right.dx), max(left.dy, right.dy))
     或任何基于几何排序而非参数顺序的公式
```

不依赖 "谁是 start 谁是 end"，消除半数线拐错方向的风险。

### 模式 C：snap 修正 + 正交布线的分工

```
snap 修正:  处理 ≤6px 微差，保证视觉笔直
正交布线:   处理 >6px 真正的转折，决定拐弯策略
```

snap 不可能消除大偏差，正交布线不应该处理微差。两者互补，不能互相替代。

## 6. 扩展路线

| 扩展方向 | 当前方案 | 升级路径 |
|---------|---------|---------|
| 多回路（并联支路） | 回退 scatter | 引入虚拟节点 + 多矩形拼接 |
| 避障布线 | 无避障 | 替换 Route 层为 A*/Lee 算法 |
| 任意角度 | 仅正交 | Route 层增加 45°/斜线支持 |
| 端口拖拽 | 固定偏移 | Port 层改为动态偏移 + 实时 snap |
| 跨域复用 | circuit 专属 | `buildOrthogonalWirePath` 提升到 `core/canvas/physics_draw.dart` |

## 7. 反模式警醒

| # | 反模式 | 后果 | 正确做法 |
|---|--------|------|---------|
| 1 | 在布线层修布局问题 | 布线逻辑膨胀、硬编码坐标 | 回布局层修锚点 |
| 2 | 在端口映射层做布线 | 端口偏移不再与框几何对齐 | 端口只做偏移+snap，布线交给 Route |
| 3 | 依赖参数顺序的拐点 | 反向调用拐错方向 | 几何排序决定拐点 |
| 4 | midX Z 形布线 | 悬空台阶、不贴边 | L 形贴角点 |
| 5 | 硬编码组件尺寸 | 换尺寸全崩 | 尺寸常量集中在组件定义处 |

---

*文档版本: 2026-05-31 — 提炼自 P1/P2/P3 三轮修复迭代*
