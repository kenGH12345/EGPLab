import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/contracts/diagnostics.dart';
import '../providers/experiment_provider.dart';

/// AppBar with a built-in experiment library dropdown.
///
/// 列表数据源 = [ExperimentProvider.library]（main 启动时通过 initialize 注入）。
/// 点击某项 → 调 loadAssembly 切换实验。
class ExperimentAppBar extends StatelessWidget implements PreferredSizeWidget {
  const ExperimentAppBar({super.key});

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ExperimentProvider>();
    return AppBar(
      title: const Text('EGPLab'),
      backgroundColor: Theme.of(context).colorScheme.inversePrimary,
      actions: [
        if (provider.library.isNotEmpty)
          PopupMenuButton<int>(
            icon: const Icon(Icons.science),
            tooltip: '选择实验',
            onSelected: (i) => provider.loadAssembly(provider.library[i]),
            itemBuilder: (ctx) {
              return [
                for (var i = 0; i < provider.library.length; i++)
                  PopupMenuItem<int>(
                    value: i,
                    child: _ExperimentMenuTile(spec: provider.library[i]),
                  ),
              ];
            },
          ),
        if (provider.diagnostics.any((d) => d.severity == Severity.error))
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: Icon(Icons.error_outline, color: Colors.red),
          ),
        if (!provider.lastValidation.isValid || provider.warnings.isNotEmpty)
          Tooltip(
            message: _failureMessage(provider),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Icon(Icons.warning_amber_outlined, color: Colors.orange),
            ),
          ),
      ],
    );
  }

  String _failureMessage(ExperimentProvider provider) {
    final validationErrors = provider.lastValidation.errors
        .map((e) => e.messageZh)
        .where((m) => m.isNotEmpty);
    return [...validationErrors, ...provider.warnings].join('\n');
  }
}

class _ExperimentMenuTile extends StatelessWidget {
  final dynamic
  spec; // AssemblySpec but kept as dynamic to avoid extra import surface

  const _ExperimentMenuTile({required this.spec});

  @override
  Widget build(BuildContext context) {
    final meta = spec.metadata;
    final title = meta?.title ?? '实验';
    final description = meta?.description as String?;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, style: Theme.of(context).textTheme.bodyMedium),
        if (description != null && description.isNotEmpty)
          Text(
            description,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}
