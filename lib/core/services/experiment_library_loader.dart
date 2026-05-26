/// ExperimentLibraryLoader —— 启动期批量加载内置实验 JSON。
///
/// 设计要点：
/// - fail-soft：单个 JSON 损坏只警告并跳过，其他实验正常加载；
/// - 优先使用 Flutter 官方 AssetManifest API（自动适配 binary/json 格式）；
/// - 旧版双 manifest 文本解析作为兜底回退；
/// - 提供 [parseFromJsonString] 注入入口，保持单测友好。
library;

import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart' show AssetManifest, rootBundle;

import '../contracts/assembly.dart';

class ExperimentLibraryLoader {
  /// 从 Flutter assets 下批量加载所有 `assets/experiments/*.json`。
  ///
  /// 加载失败的单个文件只打印警告，不抛异常（保持启动鲁棒性）。
  static Future<List<AssemblySpec>> loadAllFromAssets({
    String assetDir = 'assets/experiments/',
  }) async {
    final manifestKeys = await _readAssetManifestKeys();
    final jsonKeys =
        manifestKeys
            .where((k) => k.startsWith(assetDir) && k.endsWith('.json'))
            .toList()
          ..sort(); // 稳定顺序，UI 列表可预测

    final result = <AssemblySpec>[];
    for (final key in jsonKeys) {
      try {
        final text = await rootBundle.loadString(key);
        result.add(parseFromJsonString(text));
      } catch (e) {
        debugPrint('[ExperimentLibrary] skipping "$key": $e');
      }
    }
    return result;
  }

  /// 从 JSON 字符串解析单个实验（测试入口）。
  static AssemblySpec parseFromJsonString(String text) {
    final decoded = jsonDecode(text);
    if (decoded is! Map<String, dynamic>) {
      throw FormatException(
        'Experiment JSON must be a Map at root, got ${decoded.runtimeType}',
      );
    }
    return AssemblySpec.fromJson(decoded);
  }

  static Future<List<String>> _readAssetManifestKeys() async {
    // Use Flutter's official AssetManifest API (since 3.7).
    // This handles all formats (`.bin`, `.bin.json`) and is robust against future changes.
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final keys = manifest.listAssets();
      if (keys.isNotEmpty) return keys;
      debugPrint(
        '[ExperimentLibrary] AssetManifest.listAssets() returned empty; '
        'experiment library will be empty.',
      );
    } catch (e) {
      debugPrint('[ExperimentLibrary] AssetManifest.loadFromAssetBundle failed: $e');
    }

    return const [];
  }
}
