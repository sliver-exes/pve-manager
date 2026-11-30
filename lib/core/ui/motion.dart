import 'package:flutter/material.dart';

/// Standard motion: 200 ms state changes, 280 ms page changes, emphasized
/// easing. Every duration collapses to zero when the system "Remove
/// animations" setting is on.
const Duration kStateMotion = Duration(milliseconds: 200);
const Duration kPageMotion = Duration(milliseconds: 280);
/// Content swaps (loading -> content, text changes): a plain short fade.
const Duration kSwapMotion = Duration(milliseconds: 150);
const Curve kEmphasized = Curves.easeInOutCubicEmphasized;

Duration motionDuration(
  BuildContext context, [
  Duration normal = kStateMotion,
]) => MediaQuery.disableAnimationsOf(context) ? Duration.zero : normal;

/// Crossfades between children that have different keys (loading, content,
/// error). Same key means no animation, so a refresh never flashes. Keeps the
/// parent's tight constraints.
class SmoothSwitcher extends StatelessWidget {
  const SmoothSwitcher({
    required this.child,
    this.alignment = Alignment.center,
    super.key,
  });

  final Widget child;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: motionDuration(context, kSwapMotion),
    switchInCurve: Curves.easeOut,
    switchOutCurve: Curves.easeOut,
    layoutBuilder: (current, previous) => Stack(
      fit: StackFit.passthrough,
      alignment: alignment,
      children: [...previous, ?current],
    ),
    child: child,
  );
}

/// Size-and-fade for something that appears and disappears (banner, button).
class SmoothReveal extends StatelessWidget {
  const SmoothReveal({required this.show, required this.child, super.key});

  final bool show;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final d = motionDuration(context);
    return AnimatedSize(
      duration: d,
      curve: kEmphasized,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: d,
        transitionBuilder: (c, a) => FadeTransition(opacity: a, child: c),
        child: show
            ? KeyedSubtree(key: const ValueKey('shown'), child: child)
            : const SizedBox(key: ValueKey('hidden'), width: double.infinity),
      ),
    );
  }
}
