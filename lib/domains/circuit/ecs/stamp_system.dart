import '../../../core/ecs/ecs_system.dart';
import '../../../core/ecs/ecs_world.dart';
import 'circuit_ecs_components.dart';

/// 单个元件的 Stamp 描述 —— 在 MNA 系统中的拓扑契约。
///
/// 真正的电导/电压数据由 [StampsResource] 持有。
/// 此类仅记录元件实体 ID、类型与端口对，便于 [MnaSystem] 写入矩阵。

/// 节点电导 stamp —— 描述端口 a/b 之间的等效电阻。
class NodeStamp {
  final int entityId;
  final String portA; // 形如 "$entityId/positive"
  final String portB;
  final double conductance; // G = 1/R

  const NodeStamp({
    required this.entityId,
    required this.portA,
    required this.portB,
    required this.conductance,
  });
}

/// 电压源 stamp —— 描述实体在 MNA 中独立电流变量需要的信息。
///
/// 真正的 MNA 算法将每个电压源扩展矩阵一行一列，
/// 同时强制约束 V(portPositive) - V(portNegative) = voltage。
class VoltageSourceStamp {
  final int entityId;
  final String portPositive;
  final String portNegative;
  final double voltage;

  const VoltageSourceStamp({
    required this.entityId,
    required this.portPositive,
    required this.portNegative,
    required this.voltage,
  });
}

/// Stamp 资源 —— 由 [StampSystem] 写入，[MnaSystem] 读取。
///
/// 不可变快照，每 tick 重建一次。
class StampsResource {
  final List<NodeStamp> nodeStamps;
  final List<VoltageSourceStamp> voltageStamps;

  const StampsResource({required this.nodeStamps, required this.voltageStamps});

  factory StampsResource.empty() =>
      const StampsResource(nodeStamps: [], voltageStamps: []);

  bool get isEmpty => nodeStamps.isEmpty && voltageStamps.isEmpty;
}

/// Stamp 生成系统 —— 为所有含电压源或电阻的实体生成 stamp 数据。
///
/// 阶段：[SystemStage.simulation]，在 ConnectionSystem 之后、MnaSystem 之前。
///
/// 处理逻辑：
/// - VoltageSourceComponent → [VoltageSourceStamp]（识别正负端口）。
/// - ResistanceComponent（且不含 VoltageSourceComponent）→ [NodeStamp]。
///   - 实体含 SwitchComponent 且 isOpen = true，电阻视为无穷大 → 跳过 stamp。
///   - 实体含 BurnoutComponent 且 destroyed = true，电阻视为无穷大 → 跳过 stamp。
class StampSystem extends EcsSystem {
  StampSystem();

  @override
  SystemStage get stage => SystemStage.simulation;

  @override
  Set<String> get after => {'ConnectionSystem'};

  @override
  void update(EcsWorld world, {double dt = 0.0}) {
    if (world is! EcsResource) return;
    final resWorld = world;

    final nodeStamps = <NodeStamp>[];
    final voltageStamps = <VoltageSourceStamp>[];

    // 1. 电压源实体：识别正负端口（约定 key=positive / negative，否则按列表顺序）。
    final voltageEntityIds = <int>{};
    for (final (id, vSource) in world.query1<VoltageSourceComponent>()) {
      voltageEntityIds.add(id);
      final entity = world.getEntity(id);
      if (entity == null) continue;
      final ports = entity.getAll<PortComponent>();
      if (ports.length < 2) continue;

      final positive = ports.firstWhere(
        (p) => p.key == 'positive',
        orElse: () => ports[0],
      );
      final negative = ports.firstWhere(
        (p) => p.key == 'negative',
        orElse: () => ports[1],
      );
      voltageStamps.add(
        VoltageSourceStamp(
          entityId: id,
          portPositive: '$id/${positive.key}',
          portNegative: '$id/${negative.key}',
          voltage: vSource.voltage,
        ),
      );
    }

    // 2. 纯电阻实体：跳过电压源实体（其内阻与电压源 stamp 一起处理）。
    for (final (id, resistance) in world.query1<ResistanceComponent>()) {
      if (voltageEntityIds.contains(id)) continue;

      double r = resistance.resistance;

      final entity = world.getEntity(id);
      if (entity == null) continue;

      final switchComp = entity.get<SwitchComponent>();
      if (switchComp != null && switchComp.isOpen) {
        r = double.infinity;
      }

      final burnout = entity.get<BurnoutComponent>();
      if (burnout != null && burnout.destroyed) {
        r = double.infinity;
      }

      // 无穷大或非正值电阻 → 视为开路，不贡献矩阵 stamp。
      if (r.isInfinite || r <= 0) continue;

      final ports = entity.getAll<PortComponent>();
      if (ports.length < 2) continue;

      nodeStamps.add(
        NodeStamp(
          entityId: id,
          portA: '$id/${ports[0].key}',
          portB: '$id/${ports[1].key}',
          conductance: 1.0 / r,
        ),
      );
    }

    resWorld.setResource(
      StampsResource(nodeStamps: nodeStamps, voltageStamps: voltageStamps),
    );
  }
}
