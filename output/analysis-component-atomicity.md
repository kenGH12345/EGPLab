# Module / Feature Analysis: Component Atomicity & Configuration Upgrade

> **Project**: EGPLab  
> **Date**: 2026-05-09  
> **Stage**: ANALYSE  
> **Source**: Current `lib/domains/circuit/components.dart` hard-coded architecture  
> **Intent**: Upgrade from hard-coded classes to config-driven, MMV-pattern, independent-communication architecture  

---

## 🧠 Analysis Reasoning

### 1. What is the user's REAL intent?

The user is observing that the current architecture — despite successfully porting from TypeScript — remains a **"code-first" framework** where every new component requires writing Dart code. Their real intent is to transform EGPLab from a **developer-centric framework** into a **user-centric platform** where:

1. **Non-programmers** (or AI agents) can define new components through configuration
2. **Components are truly atomic** — each lives in isolation, can be added/removed/modified independently
3. **The three concerns** (data, logic, UI) are separated so that each can evolve independently
4. **Inter-component communication** is explicit and protocol-based, not hidden inside solver logic
5. **AI can generate** component configurations from natural language or experimental goals

This is NOT a refactoring — it is a **paradigm shift** from "write code to define a component" to "configure a component and the system handles the rest".

### 2. What existing codebase context do we have?

**Current Architecture (Phase 1 Migration Complete)**:

```
lib/
├── core/
│   ├── contracts/
│   │   ├── component.dart    → IExperimentComponent<P,S>, AbstractComponent<P,S>
│   │   ├── graph.dart        → DomainGraph<C> (Union-Find equipotential)
│   │   ├── events.dart       → ReactionEvent (sealed class)
│   │   ├── solver.dart       → IDomainSolver, SolveResult
│   │   ├── errors.dart       → AssemblyError, SolverError
│   │   ├── port.dart         → PortRef, Connection
│   │   └── traits.dart       → IPowerEmitter, ILightEmitter
│   └── event_bus.dart        → Typed event bus
├── runtime/
│   ├── engine.dart           → InteractionEngine (tick loop)
│   ├── registry.dart         → ComponentRegistry (factory map)
│   ├── assembler.dart        → AssemblySpec → LiveAssembly
│   ├── validator.dart        → Assembly validation
│   └── union_find.dart       → Union-Find disjoint set
├── domains/
│   └── circuit/
│       ├── components.dart   → ⚠️ ALL 8 components in ONE file (330 lines)
│       ├── circuit_graph.dart → CircuitGraph extends DomainGraph
│       ├── circuit_solver.dart → MNA solver
│       ├── reactions.dart    → OverloadBulbRule
│       └── index.dart        → Barrel + factory registration
├── providers/
│   └── experiment_provider.dart → ChangeNotifier wrapper
└── widgets/
    ├── experiment_canvas.dart → CustomPaint canvas
    └── component_widget.dart  → Hard-coded kind→icon mapping
```

**Completed**:
- ✅ TypeScript → Dart syntax migration
- ✅ Core contracts (IExperimentComponent, DomainGraph, etc.)
- ✅ Circuit domain with MNA solver
- ✅ Flutter UI scaffolding
- ✅ `flutter analyze` passes with 0 issues

**NOT Completed**:
- ❌ Component atomicity (one file per component)
- ❌ Configuration-driven component definition
- ❌ MMV (Model-Model-View) separation
- ❌ Independent inter-component communication
- ❌ AI-compatible configuration generation

### 3. What is the complexity level?

**Complex** — This involves:

1. **Schema Design**: Defining a JSON/YAML schema expressive enough to capture all current component properties AND future extensibility
2. **Dynamic Factory System**: Runtime component creation from configuration without `dart:mirrors` (which Flutter forbids)
3. **MMV Architecture**: Three-layer separation in Flutter context (Model=immutable data, Logic=stateless transformations, View=pure rendering)
4. **Message Bus**: Protocol-based inter-component communication independent of the solver
5. **Backward Compatibility**: Existing hard-coded components must continue working during migration
6. **AI Interface**: Schema must be LLM-friendly (structured, well-documented, with clear constraints)

### 4. What are the unstated assumptions?

| # | Assumption | Surface | Decision |
|---|-----------|---------|----------|
| A-1 | Configuration format | JSON vs YAML vs Dart map | **YAML for human editing, JSON for AI generation, internal Dart map for runtime** |
| A-2 | Hot reload | Config changes require app restart? | **Phase 1: restart required; Phase 2: hot-reload via file watcher** |
| A-3 | AI generation trigger | User prompt → AI config, or autonomously? | **Manual trigger: user describes component → AI generates config → user reviews** |
| A-4 | Custom logic | Can config-defined components have custom Dart logic? | **Phase 1: no — pure declarative; Phase 2: script injection via Dart isolate** |
| A-5 | Validation | Who validates AI-generated configs? | **Schema validation (static) + runtime validation (dynamic) + user preview** |
| A-6 | UI rendition | How does config define visual appearance? | **Shape primitives + icon references + color palette — not full custom painting** |

### 5. Minimal requirements capturing full intent

#### R-1: Component Configuration Schema
A declarative YAML/JSON format that can define ANY component currently hard-coded, with room for future domains (chemistry, mechanics, optics, biology).

**Must support**:
- `kind`: unique identifier
- `domain`: circuit/chemistry/mechanics/optics/biology
- `ports`: list of named connection points with optional directionality
- `properties`: typed editable attributes (number, boolean, string, enum)
- `stamp`: solver contribution template (how this component affects the system)
- `view`: visual rendering hints (shape, icon, color, size)
- `rules`: reaction rules (what happens when certain conditions are met)
- `behaviors`: inter-component communication protocols

#### R-2: Config-Driven Component Factory
A factory system that:
1. Reads a component config file
2. Validates it against the schema
3. Registers it in `ComponentRegistry`
4. Creates component instances at runtime with NO hard-coded Dart class

#### R-3: Per-Component File Structure
Each component MUST live in its own file, following a strict naming convention:
```
lib/domains/circuit/components/
├── battery/
│   ├── battery.component.yaml   # Configuration
│   ├── battery_model.dart       # Data layer (immutable props)
│   ├── battery_logic.dart       # Logic layer (stamp, rules)
│   └── battery_view.dart        # View layer (Flutter widget)
├── resistor/
│   ├── resistor.component.yaml
│   ├── resistor_model.dart
│   ├── resistor_logic.dart
│   └── resistor_view.dart
...
```

Components defined PURELY by config (no custom Dart logic) can omit `.dart` files and exist as config-only.

#### R-4: MMV Pattern (Model-Model-View)
Data flow must explicitly separate three layers:

```
┌─────────────┐     ┌─────────────┐     ┌─────────────┐
│   Model     │────→│   Logic     │────→│    View     │
│  (Immutable │     │  (Stateless │     │ (Reactive   │
│   Data)     │←────│   Rules)    │←────│   Widget)   │
└─────────────┘     └─────────────┘     └─────────────┘
      ↑                                        │
      └─────────── MMV Bus ←───────────────────┘
```

- **Model**: Immutable data classes (generated from config schema)
- **Logic**: Pure functions that transform Model → Model (solver, rules, validation)
- **View**: Flutter widgets that observe Model changes and re-render

#### R-5: Independent Inter-Component Communication
A message bus SPECIFICALLY for component-to-component communication (separate from the solver's ReactionEvent system):

```dart
// Component A sends a message to Component B
componentBus.send(
  sender: 'bulb_1',
  recipient: 'switch_1', // or Broadcast for all
  message: ComponentMessage(
    type: 'request_state_change',
    payload: {'target': 'closed'},
  ),
);
```

This enables:
- Switch controlling Lamp without solver involvement
- Sensor triggering actuator
- User interaction propagating through the system

#### R-6: AI-Compatible Configuration Interface
The schema must be designed so that an LLM can:
1. **Understand** what a component is and what it needs
2. **Generate** valid configuration from natural language description
3. **Validate** its own output against the schema

This requires:
- Comprehensive schema documentation (inline comments → doc generation)
- Example configurations for each component type
- Constraint annotations (min/max for numbers, enum values, required fields)
- A prompt template that includes schema + examples

#### R-7: Backward Compatibility
During migration, existing hard-coded components MUST continue working:
```dart
// Old way (still works)
final battery = Battery(id: 'b1', props: BatteryProps(voltage: 5.0));

// New way (config-driven)
final battery = registry.createFromConfig('battery', id: 'b1', props: {'voltage': 5.0});
```

---

## 🎯 Problem Statement

> **Current State**: EGPLab has a working but monolithic component system where all circuit components are defined in a single 330-line Dart file. Adding a new component requires writing Dart code, understanding the framework's internals, and modifying multiple files.
>
> **Desired State**: EGPLab has a fully atomic, configuration-driven component system where new components can be defined via YAML/JSON configuration. Each component is physically isolated in its own directory, follows the MMV pattern (Model-Logic-View separation), and communicates with other components through an independent message bus. AI agents can generate valid component configurations from natural language descriptions.
>
> **Gap**: The current architecture lacks (1) a configuration schema, (2) a dynamic factory system, (3) physical file isolation, (4) MMV separation, and (5) an independent communication protocol.

---

## 📐 Scope

### In Scope

1. **Component Config Schema** design + validation
2. **Dynamic Component Factory** implementation
3. **File restructuring**: split `components.dart` into per-component directories
4. **MMV architecture**: Model/Logic/View layer separation for components
5. **Component Message Bus**: independent inter-component communication
6. **AI Prompt Template**: for generating component configurations
7. **Migration path**: keeping old hard-coded components working
8. **Unit tests** for new infrastructure

### Out of Scope (Phase 1)

1. Visual component editor (drag-and-drop configuration builder)
2. Hot config reloading without app restart
3. Custom Dart script injection for config components
4. Domains beyond Circuit (chemistry, mechanics, optics, biology)
5. AI training/fine-tuning for better config generation

---

## 🔍 Existing Codebase Analysis

### Critical Finding: `components.dart` is a God File

**File**: `lib/domains/circuit/components.dart`  
**Lines**: 330  
**Classes**: 8 component classes + 8 prop classes + 2 abstract classes  
**Responsibilities**: Data definition + Logic (stamp) + Indirect UI coupling (kind→widget mapping)

**Code Smells**:
1. **God Class/File**: 8 components share one file
2. **Tight Coupling**: `toStamp()` logic baked into component class
3. **UI Coupling**: `kind` string is used as lookup key in `component_widget.dart`
4. **No Extensibility**: Adding a new component = edit this file + edit widget file + edit registry
5. **No Configuration**: All properties are compile-time Dart types

### Registry Analysis

**File**: `lib/runtime/registry.dart`

Current registry is a simple `Map<String, Factory>`:
```dart
class ComponentRegistry {
  final Map<String, ComponentFactory> _factories = {};
  void register(String kind, ComponentFactory factory) => ...;
  IExperimentComponent create(String kind, String id, Map<String, dynamic> props) => ...;
}
```

**Limitation**: Registry only knows hard-coded factories. No support for config-driven registration.

### Widget Analysis

**File**: `lib/widgets/component_widget.dart`

Current widget uses hard-coded `if/else` based on `kind`:
```dart
if (component is circuit.Battery) return const Icon(Icons.battery_full, size: 32);
if (component is circuit.Bulb) return Icon(...);
```

**Limitation**: Adding a new component requires editing this file. No dynamic rendering based on config.

### Engine Analysis

**File**: `lib/runtime/engine.dart`

Current engine tightly couples solver + reaction rules in a single tick loop:
```dart
Future<InteractionTickReport> tick() async {
  // 1. Solve
  // 2. Apply reactions
  // 3. Re-solve if needed
}
```

**Limitation**: No independent inter-component communication channel. All interaction goes through solver.

---

## 📝 User Stories

### US-1: 教师定义新元件
> **As a** physics teacher,  
> **I want to** define a new component (e.g., a Fuse) by writing a YAML file,  
> **So that** I can add it to experiments without writing Dart code.

**Acceptance Criteria**:
- Given a `fuse.component.yaml` file with valid schema, when the app starts, then the Fuse component is available in the component palette.
- Given a Fuse component in an experiment, when it receives current > threshold, then it opens the circuit (via reaction rule).

### US-2: AI 辅助生成元件配置
> **As a** curriculum developer,  
> **I want to** describe a component in natural language (e.g., "a temperature-dependent resistor"),  
> **So that** the AI generates a valid component configuration that I can review and use.

**Acceptance Criteria**:
- Given the prompt "温度敏感电阻，阻值随温度升高而增大", when the AI processes it, then it outputs a valid `thermistor.component.yaml`.
- Given the AI-generated config, when schema validation runs, then it passes with 0 errors.
- Given the validated config, when previewed in the app, then it renders correctly and behaves as described.

### US-3: 元件之间独立通讯
> **As a** student,  
> **I want to** click a Switch to turn a Bulb on/off,  
> **So that** the state change propagates without running the full solver.

**Acceptance Criteria**:
- Given a closed switch connected to a bulb, when I click the switch, then it opens and the bulb turns off immediately.
- Given the same circuit, when the switch opens, then a `SwitchStateChanged` message is sent to the bulb.
- Given the message received, when the bulb processes it, then its visual state updates within 1 frame.

### US-4: UI/数据/逻辑独立演进
> **As a** UI designer,  
> **I want to** change how a Battery looks on the canvas,  
> **So that** I only edit the View layer without touching the data model or solver logic.

**Acceptance Criteria**:
- Given a Battery component, when its view layer is modified, then the solver continues to produce identical results.
- Given a Battery component, when its model properties change, then the view updates reactively without manual wiring.

---

## 🎓 Acceptance Criteria

### AC-1: Component Config Schema Valid
**WHEN** a component config file is provided,  
**THEN** schema validation confirms all required fields are present, types are correct, and references are valid.

### AC-2: Config-Driven Component Creation
**WHEN** the factory system receives a valid config,  
**THEN** it creates a fully functional component instance indistinguishable from a hard-coded one.

### AC-3: Per-Component File Isolation
**WHEN** a new component is added,  
**THEN** only one new directory is created; no existing files are modified.

### AC-4: MMV Separation
**WHEN** the Model layer changes,  
**THEN** only the View layer re-renders; the Logic layer remains pure and stateless.

### AC-5: Independent Communication
**WHEN** a component sends a message,  
**THEN** the recipient receives it without solver involvement; latency < 16ms (1 frame).

### AC-6: AI Config Generation
**WHEN** a natural language description is provided to the AI prompt template,  
**THEN** the generated config passes schema validation ≥90% of the time.

### AC-7: Backward Compatibility
**WHEN** existing hard-coded components are used,  
**THEN** they continue to work without modification or recompilation.

### AC-8: Component Deletion
**WHEN** a component directory is deleted,  
**THEN** the app starts successfully without that component; all references are gracefully handled.

---

## ⚠️ Risk Analysis

| Risk | Likelihood | Impact | Mitigation |
|------|-----------|--------|------------|
| **Config expressiveness vs. simplicity trade-off**: Too simple = can't express complex components; Too complex = AI can't generate valid configs | High | High | Start with subset that covers 80% of current components; iterate based on usage |
| **Flutter performance**: Dynamic component creation from config may be slower than hard-coded classes | Medium | Medium | Benchmark config-driven vs hard-coded; cache compiled configs; use code generation if needed |
| **Schema versioning**: Future schema changes break existing configs | Medium | High | Include `schemaVersion` field; provide migration scripts |
| **Message bus complexity**: Independent communication may introduce race conditions with solver | Medium | High | Single-threaded event loop (Dart is already single-threaded); process messages between ticks |
| **AI hallucination**: LLM generates configs that pass schema but have nonsensical values | High | Medium | Add semantic validation layer beyond schema; require user review; provide preview |

---

## 🔚 Next Stage

Proceed to **ARCHITECT** stage to design:
1. Component Config Schema (JSON Schema / YAML spec)
2. Dynamic Factory System architecture
3. MMV layer separation
4. Component Message Bus protocol
5. AI Prompt Template design
6. Migration strategy from hard-coded to config-driven
