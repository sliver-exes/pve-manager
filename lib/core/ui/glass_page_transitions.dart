import 'package:flutter/material.dart';

import 'package:pve_manager/ui/transitions.dart';

export 'package:pve_manager/ui/transitions.dart'
    show BPageTransitionsBuilder, kBPageTransitions;

/// Compatibility name of [BPageTransitionsBuilder] (fade 150 ms plus a 6 px
/// slide; see lib/ui/transitions.dart).
class GlassPageTransitionsBuilder extends BPageTransitionsBuilder {
  const GlassPageTransitionsBuilder();
}

/// Compatibility name for Android's page motion: the framework's predictive
/// back builder, unchanged.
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
  ) => _system.buildTransitions<T>(
    route,
    context,
    animation,
    secondaryAnimation,
    child,
  );
}
