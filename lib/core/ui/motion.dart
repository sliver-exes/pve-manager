import 'package:flutter/material.dart';

import 'package:pve_manager/ui/tokens.dart';

/// Standard motion of direction B: 150 ms for state and page changes (90 ms
/// out), one curve. Every duration collapses to zero when the system "Remove
/// animations" setting is on.
const Duration kStateMotion = BMotion.enter;
const Duration kPageMotion = BMotion.enter;

/// Content swaps (loading -> content, text changes): a plain short fade.
const Duration kSwapMotion = kStateMotion;
const Curve kEmphasized = BMotion.curve;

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
    duration: motionDuration(context),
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
