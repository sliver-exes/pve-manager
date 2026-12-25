import 'package:flutter/material.dart';

import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/tokens.dart';

/// Tabs: 36 dp high, mono 12 labels, a 2 px accent underline on the active
/// one, a hairline under the bar. Scrolls sideways when the labels do not fit.
class BTabBar extends StatelessWidget {
  const BTabBar({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
  });

  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: b.line)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
        child: Row(
          children: [
            for (var i = 0; i < labels.length; i++)
              _Tab(
                label: labels[i],
                selected: i == index,
                onTap: () => onChanged(i),
              ),
          ],
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      inMutuallyExclusiveGroup: true,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        splashFactory: NoSplash.splashFactory,
        highlightColor: b.surf2,
        // 36 dp painted, bottom-aligned, inside a 48 dp hit area.
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: kBMinHit),
          child: SizedBox(
            height: kBMinHit,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: SizedBox(
                height: kBTabHeight,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: selected ? b.accent : Colors.transparent,
                        width: 2,
                      ),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
                    child: Center(
                      widthFactor: 1,
                      child: Text(
                        label,
                        maxLines: 1,
                        style: TextStyle(
                          fontFamily: kMonoFamily,
                          fontSize: 12,
                          height: 16 / 12,
                          fontWeight: FontWeight.w600,
                          color: selected ? b.fg : b.fg3Text,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
