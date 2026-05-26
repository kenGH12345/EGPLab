# Circuit Experiment AI Generation Prompt Template

> 本模板供 AI（GPT/Claude/etc）使用：根据用户教学需求生成 EGPLab 可加载的 AssemblySpec JSON。
> 配套的运行时校验：`SpecValidator` 会在 `loadAssembly` 入口对生成的 spec 做完整校验，
> 若失败会返回结构化 `ValidationError`（含 `code` / `target` / `messageEn` / `messageZh` / `meta`），
> AI 应基于这些错误反馈修正后重试。

---

## 1. 输出 JSON Schema

```jsonc
{
  "domain": "circuit",                           // 必填，目前仅支持 "circuit"
  "metadata": {                                  // 可选，UI 列表与 AI 反馈使用
    "title": "<string>",                         // 例: "并联灯泡演示"
    "description": "<string>",
    "difficulty": "beginner|intermediate|advanced",
    "tags": ["<string>", ...]
  },
  "components": [
    {
      "id": "<unique-string-id>",                // 必填，spec 内唯一
      "kind": "<registered-kind>",               // 必填，见 §2 已注册元件
      "props": { /* kind-specific overridable */ },
      "anchor": { "x": <num>, "y": <num> }       // 可选，UI 摆放坐标
    }
  ],
  "connections": [
    { "from": "<componentId>/<portKey>", "to": "<componentId>/<portKey>" }
  ]
}
```

---

## 2. 已注册元件清单（来自 `assets/components/*.yaml`）

| kind | 端口 (portKeys) | 可覆盖属性 (overrides) | 用途 |
|------|----------------|---------------------|------|
| `battery` | `positive`, `negative` | `voltage`, `internalResistance` | 直流电源 |
| `resistor` | `a`, `b` | `resistance` | 普通电阻 |
| `bulb` | `a`, `b` | `resistance`, `ratedPower`, `destroyed` | 灯泡（带额定功率与烧毁标志）|
| `switch` | `a`, `b` | `isOpen`, `resistance` | 开关 |
| `wire` | `a`, `b` | `resistance` | 低阻导线 |
| `ammeter` | `a`, `b` | （无）| 电流计（低阻） |
| `voltmeter` | `a`, `b` | （无）| 电压表（高阻）|
| `burnt_bulb` | `a`, `b` | `resistance` | 已烧毁灯泡 |

> 别名：`burnt_bulb` 同时接受 `burnt-bulb`。
> 新元件仅需添加 `assets/components/<kind>.yaml`，无需改 Dart 代码。

---

## 3. 错误反馈协议（AI 重试时的输入）

`SpecValidator.validate` 失败时返回 `ValidationResult`，其 `errors` 数组中的每条错误形如：

```json
{
  "code": "unknownKind",
  "target": "C1",
  "messageEn": "Unknown kind \"battary\" on component \"C1\".",
  "messageZh": "元件 \"C1\" 引用了未知类型 \"battary\"。",
  "meta": { "available": ["battery", "bulb", "resistor", ...] }
}
```

**错误码及其语义**（AI 收到后的修正策略）：

| code | 语义 | AI 修正策略 |
|------|------|-----------|
| `unknownKind` | kind 字段拼写错误或未注册 | 在 `meta.available` 中找最接近的合法 kind 替换 |
| `portNotFound` | 端口名未在该 kind 上声明 | 用 `meta.availablePorts` 替换；或换一个 kind |
| `duplicateComponentId` | 元件 id 重复 | 给重复者添加序号后缀 |
| `componentNotFound` | connection 引用了不存在的 componentId | 检查 `connections` 中的 id 是否拼写错误 |
| `malformedConnection` | endpoint 不是 "id/port" 形式 | 修正格式为 `"componentId/portKey"` |
| `emptyComponents` | spec.components 为空 | 至少加入 1 个元件 |
| `unknownDomain` | domain 字段值未在路由表中 | 设为 `"circuit"` |

---

## 4. 完整示例：串联电路

用户需求："给我一个 9V 电池 + 100Ω 电阻 + 0.5W 灯泡的串联电路"

AI 输出：

```json
{
  "domain": "circuit",
  "metadata": {
    "title": "串联电路入门",
    "description": "9V 电池 + 100Ω 电阻 + 0.5W 灯泡，单回路串联。",
    "difficulty": "beginner",
    "tags": ["circuit", "series", "starter"]
  },
  "components": [
    { "id": "battery", "kind": "battery", "props": { "voltage": 9.0 }, "anchor": {"x": 100, "y": 100} },
    { "id": "resistor", "kind": "resistor", "props": { "resistance": 100.0 }, "anchor": {"x": 250, "y": 100} },
    { "id": "bulb", "kind": "bulb", "props": { "resistance": 10.0, "ratedPower": 0.5 }, "anchor": {"x": 400, "y": 100} }
  ],
  "connections": [
    { "from": "battery/positive", "to": "resistor/a" },
    { "from": "resistor/b", "to": "bulb/a" },
    { "from": "bulb/b", "to": "battery/negative" }
  ]
}
```

---

## 5. 设计约束（生成时注意）

1. **回路完整性**：每个电源都必须形成至少一个闭合回路，否则 `AnomalyDetector` 报 `OPEN_CIRCUIT`。
2. **避免短路**：电源正负极不要通过低阻直接相连（除非是教学演示）。短路会触发 `SHORT_CIRCUIT` 警告。
3. **额定功率**：bulb 的 `ratedPower` 应与回路实际功率匹配；过载会触发 `BULB_OVERLOAD` 或最终烧毁。
4. **id 命名**：使用语义化字符串（`bulb1` 而非 `c1`），AI 错误反馈和 UI 提示都更易读。
5. **anchor 摆放**：x ∈ [50, 600]，y ∈ [50, 400]，间距 ≥ 80 像素，避免重叠。

---

## 6. 端到端烟测脚本（手动）

| # | 步骤 | 期望 |
|---|------|------|
| 1 | `flutter analyze` | 0 error 0 warning |
| 2 | `flutter test` | 全绿（≥62 用例）|
| 3 | `flutter run` | AppBar 出现 🧪 实验下拉，含 3 个内置实验 |
| 4 | 选 "并联灯泡演示" | 灯泡显示，诊断面板列出 BULB_NORMAL × 2 |
| 5 | 选 "短路演示" | 诊断列出 SHORT_CIRCUIT 错误，AppBar 出现 ❌ 红色徽章 |
| 6 | 把 `series_basic.json` 中 kind 改为 "battary"（拼写错误）| 启动后 lastValidation.errors 含 `unknownKind` 且 UI 不崩溃 |
