/// SpecValidator —— AssemblySpec 在 loadAssembly 入口处的合法性校验。
///
/// 设计要点（DEC-2026-05-G）：
/// - 收集所有错误而非首错即返回 → 给 AI 反馈一次完整的修正信号；
/// - 错误码稳定、消息中英双语 → 跨语言/跨模型可解析；
/// - 只读校验，不会修改 spec。
library;

import '../contracts/domain.dart';
import '../contracts/assembly.dart';
import '../contracts/validation.dart';

class SpecValidator {
  const SpecValidator();

  /// 校验 [spec] 在 [registry] 下的合法性。返回完整错误集合或 valid。
  ValidationResult validate(AssemblySpec spec, IComponentRegistry registry) {
    final errors = <ValidationError>[];

    // 1. 空组件兜底
    if (spec.components.isEmpty) {
      errors.add(
        const ValidationError(
          code: ErrorCode.emptyComponents,
          target: '<spec>',
          messageEn: 'Spec has zero components.',
          messageZh: '装配规范中没有任何元件。',
        ),
      );
      return ValidationResult.invalid(errors);
    }

    // 2. 重复 id 检测（在 kind 校验前做，否则相同 id 会被 kind 报多次）
    final seenIds = <String, int>{};
    for (final c in spec.components) {
      seenIds.update(c.id, (n) => n + 1, ifAbsent: () => 1);
    }
    for (final entry in seenIds.entries) {
      if (entry.value > 1) {
        errors.add(
          ValidationError(
            code: ErrorCode.duplicateComponentId,
            target: entry.key,
            messageEn:
                'Duplicate component id "${entry.key}" appears ${entry.value} times.',
            messageZh: '元件 ID "${entry.key}" 重复出现 ${entry.value} 次。',
            meta: {'count': entry.value},
          ),
        );
      }
    }

    // 3. kind 合法性
    final available = registry.registeredKinds;
    for (final c in spec.components) {
      if (!registry.hasKind(c.kind)) {
        errors.add(
          ValidationError(
            code: ErrorCode.unknownKind,
            target: c.id,
            messageEn: 'Unknown kind "${c.kind}" on component "${c.id}".',
            messageZh: '元件 "${c.id}" 引用了未知类型 "${c.kind}"。',
            meta: {'available': available},
          ),
        );
      }
    }

    // 4. connection 结构与端口合法性
    final idToKind = {for (final c in spec.components) c.id: c.kind};
    for (var i = 0; i < spec.connections.length; i++) {
      final conn = spec.connections[i];
      final fromOk = _validateEndpoint(
        conn.from,
        idToKind,
        registry,
        errors,
        connIndex: i,
        side: 'from',
      );
      final toOk = _validateEndpoint(
        conn.to,
        idToKind,
        registry,
        errors,
        connIndex: i,
        side: 'to',
      );
      // _validateEndpoint 已经把所有错误塞进 errors。这里只用返回值给将来的 graph
      // 校验做 hook（当前未启用，避免噪音）。
      // ignore: unused_local_variable
      final _ = fromOk && toOk;
    }

    return errors.isEmpty
        ? ValidationResult.valid()
        : ValidationResult.invalid(errors);
  }

  /// 解析 "componentId/portKey" 端点字符串并校验。
  /// 返回 true 表示该端点完全合法；false 表示已上报错误。
  bool _validateEndpoint(
    String endpoint,
    Map<String, String> idToKind,
    IComponentRegistry registry,
    List<ValidationError> errors, {
    required int connIndex,
    required String side,
  }) {
    final target = 'connections[$connIndex].$side';
    final slash = endpoint.indexOf('/');
    if (slash <= 0 || slash >= endpoint.length - 1) {
      errors.add(
        ValidationError(
          code: ErrorCode.malformedConnection,
          target: target,
          messageEn:
              'Connection endpoint "$endpoint" is malformed; expected "componentId/portKey".',
          messageZh: '连接端点 "$endpoint" 格式错误，应为 "componentId/portKey"。',
          meta: {'endpoint': endpoint},
        ),
      );
      return false;
    }

    final id = endpoint.substring(0, slash);
    final port = endpoint.substring(slash + 1);
    final kind = idToKind[id];
    if (kind == null) {
      errors.add(
        ValidationError(
          code: ErrorCode.componentNotFound,
          target: target,
          messageEn:
              'Connection endpoint references unknown component id "$id".',
          messageZh: '连接端点引用了不存在的元件 ID "$id"。',
          meta: {'componentId': id},
        ),
      );
      return false;
    }

    // kind 自身可能未注册（已在第 3 步报错），此处端口校验不再叠加噪音
    if (!registry.hasKind(kind)) return false;

    final ports = registry.portsOf(kind);
    if (!ports.contains(port)) {
      errors.add(
        ValidationError(
          code: ErrorCode.portNotFound,
          target: target,
          messageEn:
              'Port "$port" not declared on kind "$kind" (component "$id"). Available: ${ports.toList()..sort()}.',
          messageZh:
              '元件 "$id"（类型 "$kind"）未声明端口 "$port"。可用端口: ${ports.toList()..sort()}。',
          meta: {
            'componentId': id,
            'kind': kind,
            'port': port,
            'availablePorts': ports.toList()..sort(),
          },
        ),
      );
      return false;
    }
    return true;
  }
}
