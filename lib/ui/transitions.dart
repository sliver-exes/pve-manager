import 'package:flutter/material.dart';

import 'package:pve_manager/ui/tokens.dart';

/// Page transition of direction B: 150 ms fade plus a 6 px slide in, 90 ms
/// fade out. The curves are created once per route in a stateful wrapper, not
/// on every call of [buildTransitions]. Dialog-like routes only fade.
class BPageTransitionsBuilder extends PageTransitionsBuilder {
  const BPageTransitionsBuilder();

  @override
  Duration get transitionDuration => BMotion.enter;

  @override
  Duration get reverseTransitionDuration => BMotion.exit;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final dialogLike = route.fullscreenDialog || !route.opaque;
    if (MediaQuery.disableAnimationsOf(context)) {
      return dialogLike ? child : _OpaquePage(child: child);
    }
    return _BTransition(
      animation: animation,
      slide: !dialogLike,
      child: dialogLike ? child : _OpaquePage(child: child),
    );
  }
}

class _BTransition extends StatefulWidget {
  const _BTransition({
    required this.animation,
    required this.slide,
    required this.child,
  });

  final Animation<double> animation;
  final bool slide;
  final Widget child;

  @override
  State<_BTransition> createState() => _BTransitionState();
}

class _BTransitionState extends State<_BTransition> {
  late CurvedAnimation _curved;

  @override
  void initState() {
    super.initState();
    _bind();
  }

  void _bind() {
    _curved = CurvedAnimation(
      parent: widget.animation,
      curve: BMotion.curve,
      reverseCurve: Curves.linear,
    );
  }

  @override
  void didUpdateWidget(_BTransition old) {
    super.didUpdateWidget(old);
    if (old.animation != widget.animation) {
      _curved.dispose();
      _bind();
    }
  }

  @override
  void dispose() {
    _curved.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final faded = FadeTransition(opacity: _curved, child: widget.child);
    if (!widget.slide) {
      return faded;
    }
    // A 6 px nudge: translate in logical pixels, transform only.
    return AnimatedBuilder(
      animation: _curved,
      child: faded,
      builder: (context, child) => Transform.translate(
        offset: Offset(0, BMotion.nudge * (1 - _curved.value)),
        child: child,
      ),
    );
  }
}

/// Solid page backdrop so two overlapping pages never show through each other.
class _OpaquePage extends StatelessWidget {
  const _OpaquePage({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Theme.of(context).scaffoldBackgroundColor,
    child: child,
  );
}

/// The transitions of the app: Android keeps the framework's predictive back
/// builder (decision: custom motion must not replace it); every other platform
/// uses [BPageTransitionsBuilder].
const PageTransitionsTheme kBPageTransitions = PageTransitionsTheme(
  builders: {
    TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
    TargetPlatform.iOS: BPageTransitionsBuilder(),
    TargetPlatform.linux: BPageTransitionsBuilder(),
    TargetPlatform.macOS: BPageTransitionsBuilder(),
    TargetPlatform.windows: BPageTransitionsBuilder(),
  },
);
