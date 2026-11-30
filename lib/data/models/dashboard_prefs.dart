import 'dart:convert';

/// Where the user left a server's dashboard: guest filters, the node open in
/// the split layout and the Tasks/Logs tab. Stored per server origin + user.
class DashboardPrefs {
  const DashboardPrefs({
    this.status = 'all',
    this.pool,
    this.tag,
    this.sort = 'name',
    this.node,
    this.tasksTab = 0,
  });

  factory DashboardPrefs.decode(String? raw) {
    if (raw == null || raw.isEmpty) {
      return const DashboardPrefs();
    }
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return DashboardPrefs(
        status: m['status'] as String? ?? 'all',
        pool: m['pool'] as String?,
        tag: m['tag'] as String?,
        sort: m['sort'] as String? ?? 'name',
        node: m['node'] as String?,
        tasksTab: (m['tasksTab'] as num?)?.toInt().clamp(0, 1) ?? 0,
      );
    } on Object {
      return const DashboardPrefs();
    }
  }

  final String status;
  final String? pool;
  final String? tag;
  final String sort;
  final String? node;
  final int tasksTab;

  String encode() => jsonEncode({
    'status': status,
    'pool': pool,
    'tag': tag,
    'sort': sort,
    'node': node,
    'tasksTab': tasksTab,
  });

  /// [pool], [tag] and [node] can be cleared with [clearPool] and friends.
  DashboardPrefs copyWith({
    String? status,
    String? pool,
    bool clearPool = false,
    String? tag,
    bool clearTag = false,
    String? sort,
    String? node,
    int? tasksTab,
  }) => DashboardPrefs(
    status: status ?? this.status,
    pool: clearPool ? null : (pool ?? this.pool),
    tag: clearTag ? null : (tag ?? this.tag),
    sort: sort ?? this.sort,
    node: node ?? this.node,
    tasksTab: tasksTab ?? this.tasksTab,
  );
}
