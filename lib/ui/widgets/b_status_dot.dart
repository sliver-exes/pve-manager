import 'package:flutter/material.dart';

/// A 6 px status dot. With [glow] a static radial gradient (colour at 35% to
/// transparent) sits behind it in a 14 px box. Nothing animates. The state is
/// never carried by colour alone: put the state's text next to the dot.
class BStatusDot extends StatelessWidget {
  const BStatusDot({super.key, required this.color, this.glow = false});

  final Color color;
  final bool glow;

  static const double dot = 6;
  static const double box = 14;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        width: box,
        height: box,
        child: DecoratedBox(
          decoration: glow
              ? BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [color.withValues(alpha: 0.35), color.withValues(alpha: 0)],
                  ),
                )
              : const BoxDecoration(),
          child: Center(
            child: DecoratedBox(
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              child: const SizedBox(width: dot, height: dot),
            ),
          ),
        ),
      ),
    );
  }
}
