/// ParameterDependencyAnalyzer —— 高级参数依赖分析工具
///
/// 在ParameterDependencyGraph基础上提供更丰富的分析功能：
/// 1. 环检测和环破坏建议
/// 2. 依赖图可视化数据生成
/// 3. 影响分析：修改一个参数会影响哪些其他参数
/// 4. 参数分组：基于依赖关系将参数分组
/// 5. 关键参数识别：找到依赖关系最多的参数
///
/// 主要用途：
/// - 调试参数依赖问题
/// - 优化实验参数设计
/// - 生成教学材料（参数关系图）
library;


import 'spec_validator_enhanced.dart';
import '../contracts/assembly.dart';

/// 环检测结果
class CycleDetectionResult {
  /// 检测到的环列表
  final List<List<String>> cycles;
  
  /// 环中涉及的参数集合
  final Set<String> cycleParams;
  
  /// 环破坏建议（如果环存在）
  final List<CycleBreakSuggestion> breakSuggestions;
  
  const CycleDetectionResult({
    required this.cycles,
    required this.cycleParams,
    required this.breakSuggestions,
  });
  
  bool get hasCycles => cycles.isNotEmpty;
  
  /// 环的数量
  int get cycleCount => cycles.length;
  
  /// 涉及环的参数数量
  int get cycleParamCount => cycleParams.length;
}

/// 环破坏建议
class CycleBreakSuggestion {
  /// 建议删除的依赖边（from -> to）
  final String fromParam;
  final String toParam;
  
  /// 建议理由
  final String reason;
  
  /// 环的索引（对应cycles中的位置）
  final int cycleIndex;
  
  /// 环破坏后的替代计算方法（如果有）
  final String? alternativeCalculation;
  
  const CycleBreakSuggestion({
    required this.fromParam,
    required this.toParam,
    required this.reason,
    required this.cycleIndex,
    this.alternativeCalculation,
  });
}

/// 影响分析结果
class ImpactAnalysisResult {
  /// 目标参数
  final String targetParam;
  
  /// 直接影响（第一层）的参数
  final Set<String> directImpact;
  
  /// 间接影响（通过多层传递）的参数
  final Set<String> indirectImpact;
  
  /// 总影响的参数数量
  int get totalImpactCount => directImpact.length + indirectImpact.length;
  
  /// 影响参数的分组（按影响程度）
  final Map<int, Set<String>> impactByLevel;
  
  const ImpactAnalysisResult({
    required this.targetParam,
    required this.directImpact,
    required this.indirectImpact,
    required this.impactByLevel,
  });
}

/// 参数分组结果
class ParameterGroupingResult {
  /// 参数分组（组内参数有依赖关系，组间无依赖）
  final List<Set<String>> groups;
  
  /// 每个分组的根参数（不依赖组内其他参数的参数）
  final Map<int, Set<String>> groupRoots;
  
  /// 每个分组的大小
  final Map<int, int> groupSizes;
  
  /// 是否所有参数都有分组
  bool get isComplete => groups.every((group) => group.isNotEmpty);
  
  const ParameterGroupingResult({
    required this.groups,
    required this.groupRoots,
    required this.groupSizes,
  });
}

/// 关键参数分析结果
class CriticalParameterResult {
  /// 按依赖数排序的参数
  final List<MapEntry<String, int>> sortedByDependencyCount;
  
  /// 最关键的参数（依赖数最多）
  String get mostCritical => sortedByDependencyCount.first.key;
  
  /// 最不关键的参数（依赖数最少）
  String get leastCritical => sortedByDependencyCount.last.key;
  
  /// 关键参数数量（前20%）
  Set<String> get topCriticalParams {
    final count = (sortedByDependencyCount.length * 0.2).ceil();
    return Set.from(sortedByDependencyCount.take(count).map((e) => e.key));
  }
  
  const CriticalParameterResult(this.sortedByDependencyCount);
}

/// 参数依赖分析器主类
class ParameterDependencyAnalyzer {
  final ParameterDependencyGraph dependencyGraph;
  
  ParameterDependencyAnalyzer(this.dependencyGraph);
  
  /// 执行环检测，返回详细结果和破坏建议
  CycleDetectionResult detectCyclesWithSuggestions() {
    final cycles = dependencyGraph.detectCycles();
    final cycleParams = <String>{};
    for (final cycle in cycles) {
      cycleParams.addAll(cycle);
    }
    
    final breakSuggestions = <CycleBreakSuggestion>[];
    
    for (var i = 0; i < cycles.length; i++) {
      final cycle = cycles[i];
      
      // 找出最短的边作为建议破坏点
      if (cycle.length >= 2) {
        final fromParam = cycle.last;
        final toParam = cycle.first;
        
        breakSuggestions.add(CycleBreakSuggestion(
          fromParam: fromParam,
          toParam: toParam,
          reason: 'This edge creates a direct cycle. Removing it will break the cycle by making $fromParam independent of $toParam.',
          cycleIndex: i,
          alternativeCalculation: 'Consider making $toParam a direct input or calculating $fromParam from other parameters.',
        ));
      }
    }
    
    return CycleDetectionResult(
      cycles: cycles,
      cycleParams: cycleParams,
      breakSuggestions: breakSuggestions,
    );
  }
  
  /// 分析参数修改的影响
  ImpactAnalysisResult analyzeImpact(String targetParam) {
    if (!dependencyGraph.allMetadata.containsKey(targetParam)) {
      throw ArgumentError('Parameter $targetParam not found in dependency graph');
    }
    
    // 直接依赖（目标参数依赖的）
    final directDeps = dependencyGraph.getDirectDependencies(targetParam);
    
    // 间接影响（通过多层传递）
    final indirectImpact = <String>{};
    final impactByLevel = <int, Set<String>>{};
    
    // 使用BFS分析影响
    final visited = <String>{};
    final queue = <(String, int)>[(targetParam, 0)];
    
    while (queue.isNotEmpty) {
      final (param, level) = queue.removeAt(0);
      if (visited.contains(param)) continue;
      
      visited.add(param);
      
      // 获取依赖此参数的其他参数（逆邻接表）
      final dependents = _getDependents(param);
      for (final dependent in dependents) {
        if (dependent != targetParam && !visited.contains(dependent)) {
          indirectImpact.add(dependent);
          impactByLevel.putIfAbsent(level + 1, () => {}).add(dependent);
          queue.add((dependent, level + 1));
        }
      }
    }
    
    return ImpactAnalysisResult(
      targetParam: targetParam,
      directImpact: directDeps,
      indirectImpact: indirectImpact,
      impactByLevel: impactByLevel,
    );
  }
  
  /// 将参数按依赖关系分组（强连通分量）
  ParameterGroupingResult groupParameters() {
    // 使用Kosaraju算法找强连通分量
    final components = _findStronglyConnectedComponents();
    
    final groupRoots = <int, Set<String>>{};
    final groupSizes = <int, int>{};
    
    for (var i = 0; i < components.length; i++) {
      final component = components[i];
      
      // 找出组内的根参数（没有内部依赖的）
      final roots = <String>{};
      for (final param in component) {
        // 检查此参数是否只依赖组外参数或没有依赖
        final deps = dependencyGraph.getDirectDependencies(param);
        if (deps.isEmpty || deps.any((dep) => !component.contains(dep))) {
          roots.add(param);
        }
      }
      
      groupRoots[i] = roots;
      groupSizes[i] = component.length;
    }
    
    return ParameterGroupingResult(
      groups: components,
      groupRoots: groupRoots,
      groupSizes: groupSizes,
    );
  }
  
  /// 分析关键参数（依赖数最多的）
  CriticalParameterResult analyzeCriticalParameters() {
    final dependencyCounts = <String, int>{};
    
    for (final param in dependencyGraph.allMetadata.keys) {
      // 统计此参数被多少个Derived参数依赖
      final dependents = _getDependents(param).length;
      dependencyCounts[param] = dependents;
    }
    
    final sorted = dependencyCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    
    return CriticalParameterResult(sorted);
  }
  
  /// 生成依赖图的可视化数据（用于Mermaid等）
  Map<String, dynamic> generateVisualizationData() {
    final nodes = <Map<String, dynamic>>[];
    final edges = <Map<String, dynamic>>[];
    
    for (final param in dependencyGraph.allMetadata.keys) {
      final metadata = dependencyGraph.allMetadata[param]!;
      
      nodes.add({
        'id': param,
        'label': '${metadata.name} ($param)',
        'type': metadata.classification.name,
        'group': metadata.isIntrinsic ? 'intrinsic' : 'derived',
        'unit': metadata.unit,
      });
      
      for (final dep in dependencyGraph.getDirectDependencies(param)) {
        edges.add({
          'from': dep,
          'to': param,
          'label': 'depends on',
        });
      }
    }
    
    return {
      'nodes': nodes,
      'edges': edges,
      'metadata': {
        'totalNodes': nodes.length,
        'totalEdges': edges.length,
        'intrinsicCount': nodes.where((n) => n['type'] == 'intrinsic').length,
        'derivedCount': nodes.where((n) => n['type'] == 'derived').length,
      },
    };
  }
  
  /// 生成Mermaid图代码
  String generateMermaidDiagram() {
    final buffer = StringBuffer()
      ..writeln('graph TD')
      ..writeln('  %% 参数依赖图 - 自动生成')
      ..writeln('  classDef intrinsic fill:#e1f5fe,stroke:#0288d1')
      ..writeln('  classDef derived fill:#f3e5f5,stroke:#7b1fa2');
    
    // 先定义节点
    for (final param in dependencyGraph.allMetadata.keys) {
      final metadata = dependencyGraph.allMetadata[param]!;
      final classType = metadata.isIntrinsic ? 'intrinsic' : 'derived';
      buffer.writeln('  $param[${metadata.name} ($param) ${metadata.unit}]');
      buffer.writeln('  class $param $classType');
    }
    
    // 再定义边
    for (final param in dependencyGraph.allMetadata.keys) {
      for (final dep in dependencyGraph.getDirectDependencies(param)) {
        buffer.writeln('  $dep --> $param');
      }
    }
    
    return buffer.toString();
  }
  
  // === 私有方法 ===
  
  /// 获取依赖此参数的所有参数
  Set<String> _getDependents(String param) {
    // 从逆邻接表获取（已存在于dependencyGraph中）
    // 需要从所有Derived参数中查找
    final result = <String>{};
    
    for (final key in dependencyGraph.allMetadata.keys) {
      final deps = dependencyGraph.getDirectDependencies(key);
      if (deps.contains(param)) {
        result.add(key);
      }
    }
    
    return result;
  }
  
  /// 找强连通分量（Kosaraju算法）
  List<Set<String>> _findStronglyConnectedComponents() {
    final visited = <String, bool>{};
    final order = <String>[];
    
    // 第一次DFS（获取后序顺序）
    void dfs1(String node) {
      visited[node] = true;
      for (final neighbor in dependencyGraph.getDirectDependencies(node)) {
        if (visited[neighbor] != true) {
          dfs1(neighbor);
        }
      }
      order.add(node);
    }
    
    for (final node in dependencyGraph.allMetadata.keys) {
      if (visited[node] != true) {
        dfs1(node);
      }
    }
    
    // 构建转置图
    final transposed = <String, Set<String>>{};
    for (final node in dependencyGraph.allMetadata.keys) {
      transposed[node] = {};
    }
    for (final node in dependencyGraph.allMetadata.keys) {
      for (final neighbor in dependencyGraph.getDirectDependencies(node)) {
        transposed[neighbor]!.add(node);
      }
    }
    
    // 第二次DFS（按反向后序）
    final components = <Set<String>>[];
    visited.clear();
    
    void dfs2(String node, Set<String> component) {
      visited[node] = true;
      component.add(node);
      for (final neighbor in transposed[node]!) {
        if (visited[neighbor] != true) {
          dfs2(neighbor, component);
        }
      }
    }
    
    for (var i = order.length - 1; i >= 0; i--) {
      final node = order[i];
      if (visited[node] != true) {
        final component = <String>{};
        dfs2(node, component);
        components.add(component);
      }
    }
    
    return components;
  }
}

/// 分析器工具类（静态方法）
class DependencyAnalysisUtil {
  /// 从AssemblySpec和元数据创建分析器
  static ParameterDependencyAnalyzer createFromSpec(
    AssemblySpec spec,
    Map<String, ParameterMetadata> metadata,
  ) {
    final graph = ParameterDependencyGraph(metadata);
    return ParameterDependencyAnalyzer(graph);
  }
  
  /// 检测是否有Derived参数缺少依赖定义
  static List<String> findDerivedParamsWithoutDependencies(
    Map<String, ParameterMetadata> metadata,
  ) {
    final result = <String>[];
    for (final entry in metadata.entries) {
      if (entry.value.isDerived && !entry.value.hasDependencies) {
        result.add(entry.key);
      }
    }
    return result;
  }
  
  /// 检测是否有Intrinsic参数被错误地标记为Derived
  static List<String> findIntrinsicParamsMarkedAsDerived(
    Map<String, ParameterMetadata> metadata,
  ) {
    final result = <String>[];
    for (final entry in metadata.entries) {
      if (entry.value.isDerived) {
        // 检查是否有其他参数依赖此参数（如果是Derived应该被其他参数依赖）
        bool isDependent = false;
        for (final other in metadata.entries) {
          if (other.value.isDerived && other.value.dependsOn.contains(entry.key)) {
            isDependent = true;
            break;
          }
        }
        
        if (!isDependent) {
          result.add(entry.key);
        }
      }
    }
    return result;
  }
  
  /// 计算参数复杂度的简单指标
  static double computeParameterComplexity(
    Map<String, ParameterMetadata> metadata,
  ) {
    if (metadata.isEmpty) return 0.0;
    
    final derivedCount = metadata.values.where((m) => m.isDerived).length;
    final totalCount = metadata.length;
    
    // 计算平均依赖深度
    var totalDepth = 0;
    for (final param in metadata.keys) {
      // 简单计算：计算依赖链长度
      final depth = _calculateDependencyDepth(param, metadata, {});
      totalDepth += depth;
    }
    
    final derivedRatio = derivedCount / totalCount;
    final avgDepth = totalDepth / totalCount;
    
    // 复杂度 = derived比例 * 平均深度（缩放）
    return derivedRatio * avgDepth;
  }
  
  static int _calculateDependencyDepth(
    String param,
    Map<String, ParameterMetadata> metadata,
    Set<String> visited,
  ) {
    if (visited.contains(param)) return 0;
    visited.add(param);
    
    final paramMeta = metadata[param];
    if (paramMeta == null || !paramMeta.isDerived || paramMeta.dependsOn.isEmpty) {
      return 0;
    }
    
    var maxDepth = 0;
    for (final dep in paramMeta.dependsOn) {
      final depth = _calculateDependencyDepth(dep, metadata, visited) + 1;
      if (depth > maxDepth) maxDepth = depth;
    }
    
    return maxDepth;
  }
}