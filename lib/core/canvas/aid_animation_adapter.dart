import 'package:flutter/widgets.dart';

class AidTransitionOpacity extends StatelessWidget {
  final bool visible;
  final Duration duration;
  final Widget child;

  const AidTransitionOpacity({
    super.key,
    required this.visible,
    this.duration = const Duration(milliseconds: 180),
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    if (duration == Duration.zero) {
      return Opacity(opacity: visible ? 1.0 : 0.0, child: child);
    }

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: visible ? 1.0 : 0.0),
      duration: duration,
      builder: (context, opacity, child) {
        return Opacity(opacity: opacity, child: child);
      },
      child: child,
    );
  }
}
