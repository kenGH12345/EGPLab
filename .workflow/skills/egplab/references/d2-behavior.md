# D2 Behavior — 流程、模式、状态与日志

## §2 项目流程与生命周期
- Entry: lib/core/contracts/assembly.dart
- Entry: lib/core/ecs/ecs_system.dart
- Entry: lib/core/ecs/ecs_world.dart
- Entry: lib/core/ecs/core_ecs_components.dart
- Entry: lib/core/contracts/domain.dart
- Entry: lib/core/ecs/ecs_component.dart
- Entry: lib/core/event_bus.dart
- Entry: lib/core/factory/yaml_component_loader.dart
- Entry: lib/core/factory/yaml_to_ecs_factory.dart

## §4 设计模式
- Factory: 23 instances, confidence 0.95
- Observer: 4 instances, confidence 0.50
- Registry: 4 instances, confidence 0.50
- Command: 3 instances, confidence 0.45
- Router: 3 instances, confidence 0.45
- Validator: 3 instances, confidence 0.45
- Singleton: 1 instances, confidence 0.35

## §7 状态管理
- Unity/WePop-like state signals detected from modules: `Core`, `LiteCore`, `Systems`, `UICtrl`.

## §11 日志系统
- Logger conventions should be verified manually from project files.