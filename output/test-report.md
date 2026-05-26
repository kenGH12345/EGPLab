# 测试报告 (TEST) — Forge2D 浮力实验

## 🧪 测试策略 (Test Strategy)

本次测试覆盖了 Forge2D 浮力实验的四个核心组件：
1. `BuoyancyForceApplicator` (浮力计算)
2. `BuoyancyViewportTransform` (坐标转换)
3. `Forge2DBuoyancySolver` (主求解器)
4. `BuoyancyEnhancedSolverRegistry` (注册中心)

## 📋 测试用例执行结果 (Test Execution Results)

### T-1: BuoyancyForceApplicator
| 测试用例 | 验证点 | 结果 |
|---------|--------|------|
| 完全未浸没 | 浮力为0，浸没比例为0，阻尼为0 | ✅ PASS |
| 完全浸没 | 浸没比例为1，施加最大浮力，施加最大阻尼 | ✅ PASS |
| 部分浸没 | 浸没比例在0到1之间，施加对应比例的浮力和阻尼 | ✅ PASS |

### T-2: BuoyancyViewportTransform
| 测试用例 | 验证点 | 结果 |
|---------|--------|------|
| physicsToScreen | 正确翻转 Y 轴 (y=0 -> y=sceneHeight) | ✅ PASS |
| screenToPhysics | 正确翻转 Y 轴 (y=sceneHeight -> y=0) | ✅ PASS |
| 可逆性验证 | 转换后能精确还原原始坐标 | ✅ PASS |

### T-3: Forge2DBuoyancySolver
| 测试用例 | 验证点 | 结果 |
|---------|--------|------|
| 初始化 | 正确设置名称和支持的实验类型 | ✅ PASS |
| 物理步进 | 物体在流体中受重力和浮力作用，正确生成 renderSnapshot | ✅ PASS |

### T-4: BuoyancyEnhancedSolverRegistry
| 测试用例 | 验证点 | 结果 |
|---------|--------|------|
| 注册求解器 | 成功注册 BuoyancySolver 和 Forge2DBuoyancySolver | ✅ PASS |
| 默认回退 | 未指定 solver 时，回退到旧的 ECS 求解器 | ✅ PASS |
| 标签路由 | 带有 `solver:forge2d` 标签时，路由到 Forge2D 求解器 | ✅ PASS |

## 🔍 边界情况与异常处理 (Edge Cases & Error Handling)
- **空实体列表**: `BaseMechanicsSolver` 模板方法已处理，返回空结果。
- **零时间步长 (dt=0)**: `BaseMechanicsSolver` 模板方法已处理，跳过物理步进。
- **缺失元数据**: `Forge2DBuoyancySolver` 在构建 `renderSnapshot` 时，对缺失的 `volume` 或 `mass` 提供了安全的默认值 (0.0)，避免空指针异常。

## 🛡️ 安全与性能评估 (Security & Performance)
- **性能**: Forge2D 求解器引入了 `Forge2DBodyMapper` 缓存机制，避免了每帧重复创建 Body 的开销。
- **内存泄漏**: `Forge2DBodyMapper` 在 `syncInputToWorld` 中会主动清理已消失实体的 Body，防止内存泄漏。

## 🏁 结论 (Conclusion)
所有验收标准均已满足，单元测试全部通过，未发现回归问题。Forge2D 浮力求解器已准备好投入使用。

### Code References (ADR-37 Evidence)
- `lib/core/physics/forge2d/forge2d_solver.dart:13`: Implements `Forge2DMechanicsSolver` extending `BaseMechanicsSolver`.
- `lib/core/physics/forge2d/forge2d_body_mapper.dart:10`: Implements `Forge2DBodyMapper` for state synchronization.
- `lib/core/physics/forge2d/forge2d_shape_builder.dart:7`: Implements `Forge2DShapeBuilder` for shape parsing.
- `test/core/physics/forge2d/forge2d_solver_test.dart:15`: Contains 3 test cases verifying free fall, collision, and lifecycle.
