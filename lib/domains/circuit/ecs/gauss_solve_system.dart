import '../../../core/ecs/ecs_system.dart';
import '../../../core/ecs/ecs_world.dart';
import 'connection_system.dart';
import 'mna_system.dart';
import 'stamp_system.dart';

/// 求解结果资源 —— [GaussSolveSystem] 输出，供 UI 与后处理系统消费。
class SolveResultResource {
  /// 节点电压数组（与活跃节点一一对应，长度 = MatrixResource.n）。
  final List<double> voltages;

  /// 完整节点电压映射（含地节点 = 0V）。
  /// key = 等电位代表节点 ID，value = 电压（V）。
  final Map<String, double> nodeVoltages;

  /// 每个元件的求解结果：实体 ID → (电压, 电流, 功率)。
  final Map<int, ({double voltage, double current, double power})> perComponent;

  const SolveResultResource({
    required this.voltages,
    required this.nodeVoltages,
    required this.perComponent,
  });

  factory SolveResultResource.empty() => const SolveResultResource(
    voltages: [],
    nodeVoltages: {},
    perComponent: {},
  );
}

/// 高斯-约旦消元求解器 —— 求解扩展 MNA 矩阵 Ax = b，
/// 并计算每个元件的端电压、电流、功率。
///
/// 阶段：[SystemStage.solver]，在 [MnaSystem] 之后。
class GaussSolveSystem extends EcsSystem {
  GaussSolveSystem();

  @override
  SystemStage get stage => SystemStage.solver;

  @override
  Set<String> get after => {'MnaSystem'};

  @override
  void update(EcsWorld world, {double dt = 0.0}) {
    if (world is! EcsResource) return;
    final resWorld = world;

    final mat = resWorld.getResource<MatrixResource>();
    final stamps = resWorld.getResource<StampsResource>();
    final portMap = resWorld.getResource<PortNodeMapResource>();

    if (mat == null || mat.isEmpty || portMap == null) {
      resWorld.setResource(SolveResultResource.empty());
      return;
    }

    final size = mat.n + mat.m;
    final solution = _gaussJordan(mat.matrix, size);
    if (solution == null) {
      resWorld.setResource(SolveResultResource.empty());
      return;
    }

    // 节点电压向量（前 n 项）。
    final voltages = solution.sublist(0, mat.n);

    // 完整节点电压映射（含地节点 0V）。
    final nodeVoltages = <String, double>{portMap.groundNode: 0.0};
    for (var i = 0; i < portMap.activeNodes.length; i++) {
      nodeVoltages[portMap.activeNodes[i]] = voltages[i];
    }

    // 电压源支路电流（后 m 项）。
    final vsCurrents = <int, double>{};
    for (var k = 0; k < mat.m; k++) {
      vsCurrents[mat.voltageSourceIds[k]] = solution[mat.n + k];
    }

    // 每元件结果：电阻类元件 V/I/P + 电压源 V/I/P。
    final perComponent =
        <int, ({double voltage, double current, double power})>{};

    if (stamps != null) {
      for (final ns in stamps.nodeStamps) {
        final vA = _voltageOf(ns.portA, portMap, nodeVoltages);
        final vB = _voltageOf(ns.portB, portMap, nodeVoltages);
        final v = vA - vB;
        final i = v * ns.conductance;
        perComponent[ns.entityId] = (voltage: v, current: i, power: v * i);
      }

      for (final vs in stamps.voltageStamps) {
        final vP = _voltageOf(vs.portPositive, portMap, nodeVoltages);
        final vN = _voltageOf(vs.portNegative, portMap, nodeVoltages);
        final v = vP - vN;
        final i = vsCurrents[vs.entityId] ?? 0.0;
        perComponent[vs.entityId] = (voltage: v, current: i, power: v * i);
      }
    }

    resWorld.setResource(
      SolveResultResource(
        voltages: voltages,
        nodeVoltages: nodeVoltages,
        perComponent: perComponent,
      ),
    );
  }

  /// 通过 portId 查找该端口所连节点的电压。
  /// 端口若不在 portToNode 映射中，则视为接地（0V）。
  double _voltageOf(
    String portId,
    PortNodeMapResource portMap,
    Map<String, double> nodeVoltages,
  ) {
    final idx = portMap.portToNode[portId];
    if (idx == null || idx >= portMap.activeNodes.length) {
      return 0.0; // 地节点
    }
    return nodeVoltages[portMap.activeNodes[idx]] ?? 0.0;
  }

  /// 高斯-约旦消元，含部分主元选取。
  /// 矩阵尺寸 size × (size+1)，最后一列为右端项。
  /// 返回长度为 size 的解向量；矩阵奇异时返回 null。
  List<double>? _gaussJordan(List<List<double>> A, int size) {
    if (size == 0) return null;

    // 工作副本，避免破坏输入矩阵。
    final aug = List.generate(size, (i) => List<double>.from(A[i]));

    for (var col = 0; col < size; col++) {
      // 部分主元。
      var maxRow = col;
      var maxVal = aug[col][col].abs();
      for (var row = col + 1; row < size; row++) {
        if (aug[row][col].abs() > maxVal) {
          maxVal = aug[row][col].abs();
          maxRow = row;
        }
      }

      if (maxVal < 1e-12) return null; // 矩阵奇异

      if (maxRow != col) {
        final temp = aug[col];
        aug[col] = aug[maxRow];
        aug[maxRow] = temp;
      }

      final pivot = aug[col][col];
      for (var j = col; j <= size; j++) {
        aug[col][j] /= pivot;
      }

      for (var row = 0; row < size; row++) {
        if (row == col) continue;
        final factor = aug[row][col];
        if (factor.abs() > 1e-15) {
          for (var j = col; j <= size; j++) {
            aug[row][j] -= factor * aug[col][j];
          }
        }
      }
    }

    return List.generate(size, (i) => aug[i][size]);
  }
}

/// 简单形状别名，避免破坏旧代码引用。
typedef Solution = SolveResultResource;
