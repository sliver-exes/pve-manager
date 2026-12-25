import 'package:flutter/material.dart';

import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/tokens.dart';

/// A button that only fires [onConfirmed] after it is held down for
/// [duration]. A short tap does nothing, so a cut-off action such as stop or
/// reset cannot be triggered by accident.
class HoldToConfirmButton extends StatefulWidget {
  const HoldToConfirmButton({
    required this.label,
    required this.onConfirmed,
    this.duration = const Duration(milliseconds: 900),
    super.key,
  });

  final String label;
  final VoidCallback onConfirmed;
  final Duration duration;

  @override
  State<HoldToConfirmButton> createState() => _HoldToConfirmButtonState();
}

class _HoldToConfirmButtonState extends State<HoldToConfirmButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  var _fired = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          _confirm();
        }
      });
  }

  void _confirm() {
    if (_fired) {
      return;
    }
    _fired = true;
    widget.onConfirmed();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _release() {
    if (!_fired) {
      _controller.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bad = context.statusColors.bad;
    final b = context.b;
    final label = Text(
      widget.label,
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.labelLarge?.copyWith(color: bad),
    );
    return Semantics(
      button: true,
      label: widget.label,
      // Assistive technology cannot hold a pointer down, so it gets the
      // deliberate long-press action instead.
      onLongPress: _confirm,
      child: Listener(
        onPointerDown: (_) => _controller.forward(),
        onPointerUp: (_) => _release(),
        onPointerCancel: (_) => _release(),
        // 38 dp painted inside a 48 dp hit area. The hold progress repaints
        // through the painter's `repaint` listenable, never rebuilding.
        child: Padding(
          padding: const EdgeInsets.symmetric(
            vertical: (kBMinHit - kBButtonHeight) / 2,
          ),
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _HoldPainter(
                progress: _controller,
                fill: b.surf,
                border: bad.withValues(alpha: 0.6),
                hold: bad.withValues(alpha: 0.32),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: kBButtonHeight),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.md,
                    vertical: AppSpace.sm,
                  ),
                  child: Center(child: label),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HoldPainter extends CustomPainter {
  _HoldPainter({
    required this.progress,
    required this.fill,
    required this.border,
    required this.hold,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final Color fill;
  final Color border;
  final Color hold;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(AppRadius.md),
    );
    canvas.drawRRect(rrect, Paint()..color = fill);
    final v = progress.value;
    if (v > 0) {
      canvas
        ..save()
        ..clipRRect(rrect)
        ..drawRect(
          Rect.fromLTWH(0, 0, size.width * v, size.height),
          Paint()..color = hold,
        )
        ..restore();
    }
    canvas.drawRRect(
      rrect.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..color = border,
    );
  }

  @override
  bool shouldRepaint(_HoldPainter old) =>
      old.fill != fill || old.border != border || old.hold != hold;
}
