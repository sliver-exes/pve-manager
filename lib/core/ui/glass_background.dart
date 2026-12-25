import 'package:flutter/material.dart';

/// Flat page backdrop. Direction B has no gradient or blobs: this paints the
/// theme's scaffold colour and nothing else.
class GlassBackground extends StatelessWidget {
  const GlassBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Theme.of(context).scaffoldBackgroundColor,
    child: child,
  );
}
