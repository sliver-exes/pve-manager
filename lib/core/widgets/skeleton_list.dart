import 'package:flutter/material.dart';

import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/tokens.dart';
import 'package:pve_manager/ui/widgets/b_section.dart';

/// Pulsing placeholder panels shown instead of a bare spinner while the first
/// load is running. One controller, one repaint boundary around the list.
class SkeletonList extends StatefulWidget {
  const SkeletonList({this.count = 4, super.key});

  final int count;

  @override
  State<SkeletonList> createState() => _SkeletonListState();
}

class _SkeletonListState extends State<SkeletonList>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller
        ..stop()
        ..value = 0.5;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = context.b.fg;
    return Semantics(
      label: Localizations.of<AppLocalizations>(
        context,
        AppLocalizations,
      )?.progressLoading,
      liveRegion: true,
      child: ExcludeSemantics(
        child: IgnorePointer(
          child: RepaintBoundary(
            child: ListView.separated(
              key: const Key('skeletonList'),
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.all(AppSpace.lg),
              itemCount: widget.count,
              separatorBuilder: (_, _) => const SizedBox(height: AppSpace.md),
              itemBuilder: (context, _) => BPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Bar(_controller, color, 0.5, 14),
                    const SizedBox(height: AppSpace.md),
                    _Bar(_controller, color, 0.9, 10),
                    const SizedBox(height: AppSpace.sm),
                    _Bar(_controller, color, 0.7, 10),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One bar. It repaints from the shared [animation]; no per-bar builder and
/// no rebuild per frame.
class _Bar extends StatelessWidget {
  const _Bar(this.animation, this.color, this.widthFactor, this.height);

  final Animation<double> animation;
  final Color color;
  final double widthFactor;
  final double height;

  @override
  Widget build(BuildContext context) => FractionallySizedBox(
    alignment: Alignment.centerLeft,
    widthFactor: widthFactor,
    child: SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _BarPainter(animation, color)),
    ),
  );
}

class _BarPainter extends CustomPainter {
  _BarPainter(this.animation, this.color) : super(repaint: animation);

  final Animation<double> animation;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset.zero & size,
        const Radius.circular(AppRadius.chip),
      ),
      Paint()..color = color.withValues(alpha: 0.05 + 0.07 * animation.value),
    );
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.animation != animation || old.color != color;
}
