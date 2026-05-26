import 'package:flutter/material.dart';

import '../core/ecs/ecs_index.dart';
import '../core/interactive/interactive.dart';
import '../domains/circuit/circuit_domain.dart';
import '../domains/circuit/ecs/circuit_ecs_components.dart';

/// T-13: Minimal interactive demo page.
/// Demonstrates the full protocol stack:
/// GestureDetector tap -> GestureRouter -> HandlerRegistry -> CircuitDomain toggle handler.
class InteractiveDemoPage extends StatefulWidget {
  const InteractiveDemoPage({super.key});

  @override
  State<InteractiveDemoPage> createState() => _InteractiveDemoPageState();
}

class _InteractiveDemoPageState extends State<InteractiveDemoPage> {
  late final EcsResourceWorld _world;
  late final HandlerRegistry _registry;
  late final List<SwitchEntity> _switches;

  @override
  void initState() {
    super.initState();
    _world = EcsResourceWorld();
    _registry = HandlerRegistry();

    // Spawn 3 switches at different positions
    final positions = [const Offset(80, 100), const Offset(240, 100), const Offset(400, 100)];
    _switches = positions.asMap().entries.map((entry) {
      final entity = _world.spawn([
        SwitchComponent(isOpen: true),
      ]);
      return SwitchEntity(
        entity: entity,
        position: entry.value,
        id: entry.key,
      );
    }).toList();

    // Register circuit domain handlers
    final domain = CircuitDomain();
    domain.registerInteractionHandlers(_registry);
  }

  void _handleTap(Offset position, int switchId) {
    final event = TapEvent(
      target: ElementId(domain: 'circuit', localId: 'switch_$switchId'),
      screenPosition: position,
      metadata: {'entityId': _switches[switchId].entity.id},
    );

    final element = InteractiveElement(
      id: ElementId(domain: 'circuit', localId: 'switch_$switchId'),
      hitBox: Rect.fromCenter(center: position, width: 60, height: 50),
      supportedGestures: {GestureKind.tap},
      role: ElementRole.controlHandle,
      metadata: {'entityId': _switches[switchId].entity.id},
    );

    final handled = _registry.dispatch(_world, event, element);
    if (handled) {
      setState(() {}); // Rebuild to show new switch state
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('T-13: Interactive Protocol Demo')),
      body: Center(
        child: CustomPaint(
          size: const Size(480, 300),
          painter: _DemoBackgroundPainter(),
          child: SizedBox(
            width: 480,
            height: 300,
            child: Stack(
              children: _switches.map((sw) {
                return Positioned(
                  left: sw.position.dx - 30,
                  top: sw.position.dy - 25,
                  child: GestureDetector(
                    onTap: () => _handleTap(sw.position, sw.id),
                    child: _SwitchWidget(
                      isOpen: sw.entity.get<SwitchComponent>()!.isOpen,
                      label: 'SW${sw.id + 1}',
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
      ),
    );
  }
}

class SwitchEntity {
  final EcsEntity entity;
  final Offset position;
  final int id;
  SwitchEntity({required this.entity, required this.position, required this.id});
}

class _SwitchWidget extends StatelessWidget {
  final bool isOpen;
  final String label;
  const _SwitchWidget({required this.isOpen, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 60,
      height: 50,
      decoration: BoxDecoration(
        color: isOpen ? Colors.green.shade200 : Colors.red.shade200,
        border: Border.all(color: Colors.black54, width: 2),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(isOpen ? Icons.toggle_on : Icons.toggle_off, size: 24),
            Text(label, style: const TextStyle(fontSize: 10)),
          ],
        ),
      ),
    );
  }
}

class _DemoBackgroundPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.grey.shade100
      ..style = PaintingStyle.fill;
    canvas.drawRect(Offset.zero & size, paint);

    final border = Paint()
      ..color = Colors.grey.shade400
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawRect(Offset.zero & size, border);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}