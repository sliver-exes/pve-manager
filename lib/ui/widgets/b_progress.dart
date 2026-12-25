import 'package:flutter/material.dart';

import 'package:pve_manager/l10n/generated/app_localizations.dart';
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
    this.semanticLabel,
  }) : indeterminate = false;

  /// A bar for work of unknown length: a short segment slides along the
  /// track. One controller drives a repaint-only painter (no rebuilds); with
  /// reduced motion the segment stays still.
  const BProgress.indeterminate({
    super.key,
    this.color,
    this.height = 6,
    this.semanticLabel,
  })  : value = null,
        duration = Duration.zero,
        indeterminate = true;

  /// True for [BProgress.indeterminate].
  final bool indeterminate;

  /// 0..1, or null for an empty track.
  final double? value;

  /// Fill colour; defaults to the accent.
  final Color? color;
  final double height;
  final Duration duration;

  /// Announced by screen readers. The indeterminate bar falls back to
  /// "Loading".
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    final fill = color ?? b.accent;
    if (indeterminate) {
      final label = semanticLabel ??
          Localizations.of<AppLocalizations>(context, AppLocalizations)
              ?.progressLoading;
      return Semantics(
        label: label,
        liveRegion: true,
        child: _BIndeterminateBar(
          fill: fill,
          track: b.track,
          height: height,
          animate: !MediaQuery.disableAnimationsOf(context),
        ),
      );
    }
    final target = (value ?? 0).clamp(0.0, 1.0);
    final d = MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
    return Semantics(
      label: semanticLabel,
      value: value == null ? null : '${(target * 100).round()}%',
      child: RepaintBoundary(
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

class _BIndeterminateBar extends StatefulWidget {
  const _BIndeterminateBar({
    required this.fill,
    required this.track,
    required this.height,
    required this.animate,
  });

  final Color fill;
  final Color track;
  final double height;
  final bool animate;

  @override
  State<_BIndeterminateBar> createState() => _BIndeterminateBarState();
}

class _BIndeterminateBarState extends State<_BIndeterminateBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(_BIndeterminateBar old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (widget.animate) {
      if (!_controller.isAnimating) {
        _controller.repeat();
      }
    } else {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: CustomPaint(
          painter: BIndeterminatePainter(
            progress: _controller,
            fill: widget.fill,
            track: widget.track,
          ),
        ),
      ),
    );
  }
}

/// Track plus a segment 40 % of the width that slides from off the left edge
/// to off the right edge, clipped to the track.
class BIndeterminatePainter extends CustomPainter {
  BIndeterminatePainter({
    required this.progress,
    required this.fill,
    required this.track,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final Color fill;
  final Color track;

  static const double segment = 0.4;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Radius.circular(size.height / 2);
    final bar = RRect.fromRectAndRadius(Offset.zero & size, r);
    canvas.drawRRect(bar, Paint()..color = track);
    final w = size.width * segment;
    final x = -w + (size.width + w) * Curves.easeInOut.transform(progress.value);
    canvas.save();
    canvas.clipRRect(bar);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(x, 0, w, size.height), r),
      Paint()..color = fill,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(BIndeterminatePainter old) =>
      old.fill != fill || old.track != track;
}
