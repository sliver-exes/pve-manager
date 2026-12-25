import 'package:flutter/material.dart';

import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/tokens.dart';

/// Dialog body of direction B: solid surface, hairline border, 12 dp radius,
/// title in the theme's title style, actions right-aligned.
class BDialog extends StatelessWidget {
  const BDialog({
    super.key,
    this.title,
    this.content,
    this.actions = const [],
    this.scrollable = true,
  });

  final Widget? title;
  final Widget? content;
  final List<Widget> actions;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    return AlertDialog(
      title: title,
      content: content,
      actions: actions,
      scrollable: scrollable,
      backgroundColor: b.surf,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.sheet),
        side: BorderSide(color: b.line),
      ),
    );
  }
}

/// Opens a dialog with a plain scrim and a 150 ms fade (90 ms out).
Future<T?> showBDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Color? barrierColor,
}) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierColor: barrierColor ?? Color.fromRGBO(0, 0, 0, dark ? 0.6 : 0.4),
    animationStyle: AnimationStyle(
      curve: BMotion.curve,
      duration: BMotion.enter,
      reverseDuration: BMotion.exit,
    ),
    builder: builder,
  );
}
