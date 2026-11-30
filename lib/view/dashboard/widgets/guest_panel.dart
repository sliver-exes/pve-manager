import 'package:flutter/material.dart';

import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/core/widgets/empty_state.dart';
import 'package:pve_manager/core/widgets/status_pill.dart';
import 'package:pve_manager/core/ui/app_section.dart';
import 'package:pve_manager/core/theme/app_tokens.dart';
import 'package:pve_manager/core/widgets/menu_row.dart';
import 'package:pve_manager/data/models/dashboard_prefs.dart';

/// Status filter of the guest list.
enum GuestStatusFilter { all, running, stopped }

/// Sort order of the guest list.
enum GuestSort { name, cpu, memory, uptime }

/// Guests ordered by [sort]; name is ascending, the rest busiest first.
List<PveResource> sortGuests(List<PveResource> guests, GuestSort sort) {
  final out = [...guests];
  int byName(PveResource a, PveResource b) =>
      a.name.toLowerCase().compareTo(b.name.toLowerCase());
  out.sort(switch (sort) {
    GuestSort.name => byName,
    GuestSort.cpu => (a, b) => b.cpu.compareTo(a.cpu) != 0
        ? b.cpu.compareTo(a.cpu)
        : byName(a, b),
    GuestSort.memory => (a, b) => b.memoryUsed.compareTo(a.memoryUsed) != 0
        ? b.memoryUsed.compareTo(a.memoryUsed)
        : byName(a, b),
    GuestSort.uptime => (a, b) => b.uptime.compareTo(a.uptime) != 0
        ? b.uptime.compareTo(a.uptime)
        : byName(a, b),
  });
  return out;
}

/// Guests matching [query] (name, VMID or node), [status], [pool] and [tag].
List<PveResource> filterGuests(
  List<PveResource> guests, {
  String query = '',
  GuestStatusFilter status = GuestStatusFilter.all,
  String? pool,
  String? tag,
}) {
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
    if (tag != null && !g.tags.contains(tag)) {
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
  var _query = '';
  late var _status = GuestStatusFilter.values.firstWhere(
    (s) => s.name == widget.initial.status,
    orElse: () => GuestStatusFilter.all,
  );
  late String? _pool = widget.initial.pool;
  late String? _tag = widget.initial.tag;
  late var _sort = GuestSort.values.firstWhere(
    (s) => s.name == widget.initial.sort,
    orElse: () => GuestSort.name,
  );

  void _save() => widget.onChanged?.call(
    widget.initial.copyWith(
      status: _status.name,
      pool: _pool,
      clearPool: _pool == null,
      tag: _tag,
      clearTag: _tag == null,
      sort: _sort.name,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final allGuests = widget.guests;
    if (allGuests.isEmpty) {
      return EmptyState(text: l10n.noGuests, icon: Icons.dns_rounded);
    }

    final pools = <String>{
      for (final g in allGuests)
        if (g.pool != null) g.pool!,
    }.toList()..sort();
    final activePool = pools.contains(_pool) ? _pool : null;
    final tags = <String>{for (final g in allGuests) ...g.tags}.toList()
      ..sort();
    final activeTag = tags.contains(_tag) ? _tag : null;
    final guests = sortGuests(
      filterGuests(
        allGuests,
        query: _query,
        status: _status,
        pool: activePool,
        tag: activeTag,
      ),
      _sort,
    );
    String sortLabel(GuestSort s) => switch (s) {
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          key: const Key('guestSearchField'),
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search_rounded),
            hintText: l10n.search,
            isDense: true,
            suffixIcon: PopupMenuButton<GuestSort>(
              key: const Key('guestSortMenu'),
              tooltip: l10n.sortBy,
              icon: const Icon(Icons.sort_rounded),
              initialValue: _sort,
              onSelected: (s) {
                setState(() => _sort = s);
                _save();
              },
              itemBuilder: (_) => [
                for (final s in GuestSort.values)
                  PopupMenuItem(
                    value: s,
                    child: MenuRow(
                      icon: s == _sort
                          ? Icons.check_rounded
                          : Icons.circle_outlined,
                      label: sortLabel(s),
                    ),
                  ),
              ],
            ),
          ),
          onChanged: (value) => setState(() => _query = value),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final f in GuestStatusFilter.values)
              ChoiceChip(
                key: Key('guestStatusChip-${f.name}'),
                avatar: Icon(
                  switch (f) {
                    GuestStatusFilter.all => Icons.apps_rounded,
                    GuestStatusFilter.running => Icons.play_circle_rounded,
                    GuestStatusFilter.stopped => Icons.stop_circle_rounded,
                  },
                  size: AppIconSize.chip + 2,
                ),
                label: Text(statusLabel(f)),
                selected: _status == f,
                onSelected: (_) {
                  setState(() => _status = f);
                  _save();
                },
              ),
            for (final pool in pools)
              FilterChip(
                key: Key('guestPoolChip-$pool'),
                avatar: const Icon(
                  Icons.folder_rounded,
                  size: AppIconSize.chip + 2,
                ),
                label: Text(l10n.filterPool(pool)),
                selected: activePool == pool,
                onSelected: (on) {
                  setState(() => _pool = on ? pool : null);
                  _save();
                },
              ),
            for (final t in tags)
              FilterChip(
                key: Key('guestTagChip-$t'),
                avatar: const Icon(
                  Icons.sell_rounded,
                  size: AppIconSize.chip + 2,
                ),
                label: Text(t),
                selected: activeTag == t,
                onSelected: (on) {
                  setState(() => _tag = on ? t : null);
                  _save();
                },
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (guests.isEmpty)
          EmptyState(text: l10n.noMatches, icon: Icons.search_off_rounded)
        else
          _list(context, guests),
      ],
    );
  }

  Widget _list(BuildContext context, List<PveResource> guests) {
    return AppSection(
      color: Theme.of(context).colorScheme.surface,
      child: ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: guests.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final guest = guests[index];
          final selected = guest.id == widget.selectedGuestId;
          return ListTile(
            selected: selected,
            selectedTileColor: Theme.of(
              context,
            ).colorScheme.primaryContainer.withValues(alpha: 0.42),
            leading: CircleAvatar(
              radius: 18,
              backgroundColor: Theme.of(
                context,
              ).colorScheme.surfaceContainerHighest,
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
            trailing: StatusPill(status: guest.status),
            onTap: () => widget.onSelect(guest),
          );
        },
      ),
    );
  }
}
