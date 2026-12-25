import 'package:flutter/material.dart';
import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/utils/formatters.dart';
import 'package:pve_manager/core/widgets/copyable_text.dart';
import 'package:pve_manager/data/models/node_task.dart';
import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/widgets/b_row.dart';
import 'package:pve_manager/ui/widgets/b_status_dot.dart';

/// One task in a node or guest task list. Dot colours come from the
/// theme-aware palette so they stay readable in the light theme.
class TaskRow extends StatelessWidget {
  const TaskRow({required this.task, required this.onOpen, super.key});

  final NodeTask task;
  final ValueChanged<NodeTask> onOpen;

  @override
  Widget build(BuildContext context) {
    final status = task.isRunning ? 'running' : task.status;
    final p = context.b.p;
    final color = switch (status) {
      'running' || 'OK' => p.ok,
      final String w when w.startsWith('WARNINGS') => p.warn,
      _ => p.bad,
    };
    return BRow(
      onTap: () => onOpen(task),
      onLongPress: () => copyToClipboard(context, task.upid),
      leading: BStatusDot(color: color),
      title: Text(task.type),
      subtitle: Text('${task.user} · ${timestamp(task.startTime)}'),
      // Capped so a long status at a large text scale wraps instead of
      // squeezing the title to nothing.
      trailing: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.4,
        ),
        child: Text(
          localizedStatus(context.l10n, status),
          style: Theme.of(context).textTheme.bodySmall,
          textAlign: TextAlign.end,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}
