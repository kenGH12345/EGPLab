import '../ecs/ecs_component.dart' show IEcsComponent;
import '../ecs/ecs_world.dart';
import '../../domains/circuit/ecs/circuit_ecs_components.dart';
import 'component_type_registry.dart';
import 'yaml_component_loader.dart';

/// 声明式工厂 —— 把 [ComponentTypeRegistry] 包装为 [EcsWorld] 友好的接口。
///
/// 与旧版（硬编码 BuiltinBuilders）的区别：
/// - 元件定义来自 `assets/components/*.yaml`，而非 Dart 代码；
/// - 必须先调 [warmUp]（生产）或 [warmUpFromStrings]（测试）才能 create；
/// - 新增元件 = 新建 YAML 文件，零 Dart 改动。
class DeclarativeFactory {
  /// 全局单例。生产代码应在 main() 中 `await instance.warmUp()`。
  static final DeclarativeFactory instance = DeclarativeFactory._();

  final ComponentTypeRegistry registry = ComponentTypeRegistry();

  bool _ready = false;

  DeclarativeFactory._();

  /// 测试友好：创建一个未注册任何 builder 的空实例。
  factory DeclarativeFactory.empty() => DeclarativeFactory._();

  /// 工厂是否已完成 warmUp。
  bool get ready => _ready;

  /// 异步预热：注册组件构造器 → 加载 YAML。Flutter main() 入口使用。
  ///
  /// [fallbackYamls] 当 assets 加载失败时使用的内联 YAML 列表（可选）。
  Future<void> warmUp({List<String>? fallbackYamls}) async {
    if (_ready) return;
    YamlComponentLoader.ensureComponentConstructorsRegistered();
    try {
      final count = await YamlComponentLoader.loadAllFromAssets(
        typeRegistry: registry,
      );
      if (count == 0 && fallbackYamls != null && fallbackYamls.isNotEmpty) {
        YamlComponentLoader.loadFromStrings(
          fallbackYamls,
          typeRegistry: registry,
        );
      }
    } catch (_) {
      // Asset 加载异常：使用 fallback 兜底，避免应用启动死锁。
      if (fallbackYamls != null && fallbackYamls.isNotEmpty) {
        YamlComponentLoader.loadFromStrings(
          fallbackYamls,
          typeRegistry: registry,
        );
      } else {
        rethrow;
      }
    }
    _ready = true;
  }

  /// 同步预热：从 YAML 字符串列表直接注册。单元测试首选入口。
  void warmUpFromStrings(List<String> yamls) {
    YamlComponentLoader.ensureComponentConstructorsRegistered();
    YamlComponentLoader.loadFromStrings(yamls, typeRegistry: registry);
    _ready = true;
  }

  /// 创建一个 ECS 实体。必须先 [warmUp]/[warmUpFromStrings]。
  int create(
    EcsWorld world,
    String kind,
    Map<String, dynamic> props, {
    double x = 0,
    double y = 0,
  }) {
    if (!_ready) {
      throw StateError(
        'DeclarativeFactory 未初始化：请在 main() 中 `await DeclarativeFactory.instance.warmUp()`，'
        '或在测试中调用 `warmUpFromStrings(...)`。',
      );
    }
    final components = <IEcsComponent>[
      PositionComponent(x: x, y: y),
      ...registry.build(kind, props),
    ];
    return world.spawn(components).id;
  }
}
