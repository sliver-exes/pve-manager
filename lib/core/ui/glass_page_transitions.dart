import 'package:flutter/material.dart';

import 'package:pve_manager/core/ui/glass_background.dart';
import 'package:pve_manager/core/ui/motion.dart';

/// Page transition: fade plus a small upward slide. Every page brings its own
/// opaque [GlassBackground], so two overlapping pages never show through each
/// other and the static background is painted once per page.
class GlassPageTransitionsBuilder extends PageTransitionsBuilder {
  const GlassPageTransitionsBuilder();

  static final _slide = Tween<Offset>(
    begin: const Offset(0, 0.04),
    end: Offset.zero,
  ).chain(CurveTween(curve: kEmphasized));

  @override
  Duration get transitionDuration => kPageMotion;

  @override
  Duration get reverseTransitionDuration => kPageMotion;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return route.fullscreenDialog || route.opaque == false
          ? child
          : GlassBackground(child: child);
    }
    // Dialog-like routes keep their own barrier and are not wrapped.
    if (route.fullscreenDialog || route.opaque == false) {
      return FadeTransition(opacity: animation, child: child);
    }
    return FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: kEmphasized),
      child: SlideTransition(
        position: animation.drive(_slide),
        child: GlassBackground(child: child),
      ),
    );
  }
}

/// Android: the system's own page motion (slide, plus the predictive back
/// gesture) from Flutter's [PredictiveBackPageTransitionsBuilder]. Every page
/// still brings its own opaque [GlassBackground], so the two overlapping pages
/// never show through each other.
class NativePageTransitionsBuilder extends PageTransitionsBuilder {
  const NativePageTransitionsBuilder();

  static const _system = PredictiveBackPageTransitionsBuilder();

  @override
  Duration get transitionDuration => _system.transitionDuration;

  @override
  Duration get reverseTransitionDuration => _system.reverseTransitionDuration;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final dialogLike = route.fullscreenDialog || !route.opaque;
    final page = dialogLike ? child : GlassBackground(child: child);
    if (MediaQuery.disableAnimationsOf(context)) {
      return page;
    }
    return _system.buildTransitions<T>(
      route,
      context,
      animation,
      secondaryAnimation,
      page,
    );
  }
}
