import 'dart:async';

import 'package:flutter/material.dart';
import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/theme/app_tokens.dart';
import 'package:pve_manager/core/ui/glass_card.dart';
import 'package:pve_manager/core/ui/glass_chrome.dart';
import 'package:pve_manager/core/widgets/copyable_text.dart';
import 'package:pve_manager/core/widgets/empty_state.dart';
import 'package:pve_manager/core/widgets/status_pill.dart';
import 'package:pve_manager/data/models/dashboard_prefs.dart';
import 'package:pve_manager/data/models/pve_resource.dart';

/// Status filter of the guest list.
enum GuestStatusFilter { all, running, stopped }

/// Sort order of the guest list.
enum GuestSort { vmid, name, cpu, memory, uptime }

/// Guests ordered by [sort]; VMID and name ascending, the rest busiest first.
List<PveResource> sortGuests(List<PveResource> guests, GuestSort sort) {
  final out = [...guests];
  int byName(PveResource a, PveResource b) =>
      a.name.toLowerCase().compareTo(b.name.toLowerCase());
  int byVmid(PveResource a, PveResource b) {
    final x = a.vmid ?? 1 << 40;
    final y = b.vmid ?? 1 << 40;
    return x != y ? x.compareTo(y) : byName(a, b);
  }

  out.sort(switch (sort) {
    GuestSort.vmid => byVmid,
    GuestSort.name => byName,
    GuestSort.cpu =>
      (a, b) =>
          b.cpu.compareTo(a.cpu) != 0 ? b.cpu.compareTo(a.cpu) : byName(a, b),
    GuestSort.memory =>
      (a, b) => b.memoryUsed.compareTo(a.memoryUsed) != 0
          ? b.memoryUsed.compareTo(a.memoryUsed)
          : byName(a, b),
    GuestSort.uptime =>
      (a, b) => b.uptime.compareTo(a.uptime) != 0
          ? b.uptime.compareTo(a.uptime)
          : byName(a, b),
  });
  return out;
}

/// Guests matching [query] (name, VMID or node), [status], [pool] and any of [tags].
List<PveResource> filterGuests(
  List<PveResource> guests, {
  String query = '',
  GuestStatusFilter status = GuestStatusFilter.all,
  String? pool,
  Iterable<String> tags = const [],
}) {
  final wanted = tags.toSet();
  final needle = query.trim().toLowerCase();
  return guests.where((g) {
    if (status == GuestStatusFilter.running && g.status != 'running') {
      return false;
    }
    if (status == GuestStatusFilter.stopped && g.status == 'running') {
      return false;
    }
    if (pool != null && g.pool != pool) {
      return false;
    }
    if (wanted.isNotEmpty && !g.tags.any(wanted.contains)) {
      return false;
    }
    if (needle.isEmpty) {
      return true;
    }
    return g.name.toLowerCase().contains(needle) ||
        g.node.toLowerCase().contains(needle) ||
        '${g.vmid}'.contains(needle);
  }).toList();
}

/// How long typing must pause before the guest list is filtered.
const Duration kGuestSearchDebounce = Duration(milliseconds: 150);

/// The guest search and list as slivers: place it directly in a
/// [CustomScrollView]. Rows are built lazily.
class GuestPanel extends StatefulWidget {
  const GuestPanel({
    required this.guests,
    required this.onSelect,
    this.selectedGuestId,
    this.initial = const DashboardPrefs(),
    this.onChanged,
    super.key,
  });

  /// Filters restored from the last visit, and the callback that saves them.
  final DashboardPrefs initial;
  final ValueChanged<DashboardPrefs>? onChanged;
  final List<PveResource> guests;
  final ValueChanged<PveResource> onSelect;
  final String? selectedGuestId;

  @override
  State<GuestPanel> createState() => _GuestPanelState();
}

class _GuestPanelState extends State<GuestPanel> {
  Timer? _searchDebounce;
  var _query = '';
  late var _status = GuestStatusFilter.values.firstWhere(
    (s) => s.name == widget.initial.status,
    orElse: () => GuestStatusFilter.all,
  );
  late String? _pool = widget.initial.pool;
  late List<String> _tags = [...widget.initial.tags];
  late var _sort = GuestSort.values.firstWhere(
    (s) => s.name == widget.initial.sort,
    orElse: () => GuestSort.vmid,
  );

  @override
  void dispose() {
    _searchDebounce?.cancel();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(kGuestSearchDebounce, () {
      if (mounted) {
        setState(() => _query = value);
      }
    });
  }

  void _save() => widget.onChanged?.call(
    widget.initial.copyWith(
      status: _status.name,
      pool: _pool,
      clearPool: _pool == null,
      tags: _tags,
      sort: _sort.name,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final allGuests = widget.guests;
    if (allGuests.isEmpty) {
      return SliverToBoxAdapter(
        child: EmptyState(text: l10n.noGuests, icon: Icons.dns_rounded),
      );
    }

    final pools = <String>{
      for (final g in allGuests)
        if (g.pool != null) g.pool!,
    }.toList()..sort();
    final activePool = pools.contains(_pool) ? _pool : null;
    final tags = <String>{for (final g in allGuests) ...g.tags}.toList()
      ..sort();
    final activeTags = _tags.where(tags.contains).toList();
    final guests = sortGuests(
      filterGuests(
        allGuests,
        query: _query,
        status: _status,
        pool: activePool,
        tags: activeTags,
      ),
      _sort,
    );
    final filtered =
        _status != GuestStatusFilter.all ||
        activePool != null ||
        activeTags.isNotEmpty;
    String sortLabel(GuestSort s) => switch (s) {
      GuestSort.vmid => l10n.sortVmid,
      GuestSort.name => l10n.sortName,
      GuestSort.cpu => l10n.sortCpu,
      GuestSort.memory => l10n.sortMemory,
      GuestSort.uptime => l10n.sortUptime,
    };

    String statusLabel(GuestStatusFilter f) => switch (f) {
      GuestStatusFilter.all => l10n.filterAll,
      GuestStatusFilter.running => l10n.running,
      GuestStatusFilter.stopped => l10n.stopped,
    };

    final toolbar = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('guestSearchField'),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search_rounded),
                  hintText: l10n.search,
                  isDense: true,
                ),
                onChanged: _onSearchChanged,
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              key: const Key('guestFilterButton'),
              onPressed: () =>
                  _openFilterSheet(pools, tags, sortLabel, statusLabel),
              icon: const Icon(Icons.filter_list_rounded),
              label: Text(l10n.filter),
            ),
          ],
        ),
        if (filtered) ...[
          const SizedBox(height: 4),
          Row(
            key: const Key('guestFilteredBar'),
            children: [
              Icon(
                Icons.filter_alt_rounded,
                size: AppIconSize.chip + 2,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Text(l10n.filtered),
              const Spacer(),
              TextButton(
                key: const Key('guestClearFilters'),
                onPressed: () {
                  setState(() {
                    _status = GuestStatusFilter.all;
                    _pool = null;
                    _tags = [];
                  });
                  _save();
                },
                child: Text(l10n.clearFilters),
              ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        if (guests.isEmpty)
          EmptyState(text: l10n.noMatches, icon: Icons.search_off_rounded),
      ],
    );

    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(child: toolbar),
        if (guests.isNotEmpty) _list(context, guests),
      ],
    );
  }

  void _openFilterSheet(
    List<String> pools,
    List<String> tags,
    String Function(GuestSort) sortLabel,
    String Function(GuestStatusFilter) statusLabel,
  ) {
    final l10n = context.l10n;
    void update(VoidCallback change) {
      setState(change);
      _save();
    }

    showGlassSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheet) {
          void apply(VoidCallback change) {
            update(change);
            setSheet(() {});
          }

          Widget section(String title, List<Widget> chips) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 4),
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              Wrap(spacing: 8, runSpacing: 4, children: chips),
            ],
          );

          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                key: const Key('guestFilterSheet'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  section(l10n.statusLabel, [
                    for (final f in GuestStatusFilter.values)
                      ChoiceChip(
                        key: Key('guestStatusChip-${f.name}'),
                        label: Text(statusLabel(f)),
                        selected: _status == f,
                        onSelected: (_) => apply(() => _status = f),
                      ),
                  ]),
                  if (pools.isNotEmpty)
                    section(l10n.poolLabel, [
                      for (final pool in pools)
                        FilterChip(
                          key: Key('guestPoolChip-$pool'),
                          label: Text(pool),
                          selected: _pool == pool,
                          onSelected: (on) =>
                              apply(() => _pool = on ? pool : null),
                        ),
                    ]),
                  if (tags.isNotEmpty)
                    section(l10n.tags, [
                      for (final t in tags)
                        FilterChip(
                          key: Key('guestTagChip-$t'),
                          label: Text(t),
                          selected: _tags.contains(t),
                          onSelected: (on) => apply(
                            () => _tags = on
                                ? [..._tags, t]
                                : _tags.where((e) => e != t).toList(),
                          ),
                        ),
                    ]),
                  section(l10n.sortBy, [
                    for (final s in GuestSort.values)
                      ChoiceChip(
                        key: Key('guestSortChip-${s.name}'),
                        label: Text(sortLabel(s)),
                        selected: _sort == s,
                        onSelected: (_) => apply(() => _sort = s),
                      ),
                  ]),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// A refresh that changes nothing about a row reuses the very same widget,
  /// so Flutter skips rebuilding it (150 guests used to rebuild every tick).
  final _rowCache = <String, (String, Widget)>{};

  Widget _row(PveResource guest, BorderRadius corners) {
    final selected = guest.id == widget.selectedGuestId;
    final sig =
        '${guest.name}|${guest.type}|${guest.vmid}|${guest.node}|${guest.pool}'
        '|${guest.template}|${guest.status}|$selected|$corners';
    final hit = _rowCache[guest.id];
    if (hit != null && hit.$1 == sig) {
      return hit.$2;
    }
    final row = _GuestTile(
      key: ValueKey('guest-${guest.id}'),
      guest: guest,
      selected: selected,
      corners: corners,
      onTap: () => widget.onSelect(guest),
    );
    _rowCache[guest.id] = (sig, row);
    return row;
  }

  Widget _list(BuildContext context, List<PveResource> guests) {
    // Row corners must follow the card: the sliver card cannot clip them.
    const inner = Radius.circular(AppRadius.card - 1);
    final last = guests.length - 1;
    return SliverGlassCard(
      color: Theme.of(context).colorScheme.surface,
      sliver: SliverList.separated(
        itemCount: guests.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, index) => _row(
          guests[index],
          BorderRadius.vertical(
            top: index == 0 ? inner : Radius.zero,
            bottom: index == last ? inner : Radius.zero,
          ),
        ),
      ),
    );
  }
}

class _GuestTile extends StatelessWidget {
  const _GuestTile({
    super.key,
    required this.guest,
    required this.selected,
    required this.corners,
    required this.onTap,
  });

  final PveResource guest;
  final bool selected;
  final BorderRadius corners;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      shape: RoundedRectangleBorder(borderRadius: corners),
      selected: selected,
      selectedTileColor: Theme.of(
        context,
      ).colorScheme.primaryContainer.withValues(alpha: 0.42),
      leading: CircleAvatar(
        radius: 18,
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Icon(
          guest.type == 'qemu'
              ? Icons.desktop_windows_rounded
              : Icons.inventory_2_rounded,
          size: AppIconSize.list,
        ),
      ),
      title: Text(guest.name, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '${localizedResourceType(context.l10n, guest.type)} '
        '${guest.vmid} · ${guest.node}'
        '${guest.pool == null ? '' : ' · ${guest.pool}'}',
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (guest.template) ...[
            Container(
              key: Key('guestTemplateBadge-${guest.vmid}'),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.secondaryContainer,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                context.l10n.templateBadge,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSecondaryContainer,
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
          StatusPill(status: guest.status),
        ],
      ),
      onTap: onTap,
      onLongPress: () => copyToClipboard(context, guest.name),
    );
  }
}
