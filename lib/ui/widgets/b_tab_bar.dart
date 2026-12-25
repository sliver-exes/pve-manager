import 'package:flutter/material.dart';

import 'package:pve_manager/core/ui/motion.dart';
import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/tokens.dart';

/// Tabs: 36 dp high, mono 12 labels, a 2 px accent underline on the active
/// one, a hairline under the bar. Scrolls sideways when the labels do not fit.
class BTabBar extends StatefulWidget {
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
  State<BTabBar> createState() => _BTabBarState();
}

class _BTabBarState extends State<BTabBar> {
  final Map<int, GlobalKey> _keys = {};

  GlobalKey _key(int i) => _keys.putIfAbsent(i, GlobalKey.new);

  @override
  void initState() {
    super.initState();
    _revealSelected(animate: false);
  }

  @override
  void didUpdateWidget(BTabBar old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) {
      _revealSelected(animate: true);
    }
  }

  void _revealSelected({required bool animate}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _keys[widget.index]?.currentContext;
      if (!mounted || ctx == null) {
        return;
      }
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.5,
        duration: animate ? motionDuration(context) : Duration.zero,
        curve: Curves.easeOutCubic,
      );
    });
  }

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
            for (var i = 0; i < widget.labels.length; i++)
              _Tab(
                key: _key(i),
                label: widget.labels[i],
                selected: i == widget.index,
                onTap: () => widget.onChanged(i),
              ),
          ],
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({super.key, required this.label, required this.selected, required this.onTap});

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
