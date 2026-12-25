import 'package:flutter/material.dart';

import 'package:pve_manager/ui/b_theme_extensions.dart';

/// Progress / gauge bar: a track and a fill painted in one pass. The fill
/// width is a painter value, so animating it triggers repaint only, never
/// layout. Isolated in its own [RepaintBoundary].
class BProgress extends StatelessWidget {
  const BProgress({
    super.key,
    this.value,
    this.color,
    this.height = 6,
    this.duration = const Duration(milliseconds: 400),
  });

  /// 0..1, or null for an empty track.
  final double? value;

  /// Fill colour; defaults to the accent.
  final Color? color;
  final double height;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    final fill = color ?? b.accent;
    final target = (value ?? 0).clamp(0.0, 1.0);
    final d = MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
    return RepaintBoundary(
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: target),
        duration: d,
        curve: Curves.easeOutCubic,
        builder: (context, v, _) => SizedBox(
          height: height,
          width: double.infinity,
          child: CustomPaint(
            painter: BBarPainter(value: v, fill: fill, track: b.track),
          ),
        ),
      ),
    );
  }
}

class BBarPainter extends CustomPainter {
  const BBarPainter({
    required this.value,
    required this.fill,
    required this.track,
  });

  final double value;
  final Color fill;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Radius.circular(size.height / 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, r),
      Paint()..color = track,
    );
    if (value > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, size.width * value, size.height),
          r,
        ),
        Paint()..color = fill,
      );
    }
  }

  @override
  bool shouldRepaint(BBarPainter old) =>
      old.value != value || old.fill != fill || old.track != track;
}
