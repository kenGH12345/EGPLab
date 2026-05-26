---
name: project-expert
version: 1.0.0
type: project-expert
load_level: session
triggers:
  keywords:
    - egplab
    - codegraph
    - code graph
    - domain
    - domains
    - core
    - ecs
    - system
    - component
    - yaml
    - experiment
    - circuit
    - buoyancy
    - lever
    - optics
  roles:
    - developer
    - architect
    - workflow-agent
sources:
  - output/code-graph-index.json
  - output/code-graph-shards/core.json
  - output/code-graph-shards/domains.json
  - output/project-profile.md
  - output/architecture-principles.md
coverage: fresh
needsRefresh: false
generatedAt: 2026-05-12T04:02:45.300Z
symbolCount: 286
moduleCount: 8
---

# EGPLab Project Expert Skill

This skill is the stable project-expert entry for EGPLab. It is generated from the refreshed CodeGraph artifacts, not from directory listing alone.

## Project Identity

- **Project**: EGPLab
- **Framework**: Flutter / Dart
- **Architecture signal**: feature-based domains on top of a shared ECS-oriented core
- **Primary runtime shape**: declarative experiment specs and YAML-backed components are assembled into ECS worlds, then solved/rendered through domain-specific systems and canvases.
- **Primary evidence**: `output/code-graph-index.json` generated at `2026-05-12T04:02:45.300Z` with `286` symbols, `1648` call edges, and `8` module shards.

## CodeGraph Coverage

Current CodeGraph status is **fresh** for project-expert generation.

| Evidence | Value |
|---|---:|
| Generated at | `2026-05-12T04:02:45.300Z` |
| Symbols | `286` |
| Call edges | `1648` |
| Modules | `domains`, `core`, `test`, `widgets`, `providers`, `main.dart`, `ios`, `.dart_tool` |
| Core coverage | `core.json`: `27` files, `85` symbols |
| Domain coverage | `domains.json`: `29` files, `138` symbols |
| Key cross-module edges | `test → core`, `test → domains`, `providers → core`, `core → domains`, `domains → core` |

Use this skill as authoritative only while `output/code-graph-index.json` remains fresh relative to the project source tree. If `lib/core`, `lib/domains`, or domain registration patterns change substantially, regenerate CodeGraph before relying on this skill.

## Module Map

### `lib/core`

The `core` module provides the reusable experiment runtime substrate.

- **Contracts**: `AssemblySpec`, `ComponentDecl`, `ConnectionDecl`, `BaseDomain`, `DiagnosticReport`, `ValidationResult`, `ValidationError`, `PortRef`, and assembly-related errors.
- **ECS runtime**: `EcsWorld`, `EcsResourceWorld`, `EcsEntity`, `IEcsComponent`, `EcsSystem`, and `EcsSystemDriver`.
- **Factory and YAML pipeline**: `ComponentConstructorRegistry`, `ComponentTypeRegistry`, `ComponentKindMeta`, `DeclarativeFactory`, `YamlComponentLoader`, `YamlComponentBuilder`, `YamlToEcsFactory`, and `SharedComponentIndex`.
- **Services**: `DomainRouter`, `ExperimentLibraryLoader`, `SpecMetadata`, and `SpecValidator`.
- **Messaging**: `EventBus`, `ComponentMessage`, `ComponentMessageBus`, and `EngineEventNames`.

### `lib/domains`

The `domains` module contains four graph-backed experiment domains.

| Domain | Public domain class | Main systems/components from graph |
|---|---|---|
| Circuit | `CircuitDomain` | `ConnectionSystem`, `StampSystem`, `MnaSystem`, `GaussSolveSystem`, `OverloadCheckSystem`, `EventApplySystem`, `LightingStateSystem`, `VoltageSourceComponent`, `ResistanceComponent`, `SwitchComponent`, `BurnoutComponent`, `PortComponent` |
| Buoyancy | `BuoyancyDomain` | `BuoyancyEquilibriumSystem`, `BuoyancyResultWriteSystem`, `FluidComponent`, `BuoyantBodyComponent`, `BuoyancyResultComponent`, `BuoyancySolveResult` |
| Lever | `LeverDomain` | `LeverEquilibriumSystem`, `LeverResultWriteSystem`, `LeverBeamComponent`, `WeightComponent`, `LeverResultComponent`, `LeverSolveResult` |
| Optics | `OpticsDomain` | `RayEmitSystem`, `RayIntersectionSystem`, `OpticsResultWriteSystem`, `LightSourceComponent`, `MirrorComponent`, `RefractiveSurfaceComponent`, `ScreenComponent`, `OpticsSolveResult` |

### `lib/providers`

`ExperimentProvider` is the main UI-facing orchestration bridge. The CodeGraph shows it calling into `core` loading/validation/factory services and domain analysis hooks.

### `lib/widgets`

Widget-level rendering helpers consume ECS/domain state through shared component conventions. Keep them presentation-focused and avoid pushing solver behavior into widgets.

## Hotspots and Risk Zones

Treat these as high-attention areas when modifying EGPLab.

- **`clear` / event and runtime cleanup**: top hotspot by call balance. Incorrect cleanup can leak event handlers or stale world resources between experiments.
- **`setupSystems`, `preTick`, `postTick`, and `tick`**: domain lifecycle hooks and system driver flow. Changes can affect every domain.
- **`EcsResourceWorld`**: central resource store. Resource naming/type mistakes can silently break solver-to-UI handoff.
- **`ComponentConstructorRegistry` and `ComponentTypeRegistry`**: YAML-to-Dart construction surface. Any new component kind must be registered before YAML specs can instantiate it.
- **`YamlComponentLoader`, `YamlComponentBuilder`, and `YamlToEcsFactory`**: declarative component path. Preserve override safety and validation behavior.
- **Circuit solver chain**: `ConnectionSystem → StampSystem → MnaSystem → GaussSolveSystem → OverloadCheckSystem → EventApplySystem → LightingStateSystem`. This is intentionally staged; do not split algorithm substeps into separate domain boundaries without governance review.
- **Optics ray pipeline**: `RayEmitSystem → RayIntersectionSystem → OpticsResultWriteSystem`, with `_RayWorkspace` as an internal mutable resource.
- **Domain-public result resources**: `BuoyancySolveResult`, `LeverSolveResult`, `OpticsSolveResult`, and `SolveResultResource` are downstream read models for Provider/UI.

## Reusable Symbols

Prefer these existing symbols before creating new abstractions.

### Runtime and ECS

- `EcsWorld` / `EcsResourceWorld`: entity/component/resource storage.
- `EcsSystem`: implement domain logic in `update` methods.
- `EcsSystemDriver`: run systems in stage order through `tick`.
- `PositionComponent` / `VisualComponent`: shared presentation primitives.
- `DiagnosticReport`: domain diagnostics for UI and feedback.

### Domain extension contracts

- `BaseDomain`: implement domain lifecycle via `registerConstructors`, `setupSystems`, `preTick`, `postTick`, and canvas building.
- `DomainRouter`: register and resolve `IDomain` implementations by name.
- `SpecValidator`: validate `AssemblySpec` against the component registry.

### Declarative component path

- `ComponentConstructorRegistry`: low-level constructor registry for strongly typed ECS components.
- `ComponentTypeRegistry`: YAML component kind registry with metadata support.
- `registerWithMeta`: preferred registration path when validator metadata is needed.
- `YamlComponentLoader.loadAllFromAssets`: production asset loading path.
- `YamlComponentLoader.loadFromStrings`: test and hot-reload-friendly loading path.
- `YamlToEcsFactory.createFromYaml`: instantiate ECS entities from declarative component data.

### Domain-specific entry points

- `registerBuoyancyComponentConstructors`
- `registerLeverComponentConstructors`
- `registerOpticsComponentConstructors`
- `CircuitDomain.registerConstructors`
- `CircuitDomain.dispatchInteraction`
- `CircuitDomain.analyze`

## Extension SOP

Use this SOP when adding or modifying EGPLab capabilities.

### Add a user-facing YAML component

1. Confirm the component is user-facing, not just a transient system-to-system intermediate.
2. Prefer YAML-only extension when the behavior already exists in Dart constructors/builders.
3. If a new Dart component type is required, add a constructor in the relevant component constructor registry.
4. Register metadata through `ComponentTypeRegistry.registerWithMeta` when validation needs type/kind information.
5. Add or update tests using `YamlComponentLoader.loadFromStrings` or `DeclarativeFactory.warmUpFromStrings` for fast validation.
6. Regenerate CodeGraph before updating this skill.

### Add or modify a domain system

1. Start from the domain class (`BuoyancyDomain`, `CircuitDomain`, `LeverDomain`, or `OpticsDomain`).
2. Place solver behavior inside `EcsSystem.update` implementations, not in Provider or Canvas.
3. Preserve system stage ordering; downstream result write systems should publish domain-public read models.
4. Keep UI rendering in `*Canvas` classes and consume domain-public resources/components.
5. Run governance checks from `output/architecture-principles.md` before introducing a new system boundary.

### Add a new experiment domain

1. Define a domain class based on `BaseDomain` / `IDomain` conventions.
2. Add component constructors and YAML registration path.
3. Add systems that produce a domain-public solve/result resource.
4. Add a canvas that reads the public result/resource and visual components.
5. Register the domain with `DomainRouter` or the application entry path.
6. Add tests for constructor registration, spec validation, system execution, provider adoption, and UI-facing read model availability.
7. Regenerate CodeGraph and update this skill.

## Governance Gates

EGPLab uses `output/architecture-principles.md` as the single authoritative source for system-boundary governance.

Before adding any new experiment, new subject, new system, or new component split, apply the three-axis decision gate from that file:

- **Axis 1: Reason to Change** — split only when the two sides change for different reasons.
- **Axis 2: Data-flow Density** — high transient cross-boundary data flow is a merge signal.
- **Axis 3: Test Independence** — if mocks exceed the implementation or the boundary is not independently meaningful, merge.
- **YAGNI / Rule of Three** — do not abstract for fewer than three concrete use cases.

Known calibration examples:

- Circuit keeps topology, matrix, solve, and writeback inside a coherent solver pipeline instead of splitting every algorithmic step into a separate user-facing domain boundary.
- Buoyancy, Lever, and Optics domains expose clear educational domain boundaries and domain-public read models.
- Transient intermediate components may still be Dart components; the YAML-only promise applies to user-facing component additions when behavior already exists.

## Evidence Sources

- `output/code-graph-index.json`
  - `generatedAt`: `2026-05-12T04:02:45.300Z`
  - `symbolCount`: `286`
  - Modules: `domains`, `core`, `test`, `widgets`, `providers`, `main.dart`, `ios`, `.dart_tool`
- `output/code-graph-shards/domains.json`
  - Domain files: `29`
  - Domain symbols: `138`
  - Key classes: `CircuitDomain`, `BuoyancyDomain`, `LeverDomain`, `OpticsDomain`
- `output/code-graph-shards/core.json`
  - Core files: `27`
  - Core symbols: `85`
  - Key classes: `BaseDomain`, `EcsWorld`, `EcsResourceWorld`, `ComponentConstructorRegistry`, `ComponentTypeRegistry`, `YamlComponentLoader`, `SpecValidator`
- `output/project-profile.md`
  - Framework and architecture profile generated during project initialization.
- `output/architecture-principles.md`
  - Governance source for system-boundary decisions and anti-pattern checks.

## Refresh Policy

Regenerate CodeGraph and refresh this skill when any of the following happens:

- New domain directory under `lib/domains`.
- New or renamed core ECS/factory/service contract under `lib/core`.
- New domain system or result resource.
- Major YAML component registry behavior change.
- `output/code-graph-index.json` is older than relevant source changes.

Do not use this skill as evidence for facts that are not traceable to the listed sources.