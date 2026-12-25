import 'package:flutter/material.dart';

import 'package:pve_manager/core/ui/app_section.dart';

/// Pulsing placeholder cards shown instead of a bare spinner while the first
/// load is running.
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
    final color = Theme.of(context).colorScheme.onSurface;
    Widget bar(double widthFactor, double height) => FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: widthFactor,
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => Container(
            height: height,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.06 + 0.08 * _controller.value),
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
      ),
    );
    return ExcludeSemantics(
      child: IgnorePointer(
        child: ListView.separated(
          key: const Key('skeletonList'),
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          itemCount: widget.count,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, _) => AppSection(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  bar(0.5, 18),
                  const SizedBox(height: 12),
                  bar(0.9, 10),
                  const SizedBox(height: 8),
                  bar(0.7, 10),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
