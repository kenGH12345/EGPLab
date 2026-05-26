import '../../../core/ecs/ecs_system.dart';
import '../../../core/ecs/ecs_world.dart';
import 'connection_system.dart';
import 'stamp_system.dart';

/// MNA 矩阵资源 —— [MnaSystem] 输出，[GaussSolveSystem] 消费。
///
/// 矩阵布局（标准 Modified Nodal Analysis）：
/// ```
///   ┌─────────────┬───────────┐
///   │   G  (n×n)  │  B  (n×m) │   左侧 = 节点电导，右上 = 电压源耦合
///   ├─────────────┼───────────┤
///   │ B^T  (m×n)  │  D  (m×m) │   下方 = 电压源约束行
///   └─────────────┴───────────┘
/// ```
/// 增广列存放右端项 [I 向量(n) ; e 向量(m)]。
///
/// 解向量 x 长度 (n+m)：
/// - x[0..n-1]    = 节点电压 V
/// - x[n..n+m-1]  = 电压源支路电流 I_vs
class MatrixResource {
  /// 增广矩阵 (n+m) × (n+m+1)。最后一列是右端项 b。
  final List<List<double>> matrix;

  /// 节点数（不含地节点）。
  final int n;

  /// 电压源数（独立电流变量数）。
  final int m;

  /// 节点 ID 字符串（等电位代表）→ 矩阵索引（0..n-1）。
  final Map<String, int> nodeIndex;

  /// 电压源实体 ID 列表，索引对应 x[n..n+m-1] 的顺序。
  final List<int> voltageSourceIds;

  const MatrixResource({
    required this.matrix,
    required this.n,
    required this.m,
    required this.nodeIndex,
    required this.voltageSourceIds,
  });

  factory MatrixResource.empty() => const MatrixResource(
    matrix: [],
    n: 0,
    m: 0,
    nodeIndex: {},
    voltageSourceIds: [],
  );

  bool get isEmpty => matrix.isEmpty || (n == 0 && m == 0);
}

/// 真正的 MNA（Modified Nodal Analysis）矩阵装配系统。
///
/// 阶段：[SystemStage.solver]，依赖 [StampsResource] 和 [PortNodeMapResource]。
///
/// 与旧 MatrixBuildSystem 的关键区别：
/// - 电压源不再用伪欧姆等效（gLarge=1e6）近似，
///   而是扩展矩阵新增独立电流变量 + 约束行。
/// - 数值稳定性显著提升（无大数相减误差）。
class MnaSystem extends EcsSystem {
  MnaSystem();

  @override
  SystemStage get stage => SystemStage.solver;

  @override
  Set<String> get after => {'StampSystem'};

  @override
  void update(EcsWorld world, {double dt = 0.0}) {
    if (world is! EcsResource) return;
    final resWorld = world;

    final stamps = resWorld.getResource<StampsResource>();
    final portMap = resWorld.getResource<PortNodeMapResource>();

    if (stamps == null || portMap == null) {
      resWorld.setResource(MatrixResource.empty());
      return;
    }

    // 1. 构建节点索引（按等电位代表去重，跳过地节点）。
    final nodeIndex = <String, int>{};
    // 把 portMap.portToNode 直接当作 portId → matrix index（已经过 ConnectionSystem 处理）。
    final portToMatrixIndex = portMap.portToNode;

    // 2. 矩阵尺寸。
    final n = portMap.activeNodes.length;
    final m = stamps.voltageStamps.length;
    final size = n + m;

    if (size == 0) {
      resWorld.setResource(MatrixResource.empty());
      return;
    }

    // 增广矩阵 (size × (size+1))。
    final mat = List.generate(size, (_) => List.filled(size + 1, 0.0));

    // 3. 装配电导 stamp（左上块 G）。
    for (final s in stamps.nodeStamps) {
      final i = portToMatrixIndex[s.portA];
      final j = portToMatrixIndex[s.portB];
      _stampG(mat, i, j, s.conductance, n);
    }

    // 4. 装配电压源 stamp（B / B^T / e 向量）。
    final vsIds = <int>[];
    for (var k = 0; k < stamps.voltageStamps.length; k++) {
      final vs = stamps.voltageStamps[k];
      vsIds.add(vs.entityId);

      final iPos = portToMatrixIndex[vs.portPositive];
      final iNeg = portToMatrixIndex[vs.portNegative];
      final row = n + k; // 电压源约束行/列
      final col = n + k;

      // B 矩阵：节点行 × 电压源列。
      // 正端口节点出现 +1，负端口节点出现 -1。
      if (iPos != null) {
        mat[iPos][col] += 1.0;
        mat[row][iPos] += 1.0;
      }
      if (iNeg != null) {
        mat[iNeg][col] -= 1.0;
        mat[row][iNeg] -= 1.0;
      }

      // 右端项 e 向量：电压源行的 b 值 = 电动势。
      mat[row][size] += vs.voltage;
    }

    // 5. nodeIndex 映射输出（仅供调试/下游可视化使用）。
    for (var i = 0; i < portMap.activeNodes.length; i++) {
      nodeIndex[portMap.activeNodes[i]] = i;
    }

    resWorld.setResource(
      MatrixResource(
        matrix: mat,
        n: n,
        m: m,
        nodeIndex: nodeIndex,
        voltageSourceIds: vsIds,
      ),
    );
  }

  /// 把电导 g 装配到节点 i, j 之间。
  /// 处理 i 或 j 为 null（连接到地节点）的退化情况。
  void _stampG(List<List<double>> mat, int? i, int? j, double g, int n) {
    if (i != null && i < n) {
      mat[i][i] += g;
    }
    if (j != null && j < n) {
      mat[j][j] += g;
    }
    if (i != null && j != null && i < n && j < n) {
      mat[i][j] -= g;
      mat[j][i] -= g;
    }
  }
}
