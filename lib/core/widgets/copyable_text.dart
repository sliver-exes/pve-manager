import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:pve_manager/core/l10n/l10n_extensions.dart';

/// Copies [value] to the clipboard and shows a "Copied" toast.
Future<void> copyToClipboard(BuildContext context, String value) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final label = context.l10n.valueCopied;
  await Clipboard.setData(ClipboardData(text: value));
  unawaited(HapticFeedback.selectionClick());
  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(label), duration: const Duration(seconds: 1)),
    );
}

/// Text that copies [copyValue] (default: [text]) on long press.
class CopyableText extends StatelessWidget {
  const CopyableText(
    this.text, {
    this.copyValue,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
    super.key,
  });

  final String text;
  final String? copyValue;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: () => copyToClipboard(context, copyValue ?? text),
      child: Text(
        text,
        style: style,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
      ),
    );
  }
}
