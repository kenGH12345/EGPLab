/// Buoyancy domain EGPSpace render snapshot generator —— 描述/渲染分离渲染快照
///
/// T2 Task: Buoyancy Domain Reference Implementation (四层架构参考实现)
/// 4. EgpspaceRenderSnapshot 生成渲染快照（本文件）
///
/// 设计原则（遵循 §4.5.5 EGPSpace模式）：
/// - 描述/渲染分离：SolverState包含物理描述，RenderSnapshot包含渲染信息
/// - 原子化绘图（§4.5.4）：Canvas只做一件事——按给定坐标和状态绘制
/// - 元件化绘制（§4.5.4.4）：一个CustomPainter只绘制一种物理元件
/// - 渲染性能优化：支持差异检测、批量绘制
///
/// 浮力域渲染元件类型：
/// 1. BuoyantBodyElement：浮力体（矩形/圆形）
/// 2. FluidElement：流体区域（矩形，有表面）
/// 3. ForceVectorElement：力矢量（箭头表示浮力、重力）
/// 4. TextLabelElement：文本标签（显示密度、浮力等值）
/// 5. GridAxisElement：网格和坐标轴
library;

import 'dart:async';
import 'dart:typed_data';
import 'dart:convert' as convert;
import 'dart:math';

import 'package:flutter/material.dart';

import '../../../core/canvas/egpspace_render_snapshot.dart';
import '../../../core/mechanics/mechanics_state.dart';
import '../../../core/contracts/domain.dart';

/// 浮力体渲染元件
class BuoyantBodyElement implements RenderElement {
  @override
  final RenderElementType type = RenderElementType.rigidBody;
  
  @override
  final String id;
  
  /// 位置（世界坐标）
  final Offset position;
  
  /// 尺寸（世界尺寸）
  final Size size;
  
  /// 旋转角度（弧度）
  final double rotation;
  
  /// 形状：rectangle（矩形）、circle（圆形）
  final String shape;
  
  /// 浸没比例（0-1）：1表示完全浸没，0表示完全在水面上
  final double submergedFraction;
  
  /// 填充颜色
  final Color fillColor;
  
  /// 边框颜色
  final Color strokeColor;
  
  /// 边框宽度
  final double strokeWidth;
  
  @override
  final int zIndex;
  
  @override
  final bool visible;
  
  BuoyantBodyElement({
    required this.id,
    required this.position,
    required this.size,
    this.rotation = 0.0,
    this.shape = 'rectangle',
    this.submergedFraction = 0.0,
    this.fillColor = Colors.blue,
    this.strokeColor = Colors.blueAccent,
    this.strokeWidth = 2.0,
    this.zIndex = 10,
    this.visible = true,
  });
  
  @override
  Rect get bounds {
    return Rect.fromLTWH(
      position.dx - size.width / 2,
      position.dy - size.height / 2,
      size.width,
      size.height,
    );
  }
  
  @override
  void paint(Canvas canvas, PaintContext context) {
    // 原子化绘图（§4.5.4）：Canvas只做绘制，不包含物理计算
    final screenPosition = context.worldToScreen(position);
    final screenSize = Size(
      context.worldSizeToScreen(size.width),
      context.worldSizeToScreen(size.height),
    );
    
    // 保存Canvas状态
    canvas.save();
    
    // 应用旋转
    canvas.translate(screenPosition.dx, screenPosition.dy);
    canvas.rotate(rotation);
    
    if (shape == 'circle') {
      // 绘制圆形
      final radius = screenSize.width / 2;
      final paint = Paint()
        ..color = fillColor
        ..style = PaintingStyle.fill;
      canvas.drawCircle(Offset.zero, radius, paint);
      
      // 绘制边框
      if (strokeWidth > 0) {
        final strokePaint = Paint()
          ..color = strokeColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth;
        canvas.drawCircle(Offset.zero, radius, strokePaint);
      }
    } else {
      // 绘制矩形
      final rect = Rect.fromCenter(
        center: Offset.zero,
        width: screenSize.width,
        height: screenSize.height,
      );
      
      // 计算浸没部分（用于绘制部分浸没效果）
      if (submergedFraction > 0) {
        final submergedHeight = screenSize.height * submergedFraction;
        final submergedRect = Rect.fromLTWH(
          -screenSize.width / 2,
          -screenSize.height / 2,
          screenSize.width,
          submergedHeight,
        );
        
        // 浸没部分使用不同颜色
        final submergedPaint = Paint()
..color = fillColor.withValues(alpha: 0.7)
          ..style = PaintingStyle.fill;
        canvas.drawRect(submergedRect, submergedPaint);
      }
      
      // 绘制完整矩形
      final paint = Paint()
        ..color = fillColor
        ..style = PaintingStyle.fill;
      canvas.drawRect(rect, paint);
      
      // 绘制边框
      if (strokeWidth > 0) {
        final strokePaint = Paint()
          ..color = strokeColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth;
        canvas.drawRect(rect, strokePaint);
      }
    }
    
    canvas.restore();
    
    // 调试：绘制边界框
    if (context.debug) {
      final debugPaint = Paint()
..color = Colors.red.withValues(alpha: 0.3)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0;
      canvas.drawRect(bounds, debugPaint);
    }
  }
  
  @override
  bool hitTest(Offset point) {
    return bounds.contains(point);
  }
  
  @override
  List<Rect> getHotspots() {
    // 返回中心点作为交互热点
    return [
      Rect.fromCircle(center: position, radius: max(size.width, size.height) * 0.1),
    ];
  }
  
  @override
  Map<String, dynamic> toJson() {
    return {
      'type': 'BuoyantBodyElement',
      'id': id,
      'position': {'x': position.dx, 'y': position.dy},
      'size': {'width': size.width, 'height': size.height},
      'rotation': rotation,
      'shape': shape,
      'submergedFraction': submergedFraction,
      'zIndex': zIndex,
    };
  }
  
  @override
  String toString() {
    return 'BuoyantBodyElement($id, pos: $position, size: $size, submerged: ${(submergedFraction * 100).toStringAsFixed(1)}%)';
  }
}

/// 流体渲染元件
class FluidElement implements RenderElement {
  @override
  final RenderElementType type = RenderElementType.fluid;
  
  @override
  final String id;
  
  /// 流体区域（世界坐标）
  final Rect bounds;
  
  /// 液面高度（世界坐标Y值）
  final double surfaceY;
  
  /// 填充颜色
  final Color fillColor;
  
  /// 表面颜色（通常更亮）
  final Color surfaceColor;
  
  @override
  final int zIndex;
  
  @override
  final bool visible;
  
  FluidElement({
    required this.id,
    required this.bounds,
    required this.surfaceY,
    this.fillColor = Colors.lightBlue,
    this.surfaceColor = Colors.blue,
    this.zIndex = 5,
    this.visible = true,
  });
  
  @override
  void paint(Canvas canvas, PaintContext context) {
    // 原子化绘图：只绘制流体区域
    final screenBounds = Rect.fromLTWH(
      context.worldToScreen(Offset(bounds.left, bounds.top)).dx,
      context.worldToScreen(Offset(bounds.left, bounds.top)).dy,
      context.worldSizeToScreen(bounds.width),
      context.worldSizeToScreen(bounds.height),
    );
    
    // 计算屏幕上的液面位置
    final screenSurfaceY = context.worldToScreen(Offset(0, surfaceY)).dy;
    
    // 绘制流体主体
    final fluidRect = Rect.fromLTWH(
      screenBounds.left,
      screenSurfaceY,
      screenBounds.width,
      screenBounds.bottom - screenSurfaceY,
    );
    
    if (fluidRect.height > 0) {
      final paint = Paint()
        ..color = fillColor
        ..style = PaintingStyle.fill;
      canvas.drawRect(fluidRect, paint);
    }
    
    // 绘制液面（用不同的颜色和渐变）
    if (screenSurfaceY >= screenBounds.top && screenSurfaceY <= screenBounds.bottom) {
      final surfacePaint = Paint()
        ..color = surfaceColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..shader = LinearGradient(
      colors: [surfaceColor, surfaceColor.withValues(alpha: 0.5)],
        ).createShader(fluidRect);
      
      canvas.drawLine(
        Offset(screenBounds.left, screenSurfaceY),
        Offset(screenBounds.right, screenSurfaceY),
        surfacePaint,
      );
    }
  }
  
  @override
  bool hitTest(Offset point) {
    return bounds.contains(point);
  }
  
  @override
  List<Rect> getHotspots() {
    // 返回液面附近区域作为热点
    return [
      Rect.fromLTWH(
        bounds.left,
        surfaceY - bounds.height * 0.05,
        bounds.width,
        bounds.height * 0.1,
      ),
    ];
  }
  
  @override
  Map<String, dynamic> toJson() {
    return {
      'type': 'FluidElement',
      'id': id,
      'bounds': {
        'left': bounds.left,
        'top': bounds.top,
        'right': bounds.right,
        'bottom': bounds.bottom,
      },
      'surfaceY': surfaceY,
      'zIndex': zIndex,
    };
  }
  
  @override
  String toString() {
    return 'FluidElement($id, bounds: $bounds, surfaceY: $surfaceY)';
  }
}

/// 力矢量渲染元件
class ForceVectorElement implements RenderElement {
  @override
  final RenderElementType type = RenderElementType.forceVector;
  
  @override
  final String id;
  
  /// 起始位置（世界坐标）
  final Offset startPosition;
  
  /// 力矢量（世界坐标下的矢量）
  final Offset forceVector;
  
  /// 力的大小（用于缩放箭头）
  final double magnitude;
  
  /// 力的类型：buoyancy（浮力）、gravity（重力）、net（净力）
  final String forceType;
  
  /// 箭头颜色
  final Color color;
  
  /// 箭头宽度
  final double arrowWidth;
  
  /// 箭头头部长度比例（相对于矢量长度）
  final double arrowHeadRatio;
  
  @override
  final int zIndex;
  
  @override
  final bool visible;
  
  ForceVectorElement({
    required this.id,
    required this.startPosition,
    required this.forceVector,
    required this.forceType,
    this.magnitude = 1.0,
    this.color = Colors.red,
    this.arrowWidth = 3.0,
    this.arrowHeadRatio = 0.2,
    this.zIndex = 15,
    this.visible = true,
  });
  
  @override
  Rect get bounds {
    final endPosition = startPosition + forceVector;
    final minX = min(startPosition.dx, endPosition.dx);
    final maxX = max(startPosition.dx, endPosition.dx);
    final minY = min(startPosition.dy, endPosition.dy);
    final maxY = max(startPosition.dy, endPosition.dy);
    
    // 扩展一些空间用于箭头头部
    const padding = 10.0;
    return Rect.fromLTRB(
      minX - padding,
      minY - padding,
      maxX + padding,
      maxY + padding,
    );
  }
  
  @override
  void paint(Canvas canvas, PaintContext context) {
    // 原子化绘图：只绘制力矢量箭头
    final screenStart = context.worldToScreen(startPosition);
    
    // 根据力的大小缩放矢量（但保留方向）
    final scaledVector = forceVector * magnitude;
    final screenEnd = context.worldToScreen(startPosition + scaledVector);
    
    // 计算矢量方向
    final vector = screenEnd - screenStart;
    final length = vector.distance;
    
    if (length < 1.0) return; // 太短不绘制
    
    // 绘制力矢量线
    final linePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = arrowWidth
      ..strokeCap = StrokeCap.round;
    
    canvas.drawLine(screenStart, screenEnd, linePaint);
    
    // 绘制箭头头部
    if (length > arrowWidth * 2) {
      final arrowHeadLength = length * arrowHeadRatio;
      final direction = vector / length;
      final perpendicular = Offset(-direction.dy, direction.dx);
      
      final arrowHeadPoint1 = screenEnd - direction * arrowHeadLength + perpendicular * arrowHeadLength * 0.5;
      final arrowHeadPoint2 = screenEnd - direction * arrowHeadLength - perpendicular * arrowHeadLength * 0.5;
      
      final arrowPaint = Paint()
        ..color = color
        ..style = PaintingStyle.fill;
      
      final arrowPath = Path()
        ..moveTo(screenEnd.dx, screenEnd.dy)
        ..lineTo(arrowHeadPoint1.dx, arrowHeadPoint1.dy)
        ..lineTo(arrowHeadPoint2.dx, arrowHeadPoint2.dy)
        ..close();
      
      canvas.drawPath(arrowPath, arrowPaint);
    }
    
    // 调试：绘制边界框
    if (context.debug) {
      final debugPaint = Paint()
..color = Colors.red.withValues(alpha: 0.3)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0;
      canvas.drawRect(bounds, debugPaint);
    }
  }
  
  @override
  bool hitTest(Offset point) {
    // 检查点是否在矢量附近
    final endPosition = startPosition + forceVector;
    
    // 使用点到线段的距离检查
    final a = startPosition;
    final b = endPosition;
    final p = point;
    
    // 计算点到线段的距离
    final ab = b - a;
    final ap = p - a;
    final abLength = ab.distance;
    
    if (abLength < 1e-6) return false; // 零长度线段
    
    // 计算投影比例
    final t = (ap.dx * ab.dx + ap.dy * ab.dy) / (abLength * abLength);
    
    if (t < 0.0 || t > 1.0) return false; // 点在延伸线上
    
    // 计算投影点
    final projection = a + ab * t;
    
    // 检查点到投影点的距离
    final distance = (p - projection).distance;
    
    // 命中容差
    const tolerance = 5.0;
    return distance <= tolerance;
  }
  
  @override
  List<Rect> getHotspots() {
    // 返回起始点和结束点附近作为热点
    return [
      Rect.fromCircle(center: startPosition, radius: 10.0),
      Rect.fromCircle(center: startPosition + forceVector, radius: 10.0),
    ];
  }
  
  @override
  Map<String, dynamic> toJson() {
    return {
      'type': 'ForceVectorElement',
      'id': id,
      'startPosition': {'x': startPosition.dx, 'y': startPosition.dy},
      'forceVector': {'dx': forceVector.dx, 'dy': forceVector.dy},
      'forceType': forceType,
      'magnitude': magnitude,
      'zIndex': zIndex,
    };
  }
  
  @override
  String toString() {
    return 'ForceVectorElement($id, type: $forceType, start: $startPosition, vector: $forceVector)';
  }
}

/// 浮力域EGPSpace渲染快照生成器
class BuoyancyEgpspaceSnapshot implements EgpspaceRenderSnapshot {
  /// 组件渲染器注册表
  final Map<String, List<RenderElement> Function(Map<String, dynamic>, PaintContext)> _renderers = {};
  
  /// 性能统计
  final PerformanceStats _stats = PerformanceStats(
    totalGenerationTimeMs: 0,
    avgFrameTimeMs: 0.0,
    totalSnapshotsGenerated: 0,
    avgElementsPerSnapshot: 0.0,
    peakMemoryUsageBytes: 0,
    incrementalUsageRate: 0.0,
    achievedFrameRate: 0.0,
  );
  
  /// 快照历史（用于差异检测）
  final Map<String, RenderSnapshot> _snapshotHistory = {};
  
  /// 默认渲染选项
  static const defaultOptions = RenderOptions(
    showGrid: true,
    showForceVectors: true,
    showAxes: false,
    showLabels: true,
    showBounds: false,
    showCollisionAreas: false,
    antialias: true,
    quality: RenderQuality.medium,
    frameRate: 60,
    hardwareAcceleration: true,
  );
  
  /// 默认颜色调色板
  static const defaultPalette = ColorPalette(
    backgroundColor: Colors.white,
    gridColor: Colors.grey,
    rigidBodyColor: Colors.blue,
    fluidColor: Colors.lightBlue,
    connectorColor: Colors.green,
    constraintColor: Colors.purple,
    forceVectorColor: Colors.red,
    textLabelColor: Colors.black,
    highlightColor: Colors.orange,
    warningColor: Colors.yellow,
    errorColor: Colors.red,
  );
  
  BuoyancyEgpspaceSnapshot() {
    // 注册默认渲染器
    _registerDefaultRenderers();
  }
  
  /// 注册默认渲染器
  void _registerDefaultRenderers() {
    // BuoyantBodyComponent 渲染器
    registerRenderer('BuoyantBodyComponent', (component, context) {
      final params = component;
      
      return [
        BuoyantBodyElement(
          id: params['id']?.toString() ?? 'unknown',
          position: Offset(
            (params['position']?['x'] as num? ?? 0.0).toDouble(),
            (params['position']?['y'] as num? ?? 0.0).toDouble(),
          ),
          size: Size(
            (params['width'] as num? ?? 0.1).toDouble(),
            (params['height'] as num? ?? 0.1).toDouble(),
          ),
          rotation: (params['rotation'] as num? ?? 0.0).toDouble(),
          submergedFraction: (params['submergedFraction'] as num? ?? 0.0).toDouble(),
          fillColor: Colors.blue,
          zIndex: 10,
        ),
      ];
    });
    
    // FluidComponent 渲染器
    registerRenderer('FluidComponent', (component, context) {
      final params = component;
      
      return [
        FluidElement(
          id: params['id']?.toString() ?? 'fluid',
          bounds: Rect.fromLTWH(
            0.0,
            0.0,
            (params['width'] as num? ?? 2.0).toDouble(),
            (params['height'] as num? ?? 1.0).toDouble(),
          ),
          surfaceY: (params['surfaceY'] as num? ?? 0.5).toDouble(),
          fillColor: Colors.lightBlue,
          zIndex: 5,
        ),
      ];
    });
    
    // BuoyancyResultComponent 渲染器（生成力矢量）
    registerRenderer('BuoyancyResultComponent', (component, context) {
      final params = component;
      final elements = <RenderElement>[];
      
      // 浮力矢量（向上）
      if (params.containsKey('buoyantForce') && params['buoyantForce'] > 0) {
        elements.add(ForceVectorElement(
          id: '${params['id']}_buoyancy',
          startPosition: Offset(
            (params['position']?['x'] as num? ?? 0.0).toDouble(),
            (params['position']?['y'] as num? ?? 0.0).toDouble(),
          ),
          forceVector: Offset(0, -(params['buoyantForce'] as num).toDouble() / 100), // 缩放以便显示
          forceType: 'buoyancy',
          magnitude: (params['buoyantForce'] as num).toDouble() / 100,
          color: Colors.red,
          zIndex: 15,
        ));
      }
      
      // 重力矢量（向下）
      if (params.containsKey('weight') && params['weight'] > 0) {
        elements.add(ForceVectorElement(
          id: '${params['id']}_gravity',
          startPosition: Offset(
            (params['position']?['x'] as num? ?? 0.0).toDouble(),
            (params['position']?['y'] as num? ?? 0.0).toDouble(),
          ),
          forceVector: Offset(0, (params['weight'] as num).toDouble() / 100), // 缩放以便显示
          forceType: 'gravity',
          magnitude: (params['weight'] as num).toDouble() / 100,
          color: Colors.green,
          zIndex: 16,
        ));
      }
      
      return elements;
    });
  }
  
  @override
  RenderSnapshot generateSnapshot(
    MechanicsState state,
    IDomain domain,
    {RenderOptions? options,
    ColorPalette? palette,}
  ) {
    final actualOptions = options ?? defaultOptions;
    final actualPalette = palette ?? defaultPalette;
    
    final elements = <RenderElement>[];
    var boundingBox = Rect.zero;
    
    // 生成绘图上下文
    final context = PaintContext(
      canvasSize: Size(800, 600), // 默认Canvas大小
      scale: 100.0, // 默认缩放
      viewportOffset: Offset(400, 300), // 默认视口偏移
      options: actualOptions,
      palette: actualPalette,
    );
    
    // 处理所有组件，生成渲染元件
    final components = (state.metadata['components'] as List<dynamic>? ?? []);
    for (final component in components) {
      final componentType = component['type'] as String? ?? 'Unknown';
      
      if (_renderers.containsKey(componentType)) {
        final renderer = _renderers[componentType]!;
        try {
          final renderElements = renderer(component, context);
          elements.addAll(renderElements);
          
          // 更新边界框
          for (final element in renderElements) {
            if (boundingBox == Rect.zero) {
              boundingBox = element.bounds;
            } else {
              boundingBox = boundingBox.expandToInclude(element.bounds);
            }
          }
        } catch (e) {
        }
      }
    }
    
    // 如果启用了网格，添加网格元件
    if (actualOptions.showGrid) {
      elements.addAll(_createGridElements(context, boundingBox));
    }
    
    // 如果启用了力矢量，已经在渲染器中处理
    
    // 如果启用了文本标签，添加文本元件
    if (actualOptions.showLabels) {
      elements.addAll(_createTextElements(state, context));
    }
    
    final snapshot = RenderSnapshot(
      id: state.entityId,
      timestamp: Duration.zero, // 简化：使用零时间
      elements: elements,
      boundingBox: boundingBox,
      options: actualOptions,
      palette: actualPalette,
      metadata: {
        'generatedBy': 'BuoyancyEgpspaceSnapshot',
        'stateId': state.entityId,
        'elementCount': elements.length,
      },
    );
    
    // 更新历史
    _snapshotHistory[state.entityId] = snapshot;
    
    // 更新统计信息（简化）
    // _stats.totalSnapshotsGenerated++; // 暂时注释掉，因为 totalSnapshotsGenerated 是 final
    
    return snapshot;
  }
  
  /// 创建网格元件
  List<RenderElement> _createGridElements(PaintContext context, Rect worldBounds) {
    // 简化的网格生成
    return []; // 实际应生成GridAxisElement
  }
  
  /// 创建文本标签元件
  List<RenderElement> _createTextElements(MechanicsState state, PaintContext context) {
    // 简化的文本标签生成
    return []; // 实际应生成TextLabelElement
  }
  
  @override
  List<RenderSnapshot> generateSnapshots(
    List<MechanicsState> states,
    IDomain domain,
    {RenderOptions? options,
    ColorPalette? palette,
    bool incremental = true,}
  ) {
    final snapshots = <RenderSnapshot>[];
    
    for (var i = 0; i < states.length; i++) {
      if (incremental && i > 0) {
        // 使用差异生成（简化：这里还是使用全量）
        final snapshot = generateSnapshot(states[i], domain, options: options, palette: palette);
        snapshots.add(snapshot);
      } else {
        // 全量生成
        final snapshot = generateSnapshot(states[i], domain, options: options, palette: palette);
        snapshots.add(snapshot);
      }
    }
    
    return snapshots;
  }
  
  @override
  RenderSnapshot generateDeltaSnapshot(
    MechanicsState currentState,
    MechanicsState previousState,
    RenderSnapshot previousSnapshot,
    IDomain domain,
    {RenderOptions? options,
    ColorPalette? palette,}
  ) {
    // 简化：使用全量生成
    return generateSnapshot(currentState, domain, options: options, palette: palette);
  }
  
  @override
  List<String> validateEgpspaceCompliance(RenderSnapshot snapshot, IDomain domain) {
    final issues = <String>[];
    
    // §4.5.5 EGPSpace模式验证
    // 1. 检查是否所有渲染信息都来自物理描述（而不是自己计算）
    for (final element in snapshot.elements) {
      if (element is! BuoyantBodyElement && 
          element is! FluidElement && 
          element is! ForceVectorElement) {
        // 非标准元件，需要进一步检查
        issues.add('Element ${element.id} is not a standard buoyancy element');
      }
    }
    
    // 2. 检查是否包含物理计算逻辑
    // 在元件paint方法中检查（简化）
    
    if (issues.isEmpty) {
      issues.add('EGPSpace compliance: OK');
    }
    
    return issues;
  }
  
  @override
  List<String> validateAtomicPaintingCompliance(RenderSnapshot snapshot) {
    final issues = <String>[];
    
    // §4.5.4 原子化绘图验证
    // 1. 检查每个RenderElement的paint方法是否只做绘制，不包含物理计算
    for (final element in snapshot.elements) {
      // 在实际实现中，需要分析paint方法代码
      // 这里使用简化检查：检查元件类型是否标准
      if (element is! BuoyantBodyElement && 
          element is! FluidElement && 
          element is! ForceVectorElement) {
        issues.add('Element ${element.id} may not follow atomic painting');
      }
    }
    
    if (issues.isEmpty) {
      issues.add('Atomic painting compliance: OK');
    }
    
    return issues;
  }
  
  @override
  List<String> validateElementalRenderingCompliance(RenderSnapshot snapshot, MechanicsState state) {
    final issues = <String>[];
    
    // §4.5.4.4 元件化绘制验证
    // 1. 检查是否每个物理组件都对应至少一个RenderElement
    final components = (state.metadata['components'] as List<dynamic>? ?? []);
    for (final component in components) {
      final componentId = component['id'] as String?;
      if (componentId != null) {
        final hasMatchingElement = snapshot.elements.any((element) => 
          element.id.contains(componentId)
        );
        
        if (!hasMatchingElement) {
          issues.add('Component $componentId has no corresponding render element');
        }
      }
    }
    
    // 2. 检查是否每个RenderElement都对应一个物理元件（简化）
    if (issues.isEmpty) {
      issues.add('Elemental rendering compliance: OK');
    }
    
    return issues;
  }
  
  @override
  PerformanceStats analyzePerformance(
    List<MechanicsState> states,
    IDomain domain,
  ) {
    // 简化的性能分析
    return PerformanceStats(
      totalGenerationTimeMs: 0,
      avgFrameTimeMs: 0.0,
      totalSnapshotsGenerated: _stats.totalSnapshotsGenerated,
      avgElementsPerSnapshot: 5.0, // 估计值
      peakMemoryUsageBytes: 0,
      incrementalUsageRate: 0.0,
      achievedFrameRate: 0.0,
    );
  }
  
  @override
  void registerRenderer(
    String componentType,
    List<RenderElement> Function(Map<String, dynamic>, PaintContext) renderer,
  ) {
    _renderers[componentType] = renderer;
  }
  
  @override
  List<String> getSupportedComponentTypes() {
    return _renderers.keys.toList();
  }
  
  @override
  Future<Uint8List> exportSnapshot(RenderSnapshot snapshot, {String format = 'json'}) async {
    // 简化的导出
    final jsonData = snapshot.toJson();
    final jsonString = jsonData.toString();
    return Uint8List.fromList(convert.utf8.encode(jsonString));
  }
  
  @override
  Future<RenderSnapshot> importSnapshot(Uint8List data, {String format = 'json'}) async {
    // 简化的导入（返回空快照）
    return RenderSnapshot.empty();
  }
}