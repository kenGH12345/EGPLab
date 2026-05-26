import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/experiment_provider.dart';

/// Domain-agnostic shell wrapping the active domain's canvas with a neutral
/// toolbar + status bar.
///
/// Per IDomain v2 (DEC-2026-05-K), the inner canvas widget is produced by
/// `provider.domain.buildCanvas(...)`. This file no longer imports any
/// `domains/circuit/*` symbol.
class ExperimentCanvas extends StatelessWidget {
  const ExperimentCanvas({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<ExperimentProvider>(
      builder: (context, provider, child) {
        final domain = provider.domain;
        if (!provider.hasWorld || domain == null) {
          return const _EmptyState();
        }

        return Column(
          children: [
            _Toolbar(provider: provider),
            Expanded(child: domain.buildCanvas(context, provider.world)),
            _StatusBar(provider: provider),
          ],
        );
      },
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.science_outlined, size: 64, color: Colors.grey),
          SizedBox(height: 16),
          Text('No experiment loaded', style: TextStyle(color: Colors.grey)),
          SizedBox(height: 8),
          Text(
            'Use the menu to load an experiment',
            style: TextStyle(color: Colors.grey, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _Toolbar extends StatelessWidget {
  final ExperimentProvider provider;
  const _Toolbar({required this.provider});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border(
          bottom: BorderSide(color: Theme.of(context).dividerColor),
        ),
      ),
      child: Row(
        children: [
          ElevatedButton.icon(
            onPressed: provider.hasWorld ? provider.tick : null,
            icon: const Icon(Icons.play_arrow, size: 18),
            label: const Text('Tick'),
          ),
          const SizedBox(width: 8),
          if (provider.hasResult)
            Text('Solved', style: Theme.of(context).textTheme.bodySmall),
          const Spacer(),
          if (provider.warnings.isNotEmpty)
            Tooltip(
              message: provider.warnings.join('\n'),
              child: const Icon(
                Icons.warning_amber,
                color: Colors.orange,
                size: 20,
              ),
            ),
        ],
      ),
    );
  }
}

class _StatusBar extends StatelessWidget {
  final ExperimentProvider provider;
  const _StatusBar({required this.provider});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Colors.black12)),
      ),
      child: Row(
        children: [
          const Spacer(),
          Text(
            'Components: ${provider.components.length} | '
            'Node voltages: ${provider.nodeVoltages.length}',
            style: const TextStyle(fontSize: 11, color: Colors.grey),
          ),
        ],
      ),
    );
  }
}
