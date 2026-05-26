# DEPLOY — Phase 1 核心仿真基础设施交付记录

## Deployment Scope

本轮是 Flutter/Dart 本地代码库功能交付，不包含服务器、云资源、数据库迁移或外部发布动作。

## Delivered Capabilities

| Capability | Delivered As | Verification |
|---|---|---|
| Fixed-step simulation clock | `lib/core/ecs/simulation_clock.dart` | `simulation_clock_test.dart`, provider fixed-step tests |
| Euler / RK4 integrators | `lib/core/ecs/integrator.dart` | `integrator_test.dart` |
| Shared event queue resource | `lib/core/ecs/event_queue_resource.dart` | queue tests + circuit adoption tests |
| Provider `dt` propagation | `ExperimentProvider.tick(dt:)`, `advanceFixedStep(Duration)` | fake domain downstream tests |
| Circuit event queue adoption | `OverloadCheckSystem` enqueue + `EventApplySystem` drain | `ecs_test.dart`, `yaml_and_mutable_test.dart` |
| Immutable runtime components | `copyWith` + `replaceComponent<T>()` paths | mutation scan + lighting/circuit tests |
| Driver ordering and `dt` tests | `system_dependency_test.dart` | targeted + full tests |

## Release Verification

| Check | Result |
|---|---|
| `flutter analyze` | PASS — No issues found |
| `flutter test` | PASS — 236 tests passed |
| Targeted runtime tests | PASS — 56 tests passed |
| Direct mutation scan | PASS — 0 forbidden production hits |
| REVIEW | PASS — no blocking issue |

## Deployment Decision

✅ Delivered locally and ready for user inspection.

No runtime deployment command is required. The change is complete when the modified files are accepted in the workspace.

## Follow-Up Candidates

These are not blockers for this workflow:

- Refactor pre-existing large file `lib/core/canvas/physics_draw.dart`.
- Consider Dart/Flutter-specific dependency vulnerability scanning because the current generic CVE scanner does not support `pubspec.yaml`.
- If future UI animation loop is added, wire `advanceFixedStep(Duration)` to a frame/ticker source while preserving no-argument `tick()` compatibility.
