/// EgpspaceRenderSnapshot —— 渲染快照接口
///
/// 四层架构的第四层：渲染转换层（Render Transformation Layer）
/// 设计目标：实现§4.5.5 EGPSpace模式，彻底分离描述与渲染。
///
/// 主要功能：
/// 1. 描述/渲染分离：SolverState包含物理描述，RenderSnapshot包含渲染信息
/// 2. 原子化绘图（§4.5.4）：Canvas只做一件事——按给定坐标和状态绘制
/// 3. 元件化绘制（§4.5.4.4）：一个CustomPainter只绘制一种物理元件
/// 4. 渲染性能优化：支持差异检测、批量绘制、GPU加速
///
/// 设计参考：
/// - §4.5.5 EGPSpace模式：描述场景与渲染场景彻底分离
/// - §4.5.4 原子化绘图：Canvas不包含物理计算
/// - §4.5.4.4 元件化绘制：物理元件分发绘制
library;

import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../mechanics/mechanics_state.dart';
import '../contracts/domain.dart';
// IExperimentComponent接口可能在其他文件中，暂时使用Object作为占位符

/// 渲染元件类型
///
/// 每个物理元件对应一种渲染元件，实现元件化绘制（§4.5.4.4）。
enum RenderElementType {
  /// 刚体（形状：矩形、圆形等）
  rigidBody,
  
  /// 流体（形状：不规则，可流动）
  fluid,
  
  /// 连接器（弹簧、杆、绳等）
  connector,
  
  /// 约束（固定点、铰链等）
  constraint,
  
  /// 力矢量（箭头表示力的大小和方向）
  forceVector,
  
  /// 文本标签
  textLabel,
  
  /// 网格或坐标轴
  gridAxis,
  
  /// 背景元素
  background,
}

/// 渲染元件——物理元件的渲染表示
///
/// 遵循§4.5.4.4元件化绘制：一个CustomPainter只绘制一种元件。
abstract class RenderElement {
  /// 元件类型
  RenderElementType get type;
  
  /// 元件唯一标识符
  String get id;
  
  /// 渲染边界框（用于优化和裁剪）
  Rect get bounds;
  
  /// 渲染深度（z-order）
  int get zIndex;
  
  /// 是否可见
  bool get visible;
  
  /// 绘制元件到Canvas
  ///
  /// 实现原子化绘图（§4.5.4）：Canvas只做一件事——按给定坐标和状态绘制。
  void paint(Canvas canvas, PaintContext context);
  
  /// 命中测试（用于交互）
  bool hitTest(Offset point);
  
  /// 获取交互热点区域（如果有）
  List<Rect> getHotspots();
  
  /// 获取元数据（用于调试和导出）
  Map<String, dynamic> toJson();
  
  @override
  String toString() {
    return 'RenderElement($type:$id, bounds: $bounds, z: $zIndex)';
  }
}

/// 绘图上下文
class PaintContext {
  /// Canvas大小
  final Size canvasSize;
  
  /// 缩放比例（世界坐标 -> 屏幕坐标）
  final double scale;
  
  /// 视口偏移（世界坐标系原点在屏幕上的位置）
  final Offset viewportOffset;
  
  /// 当前时间（用于动画）
  final Duration currentTime;
  
  /// 渲染选项
  final RenderOptions options;
  
  /// 颜色调色板
  final ColorPalette palette;
  
  /// 是否调试模式
  final bool debug;
  
  const PaintContext({
    required this.canvasSize,
    this.scale = 1.0,
    this.viewportOffset = Offset.zero,
    this.currentTime = Duration.zero,
    this.options = const RenderOptions(),
    this.palette = const ColorPalette(),
    this.debug = false,
  });
  
  /// 世界坐标 -> 屏幕坐标转换
  Offset worldToScreen(Offset worldPoint) {
    return worldPoint * scale + viewportOffset;
  }
  
  /// 屏幕坐标 -> 世界坐标转换
  Offset screenToWorld(Offset screenPoint) {
    return (screenPoint - viewportOffset) / scale;
  }
  
  /// 世界尺寸 -> 屏幕尺寸转换
  double worldSizeToScreen(double worldSize) {
    return worldSize * scale;
  }
}

/// 渲染选项
class RenderOptions {
  /// 是否显示网格
  final bool showGrid;
  
  /// 是否显示力矢量
  final bool showForceVectors;
  
  /// 是否显示坐标轴
  final bool showAxes;
  
  /// 是否显示标签
  final bool showLabels;
  
  /// 是否显示边界框（调试）
  final bool showBounds;
  
  /// 是否显示碰撞区域
  final bool showCollisionAreas;
  
  /// 是否使用抗锯齿
  final bool antialias;
  
  /// 渲染质量：low/medium/high
  final RenderQuality quality;
  
  /// 动画帧率（fps）
  final int frameRate;
  
  /// 是否启用硬件加速（如果支持）
  final bool hardwareAcceleration;
  
  const RenderOptions({
    this.showGrid = true,
    this.showForceVectors = false,
    this.showAxes = false,
    this.showLabels = true,
    this.showBounds = false,
    this.showCollisionAreas = false,
    this.antialias = true,
    this.quality = RenderQuality.medium,
    this.frameRate = 60,
    this.hardwareAcceleration = true,
  });
  
  /// 复制并更新选项
  RenderOptions copyWith({
    bool? showGrid,
    bool? showForceVectors,
    bool? showAxes,
    bool? showLabels,
    bool? showBounds,
    bool? showCollisionAreas,
    bool? antialias,
    RenderQuality? quality,
    int? frameRate,
    bool? hardwareAcceleration,
  }) {
    return RenderOptions(
      showGrid: showGrid ?? this.showGrid,
      showForceVectors: showForceVectors ?? this.showForceVectors,
      showAxes: showAxes ?? this.showAxes,
      showLabels: showLabels ?? this.showLabels,
      showBounds: showBounds ?? this.showBounds,
      showCollisionAreas: showCollisionAreas ?? this.showCollisionAreas,
      antialias: antialias ?? this.antialias,
      quality: quality ?? this.quality,
      frameRate: frameRate ?? this.frameRate,
      hardwareAcceleration: hardwareAcceleration ?? this.hardwareAcceleration,
    );
  }
  
  @override
  String toString() {
    return 'RenderOptions(grid: $showGrid, forces: $showForceVectors, labels: $showLabels, quality: $quality)';
  }
}

/// 渲染质量枚举
enum RenderQuality {
  low,
  medium,
  high,
  ultra,
}

/// 颜色调色板
class ColorPalette {
  /// 背景色
  final Color backgroundColor;
  
  /// 网格色
  final Color gridColor;
  
  /// 刚体颜色
  final Color rigidBodyColor;
  
  /// 流体颜色
  final Color fluidColor;
  
  /// 连接器颜色
  final Color connectorColor;
  
  /// 约束颜色
  final Color constraintColor;
  
  /// 力矢量颜色
  final Color forceVectorColor;
  
  /// 文本标签颜色
  final Color textLabelColor;
  
  /// 高亮颜色
  final Color highlightColor;
  
  /// 警告颜色
  final Color warningColor;
  
  /// 错误颜色
  final Color errorColor;
  
  const ColorPalette({
    this.backgroundColor = Colors.white,
    this.gridColor = Colors.grey,
    this.rigidBodyColor = Colors.blue,
    this.fluidColor = Colors.lightBlue,
    this.connectorColor = Colors.green,
    this.constraintColor = Colors.purple,
    this.forceVectorColor = Colors.red,
    this.textLabelColor = Colors.black,
    this.highlightColor = Colors.orange,
    this.warningColor = Colors.yellow,
    this.errorColor = Colors.red,
  });
  
  /// 获取指定类型的颜色
  Color getColorForType(RenderElementType type) {
    switch (type) {
      case RenderElementType.rigidBody:
        return rigidBodyColor;
      case RenderElementType.fluid:
        return fluidColor;
      case RenderElementType.connector:
        return connectorColor;
      case RenderElementType.constraint:
        return constraintColor;
      case RenderElementType.forceVector:
        return forceVectorColor;
      case RenderElementType.textLabel:
        return textLabelColor;
      case RenderElementType.gridAxis:
        return gridColor;
      case RenderElementType.background:
        return backgroundColor;
    }
  }
  
  @override
  String toString() {
    return 'ColorPalette(bg: $backgroundColor, grid: $gridColor, rigid: $rigidBodyColor)';
  }
}

/// 渲染快照——物理场景的渲染表示
///
/// 遵循§4.5.5 EGPSpace模式：
/// - 输入：SolverState（物理描述）
/// - 输出：RenderSnapshot（渲染描述）
/// - Canvas只消费RenderSnapshot，不进行物理计算
class RenderSnapshot {
  /// 快照ID（唯一标识）
  final String id;
  
  /// 快照时间戳（对应SolverState的时间）
  final Duration timestamp;
  
  /// 渲染元件列表（按z-index排序）
  final List<RenderElement> elements;
  
  /// 渲染边界（所有元件的联合边界）
  final Rect boundingBox;
  
  /// 渲染选项
  final RenderOptions options;
  
  /// 颜色调色板
  final ColorPalette palette;
  
  /// 元数据（性能统计、调试信息等）
  final Map<String, dynamic> metadata;
  
  /// 构造函数
  const RenderSnapshot({
    required this.id,
    required this.timestamp,
    required this.elements,
    required this.boundingBox,
    this.options = const RenderOptions(),
    this.palette = const ColorPalette(),
    this.metadata = const {},
  });
  
  /// 创建空的渲染快照
  factory RenderSnapshot.empty() {
    return RenderSnapshot(
      id: 'empty',
      timestamp: Duration.zero,
      elements: [],
      boundingBox: Rect.zero,
    );
  }
  
  /// 是否为空快照
  bool get isEmpty => elements.isEmpty;
  
  /// 元素数量
  int get elementCount => elements.length;
  
  /// 获取指定类型的元件
  List<RenderElement> getElementsByType(RenderElementType type) {
    return elements.where((element) => element.type == type).toList();
  }
  
  /// 获取可视元件列表（过滤掉不可见的）
  List<RenderElement> get visibleElements => elements.where((element) => element.visible).toList();
  
  /// 绘制整个快照到Canvas
  void paint(Canvas canvas, PaintContext context) {
    // 按z-index排序
    final sortedElements = List<RenderElement>.from(elements)
      ..sort((a, b) => a.zIndex.compareTo(b.zIndex));
    
    for (final element in sortedElements) {
      if (element.visible) {
        element.paint(canvas, context);
      }
    }
    
    // 调试：绘制边界框
    if (context.debug) {
      final paint = Paint()
        ..color = Color.fromARGB(77, 255, 0, 0)  // 红色，30%透明度
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0;
      canvas.drawRect(boundingBox, paint);
    }
  }
  
  /// 命中测试（哪个元件在指定位置）
  RenderElement? hitTest(Offset point) {
    // 反向遍历（z-index高的在前）
    final reversedElements = List<RenderElement>.from(elements.reversed);
    for (final element in reversedElements) {
      if (element.visible && element.hitTest(point)) {
        return element;
      }
    }
    return null;
  }
  
  /// 获取所有交互热点
  List<Rect> getAllHotspots() {
    final hotspots = <Rect>[];
    for (final element in elements) {
      if (element.visible) {
        hotspots.addAll(element.getHotspots());
      }
    }
    return hotspots;
  }
  
  /// 转换为JSON（用于导出和调试）
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'timestamp': timestamp.inMilliseconds,
      'elementCount': elementCount,
      'boundingBox': {
        'left': boundingBox.left,
        'top': boundingBox.top,
        'right': boundingBox.right,
        'bottom': boundingBox.bottom,
        'width': boundingBox.width,
        'height': boundingBox.height,
      },
      'options': options.toString(),
      'metadata': metadata,
    };
  }
  
  /// 差异计算（与前一个快照比较）
  RenderDelta diff(RenderSnapshot previous) {
    final added = <RenderElement>[];
    final removed = <RenderElement>[];
    final changed = <RenderElement>[];
    
    final prevIds = previous.elements.map((e) => e.id).toSet();
    final currIds = elements.map((e) => e.id).toSet();
    
    // 新增元件
    for (final element in elements) {
      if (!prevIds.contains(element.id)) {
        added.add(element);
      }
    }
    
    // 删除元件
    for (final element in previous.elements) {
      if (!currIds.contains(element.id)) {
        removed.add(element);
      }
    }
    
    // TODO: 更智能的变化检测（比较属性）
    // 目前假设ID相同的元件不变
    
    return RenderDelta(
      added: added,
      removed: removed,
      changed: changed,
      timestamp: timestamp,
    );
  }
  
  @override
  String toString() {
    return 'RenderSnapshot($id, time: ${timestamp.inMilliseconds}ms, elements: $elementCount, bounds: $boundingBox)';
  }
}

/// 渲染差异
class RenderDelta {
  /// 新增元件
  final List<RenderElement> added;
  
  /// 删除元件
  final List<RenderElement> removed;
  
  /// 变化元件
  final List<RenderElement> changed;
  
  /// 差异时间戳
  final Duration timestamp;
  
  /// 构造函数
  const RenderDelta({
    this.added = const [],
    this.removed = const [],
    this.changed = const [],
    required this.timestamp,
  });
  
  /// 是否有变化
  bool get hasChanges => added.isNotEmpty || removed.isNotEmpty || changed.isNotEmpty;
  
  /// 总变化数量
  int get totalChanges => added.length + removed.length + changed.length;
  
  @override
  String toString() {
    return 'RenderDelta(+${added.length}, -${removed.length}, ~${changed.length})';
  }
}

/// EgpspaceRenderSnapshot接口
///
/// 主要功能：
/// 1. 将SolverState转换为RenderSnapshot（§4.5.5）
/// 2. 支持原子化绘图（§4.5.4）
/// 3. 支持元件化绘制（§4.5.4.4）
/// 4. 渲染性能优化（差异检测、批量绘制）
///
/// 向后兼容：所有现有RenderSnapshot生成需求。
abstract class EgpspaceRenderSnapshot {
  /// 创建渲染快照
  ///
  /// @param state 物理状态（包含所有元件的位置、速度等信息）
  /// @param domain 实验域（提供渲染规则）
  /// [options] 渲染选项
  /// [palette] 颜色调色板
  /// 返回渲染快照，包含所有渲染元件
  RenderSnapshot generateSnapshot(
    MechanicsState state,
    IDomain domain,
    {RenderOptions? options,
    ColorPalette? palette,
  });
  
  /// 批量生成快照（用于动画）
  ///
  /// [states] 状态序列
  /// [domain] 实验域
  /// [options] 渲染选项
  /// [palette] 颜色调色板
  /// 返回快照序列，支持增量生成
  List<RenderSnapshot> generateSnapshots(
    List<MechanicsState> states,
    IDomain domain,
    {RenderOptions? options,
    ColorPalette? palette,
    bool incremental = true,
  });
  
  /// 生成差异快照（性能优化）
  ///
  /// 基于前一个快照生成差异更新，用于实时渲染。
  RenderSnapshot generateDeltaSnapshot(
    MechanicsState currentState,
    MechanicsState previousState,
    RenderSnapshot previousSnapshot,
    IDomain domain,
    {RenderOptions? options,
    ColorPalette? palette,
  });
  
  /// 验证EGPSpace合规性（§4.5.5）
  ///
  /// 检查生成的快照是否符合EGPSpace模式要求。
  List<String> validateEgpspaceCompliance(RenderSnapshot snapshot, IDomain domain);
  
  /// 验证原子化绘图合规性（§4.5.4）
  ///
  /// 检查每个RenderElement是否符合原子化绘图要求。
  List<String> validateAtomicPaintingCompliance(RenderSnapshot snapshot);
  
  /// 验证元件化绘制合规性（§4.5.4.4）
  ///
  /// 检查是否每个物理元件都对应独立的RenderElement。
  List<String> validateElementalRenderingCompliance(RenderSnapshot snapshot, MechanicsState state);
  
  /// 性能分析
  ///
  /// 返回生成快照的性能统计。
  PerformanceStats analyzePerformance(
    List<MechanicsState> states,
    IDomain domain,
  );
  
  /// 注册元件渲染器（用于扩展）
  ///
  /// [componentType] 组件类型
  /// [renderer] 渲染器函数：Component 转换为 List&lt;RenderElement&gt;
  void registerRenderer(
    String componentType,
    List<RenderElement> Function(Object component, PaintContext context) renderer,
  );
  
  /// 获取支持的组件类型列表
  List<String> getSupportedComponentTypes();
  
  /// 导出快照（用于保存和分享）
  ///
  /// 将RenderSnapshot导出为可序列化的格式。
  Future<Uint8List> exportSnapshot(RenderSnapshot snapshot, {String format = 'json'});
  
  /// 导入快照（从文件或数据）
  Future<RenderSnapshot> importSnapshot(Uint8List data, {String format = 'json'});
  
  @override
  String toString() {
    return 'EgpspaceRenderSnapshot(supported types: ${getSupportedComponentTypes().length})';
  }
}

/// 性能统计
class PerformanceStats {
  /// 总生成时间（毫秒）
  final int totalGenerationTimeMs;
  
  /// 平均每帧生成时间（毫秒）
  final double avgFrameTimeMs;
  
  /// 总生成快照数
  final int totalSnapshotsGenerated;
  
  /// 平均元件数
  final double avgElementsPerSnapshot;
  
  /// 内存使用峰值（字节）
  final int peakMemoryUsageBytes;
  
  /// 增量生成使用率（%）
  final double incrementalUsageRate;
  
  /// 帧率（fps）
  final double achievedFrameRate;
  
  const PerformanceStats({
    required this.totalGenerationTimeMs,
    required this.avgFrameTimeMs,
    required this.totalSnapshotsGenerated,
    required this.avgElementsPerSnapshot,
    required this.peakMemoryUsageBytes,
    required this.incrementalUsageRate,
    required this.achievedFrameRate,
  });
  
  @override
  String toString() {
    return 'PerformanceStats(time: ${totalGenerationTimeMs}ms, avg: ${avgFrameTimeMs.toStringAsFixed(2)}ms, fps: ${achievedFrameRate.toStringAsFixed(1)}, elements: ${avgElementsPerSnapshot.toStringAsFixed(1)})';
  }
}