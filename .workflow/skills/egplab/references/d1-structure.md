# D1 Structure — 模块、层次与可复用组件

## §3 模块管理
- domains: 138 symbols, 29 files
- core: 85 symbols, 27 files
- test: 34 symbols, 22 files
- widgets: 12 symbols, 3 files
- providers: 10 symbols, 1 files
- main.dart: 4 symbols, 1 files
- ios: 2 symbols, 1 files
- .dart_tool: 1 symbols, 1 files

## §5 架构框架（MVC/分层）
- core: 86 symbols / 28 files
- other: 486 symbols / 142 files

## §12 公共组件与工具库
- clear (function) — lib/core/contracts/assembly.dart:122
- EcsResourceWorld (class) — lib/core/ecs/ecs_system.dart:15
- setupSystems (function) — test/contracts_and_router_test.dart:119 — EcsWorld world
- register (function) — lib/core/ecs/ecs_world.dart:37 — EcsSystem system
- ValidationError (class) — lib/core/ecs/core_ecs_components.dart:37
- BurnoutComponent (class) — lib/domains/circuit/ecs/connection_system.dart:64
- analyze (function) — lib/domains/buoyancy/canvas/buoyancy_canvas.dart:123 — EcsWorld world
- DiagnosticReport (class) — lib/core/contracts/domain.dart:35
- CircuitDomain (class) — lib/domains/buoyancy/canvas/buoyancy_canvas.dart:24
- buildCanvas (function) — lib/domains/buoyancy/buoyancy_domain.dart:28 — BuildContext context, EcsWorld world
- ResistanceComponent (class) — lib/domains/circuit/ecs/connection_system.dart:32
- RatedPowerComponent (class) — lib/domains/circuit/ecs/connection_system.dart:80
- PositionComponent (class) — lib/core/ecs/ecs_component.dart:7
- spawn (function) — lib/core/event_bus.dart:86 — List<IEcsComponent> components
- loadAllFromAssets (function) — lib/core/factory/yaml_component_loader.dart:21 — { required ComponentTypeRegistry typeRe