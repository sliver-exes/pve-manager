import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:pve_manager/ui/tokens.dart';

/// Text field of direction B: 8 dp outlined, about 40 dp painted, hairline
/// border and an accent border when focused (all from the input theme).
class BInput extends StatelessWidget {
  const BInput({
    super.key,
    this.controller,
    this.focusNode,
    this.hint,
    this.label,
    this.errorText,
    this.prefixIcon,
    this.suffix,
    this.onChanged,
    this.onSubmitted,
    this.keyboardType,
    this.inputFormatters,
    this.obscureText = false,
    this.enabled = true,
    this.autofocus = false,
    this.maxLines = 1,
    this.mono = false,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? hint;
  final String? label;
  final String? errorText;
  final IconData? prefixIcon;
  final Widget? suffix;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final bool obscureText;
  final bool enabled;
  final bool autofocus;
  final int? maxLines;

  /// Mono text for hosts, ids and paths.
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).textTheme.bodyMedium;
    return TextField(
      controller: controller,
      focusNode: focusNode,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      obscureText: obscureText,
      enabled: enabled,
      autofocus: autofocus,
      maxLines: maxLines,
      style: mono ? base?.copyWith(fontFamily: kMonoFamily) : base,
      decoration: InputDecoration(
        hintText: hint,
        labelText: label,
        errorText: errorText,
        prefixIcon: prefixIcon == null ? null : Icon(prefixIcon, size: 18),
        // suffixIcon, not suffix: a plain suffix is hidden until the label
        // floats, so a trailing action would vanish on an empty field.
        suffixIcon: suffix,
      ),
    );
  }
}
