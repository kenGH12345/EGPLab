
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart' show AssetManifest, rootBundle;

import 'component_constructor_registry.dart';
import 'component_type_registry.dart';
import 'yaml_component_builder.dart';

/// YAML 元件加载器 —— 扫描 assets 目录下的 *.yaml 并注册到 [ComponentTypeRegistry]。
///
/// 两种运行时形态：
/// - [loadAllFromAssets]：Flutter app 启动时使用，通过 [rootBundle] 读资源；
/// - [loadFromStrings]：单元测试/热重载使用，直接接受 YAML 字符串列表。
class YamlComponentLoader {
  /// 从 Flutter assets 下批量加载所有 `assets/components/*.yaml`。
  ///
  /// 优先使用 Flutter 官方 AssetManifest API，自动适配 binary/json 清单；
  /// 旧版文本 manifest 解析仅作为兜底。
  ///
  /// [assetDir] 默认为 `assets/components/`。
  static Future<int> loadAllFromAssets({
    required ComponentTypeRegistry typeRegistry,
    String assetDir = 'assets/components/',
  }) async {
    final manifestKeys = await _readAssetManifestKeys();
    final yamlKeys = manifestKeys
        .where((k) => k.startsWith(assetDir) && k.endsWith('.yaml'))
        .toList();

    var count = 0;
    for (final key in yamlKeys) {
      final text = await rootBundle.loadString(key);
      _registerOne(text, typeRegistry);
      count++;
    }
    return count;
  }

  /// 从一组内联 YAML 字符串批量注册（测试友好）。
  static int loadFromStrings(
    List<String> yamls, {
    required ComponentTypeRegistry typeRegistry,
  }) {
    var count = 0;
    for (final text in yamls) {
      _registerOne(text, typeRegistry);
      count++;
    }
    return count;
  }

  /// 把单份 YAML 转为 [ComponentBuilder] 并注册 kind + aliases + 元数据。
  static void _registerOne(String text, ComponentTypeRegistry typeRegistry) {
    final builder = YamlComponentBuilder.fromYamlString(text);
    final meta = builder.metadata;
    typeRegistry.registerWithMeta(
      builder.kind,
      (props) => builder.build(props),
      meta,
    );
    for (final alias in builder.aliases) {
      typeRegistry.registerWithMeta(
        alias,
        (props) => builder.build(props),
        meta,
      );
    }
  }

  /// 读取 AssetManifest（Flutter 官方 API，自 3.7 起）。
  static Future<List<String>> _readAssetManifestKeys() async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final keys = manifest.listAssets();
      if (keys.isNotEmpty) return keys;
      debugPrint(
        '[YamlComponentLoader] AssetManifest.listAssets() returned empty; '
        'component registry will be empty.',
      );
    } catch (e) {
      debugPrint('[YamlComponentLoader] AssetManifest.loadFromAssetBundle failed: $e');
    }

    return const [];
  }

  /// 确保默认构造器已注册到全局注册表（幂等）。
  ///
  /// Per-type idempotent: only registers a builtin if its type is missing.
  /// This lets non-circuit domains register their own constructors at any
  /// time without accidentally suppressing the circuit builtins (a previous
  /// `isEmpty` guard caused exactly that bug when buoyancy registered first).
  static void ensureComponentConstructorsRegistered() {
    final registry = ComponentConstructorRegistry.instance;
    // Always run; registerBuiltinComponentConstructors overwrites idempotently
    // so calling it on every warmUp is safe and cheap.
    registerBuiltinComponentConstructors(registry);
  }
}
