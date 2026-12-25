import 'package:flutter/material.dart';

import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/tokens.dart';

/// Keyboard-shortcut chip: mono 11 in a 1 px bordered 5 dp box.
class BKbd extends StatelessWidget {
  const BKbd(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: b.surf2,
        borderRadius: BorderRadius.circular(AppRadius.chip),
        border: Border.all(color: b.line),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: kMonoFamily,
            fontSize: 11,
            height: 14 / 11,
            fontWeight: FontWeight.w500,
            color: b.fg2,
          ),
        ),
      ),
    );
  }
}
