import 'package:flutter/widgets.dart';

/// Padding for a scrolling page body: [all] on every side, plus the system
/// bottom inset (gesture bar / nav bar) so the last card can scroll fully
/// clear of it instead of ending underneath.
EdgeInsets pageScrollPadding(BuildContext context, {double all = 16}) {
  final inset = MediaQuery.viewPaddingOf(context).bottom;
  return EdgeInsets.fromLTRB(all, all, all, all + inset);
}
