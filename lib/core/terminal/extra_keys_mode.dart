import 'package:flutter/widgets.dart';

/// When the terminal's extra-keys bar is shown.
enum ExtraKeysBarMode {
  /// Only while the on-screen keyboard is up (hardware keyboards get the
  /// full screen).
  auto,

  /// Always shown, like Termux. The default.
  always,
  never;

  static ExtraKeysBarMode fromName(String? name) => values.firstWhere(
    (m) => m.name == name,
    orElse: () => ExtraKeysBarMode.always,
  );

  bool visibleFor(double keyboardInset) => switch (this) {
    ExtraKeysBarMode.auto => keyboardInset > 0,
    ExtraKeysBarMode.always => true,
    ExtraKeysBarMode.never => false,
  };
}

/// Shows [child] (the extra-keys bar) according to [mode] and
/// [keyboardInset], the `MediaQuery.viewInsets.bottom` read ABOVE the Scaffold
/// (the Scaffold strips that inset from its body's MediaQuery).
class ExtraKeysBarGate extends StatelessWidget {
  const ExtraKeysBarGate({
    required this.mode,
    required this.keyboardInset,
    required this.child,
    super.key,
  });

  final ExtraKeysBarMode mode;
  final double keyboardInset;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      mode.visibleFor(keyboardInset) ? child : const SizedBox.shrink();
}
