import 'package:flutter/material.dart';

import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/tokens.dart';

class BNavItem {
  const BNavItem({required this.icon, required this.label, this.selectedIcon});

  final IconData icon;
  final IconData? selectedIcon;
  final String label;
}

/// Bottom bar: 78 dp (18 dp of it bottom padding), hairline on top, mono
/// 10.5 labels and a 2 px accent marker that slides between items. Only the
/// marker moves (a transform, 150 ms); the static glow above it is painted
/// once.
class BNavBar extends StatelessWidget {
  const BNavBar({
    super.key,
    required this.items,
    required this.index,
    required this.onChanged,
  });

  final List<BNavItem> items;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    final n = items.length;
    final inset = MediaQuery.viewPaddingOf(context).bottom;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : BMotion.marker;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: b.bg,
        border: Border(top: BorderSide(color: b.line)),
      ),
      child: SizedBox(
        height: kBNavHeight - 18 + (inset > 18 ? inset : 18),
        child: Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: 24,
              child: RepaintBoundary(
                child: FractionallySizedBox(
                  widthFactor: 1 / n,
                  alignment: Alignment.topLeft,
                  child: AnimatedSlide(
                    offset: Offset(index.toDouble(), 0),
                    duration: duration,
                    curve: BMotion.curve,
                    child: FractionallySizedBox(
                      widthFactor: 0.56,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              b.accent.withValues(alpha: 0.2),
                              b.accent.withValues(alpha: 0),
                            ],
                          ),
                        ),
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: SizedBox(
                            height: 2,
                            width: double.infinity,
                            child: ColoredBox(color: b.accent),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Row(
              children: [
                for (var i = 0; i < n; i++)
                  Expanded(
                    child: _Item(
                      item: items[i],
                      selected: i == index,
                      onTap: () => onChanged(i),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({required this.item, required this.selected, required this.onTap});

  final BNavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    final color = selected ? b.fg : b.fg3Text;
    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        splashFactory: NoSplash.splashFactory,
        highlightColor: b.surf2,
        child: Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Column(
            children: [
              Icon(
                selected ? (item.selectedIcon ?? item.icon) : item.icon,
                size: 22,
                color: selected ? b.accent : b.fg3Text,
              ),
              const SizedBox(height: 4),
              Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: kMonoFamily,
                  fontSize: 10.5,
                  height: 14 / 10.5,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
