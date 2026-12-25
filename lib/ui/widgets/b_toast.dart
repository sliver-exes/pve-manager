import 'package:flutter/material.dart';

/// Shows a short message in the theme's snack bar (fg fill, bg ink). Replaces
/// a toast that is still up.
void showBToast(
  BuildContext context,
  String message, {
  Duration duration = const Duration(seconds: 2),
  SnackBarAction? action,
}) {
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(message), duration: duration, action: action),
    );
}
