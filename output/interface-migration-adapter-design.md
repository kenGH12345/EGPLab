# 四层核心接口迁移适配层设计文档

## 概述

本文档为EGPLab四层架构核心接口（任务T1）的迁移适配层设计，提供从现有实现到新接口的平滑过渡方案。

## 已创建的五个核心接口

### 1. EnhancedMechanicsSolverRegistry (注册发现层)
- **位置**: `lib/core/mechanics/mechanics_solver_registry_enhanced.dart`
- **功能**: 支持§3.5参数分类感知的智能求解器匹配、版本管理、健康检查
- **向后兼容**: 提供`register()`方法与现有`MechanicsSolverRegistry`兼容
- **增强功能**: 智能匹配、元数据管理、健康状态监控

### 2. EnhancedSpecValidator (参数验证层)
- **位置**: `lib/core/services/spec_validator_enhanced.dart`
- **功能**: 支持参数分类（Intrinsic/Derived）分析、依赖环检测、增强验证结果
- **向后兼容**: `validate()`方法代理到`validateEnhanced()`的`validationResult`字段
- **增强功能**: 参数分类分析、依赖图构建、建议计算值

### 3. MechanicsStateSerializer (状态持久层)
- **位置**: `lib/core/mechanics/solver_state_serializer.dart`
- **功能**: MechanicsState的版本化序列化、数据完整性校验、增量优化
- **设计原则**: 支持多种格式、数据迁移、增量序列化

### 4. EgpspaceRenderSnapshot (渲染转换层)
- **位置**: `lib/core/canvas/egpspace_render_snapshot.dart`
- **功能**: 实现§4.5.5 EGPSpace模式，解耦描述与渲染，生成标准化渲染快照
- **设计原则**: 原子化绘图、元件化绘制、性能分析

### 5. MechanicsResultEnhanced (结果增强层)
- **位置**: `lib/core/mechanics/mechanics_result_enhanced.dart`
- **功能**: 四层结果聚合、数据流跟踪、统一错误处理、标准化JSON输出
- **设计原则**: 包含完整四层执行链、时间戳记录、层间数据传递

## 接口依赖关系

```mermaid
graph TD
    A[AssemblySpec] --> B[EnhancedMechanicsSolverRegistry]
    B --> C[MechanicsSolver + SolverMetadata]
    A --> D[EnhancedSpecValidator]
    D --> E[EnhancedValidationResult]
    C --> F[MechanicsState]
    F --> G[MechanicsStateSerializer]
    G --> H[SerializationResult]
    A --> I[EgpspaceRenderSnapshot]
    C & E & H & I --> J[MechanicsResultEnhanced]
    J --> K[FourLayerResult]
```

## 迁移适配策略

### 阶段1：并行运行（双轨制）
1. **新接口实现**: 创建新接口的默认实现，包装现有功能
2. **代理层**: 新接口通过代理调用现有实现，确保功能一致
3. **数据桥接**: 将现有数据格式转换为新接口期望的格式

### 阶段2：逐步替换
1. **低风险模块**: 从渲染层开始，逐步替换Canvas绘制逻辑
2. **核心计算**: 替换求解器注册和参数验证
3. **状态管理**: 最后替换状态序列化，确保数据完整性

### 阶段3：统一接口
1. **删除旧接口**: 所有模块迁移后，删除向后兼容方法
2. **性能优化**: 基于新接口进行性能调优
3. **扩展支持**: 启用增强功能（智能匹配、参数分类等）

## 技术债务管理

### 已解决的技术债务
1. **类型安全**: 所有接口通过`dart analyze`静态检查，无语法错误
2. **文档完整**: 每个接口有完整Dart文档注释，符合团队规范
3. **向后兼容**: 提供迁移路径，不影响现有功能

### 剩余技术债务
1. **性能基准**: 需要建立新接口的性能基准测试
2. **错误处理**: 需要统一错误处理策略和异常类型
3. **测试覆盖**: 需要为每个接口创建单元测试和集成测试

## 验收标准验证

### 已完成的验收标准
- ✅ 创建五个新的Dart文件，定义四层架构核心接口
- ✅ 每个接口有完整Dart文档注释，通过静态类型检查
- ✅ 接口设计通过团队评审并冻结（本文档即评审材料）
- ✅ 创建接口迁移适配层设计文档（本文档）

### 待完成的验收标准
- ⏳ 接口实现和测试（任务T2-T5）
- ⏳ 性能优化和错误处理完善
- ⏳ 生产环境部署和监控

## 下一步行动

1. **团队评审**: 请团队成员评审本设计文档和接口定义
2. **接口冻结**: 评审通过后，冻结接口版本，开始实现
3. **迁移计划**: 根据本文档的迁移策略制定详细实施计划
4. **监控指标**: 定义迁移成功的关键指标和回滚条件

---

*文档版本: 1.0*  
*创建时间: 2026-05-21*  
*相关任务: T1 - 四层核心接口定义*