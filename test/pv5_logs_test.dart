
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/data/models/guest_snapshot.dart';
import 'package:pve_manager/data/models/node_log_entry.dart';
import 'package:pve_manager/data/models/node_task.dart';
import 'package:pve_manager/data/models/paged_result.dart';
import 'package:pve_manager/data/models/proxmox_auth_mode.dart';
import 'package:pve_manager/data/models/pve_admin.dart';
import 'package:pve_manager/data/models/pve_node.dart';
import 'package:pve_manager/data/services/proxmox_api_exception.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/view/node/node_tasks_logs_screen.dart';
import 'package:pve_manager/view/node/task_log_screen.dart';

const _upid = 'UPID:pve:0001:0002:65000000:vzdump:101:root@pam:';

Widget _app(Widget home) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: home,
);

NodeTask _task({bool running = true}) => NodeTask.fromJson({
  'upid': _upid,
  'type': 'vzdump',
  'status': running ? 'running' : 'OK',
});

void main() {
  testWidgets('task log keeps at most kLogLineCap lines', (tester) async {
    final client = _LogClient(100);
    await tester.pumpWidget(
      _app(
        TaskLogScreen(
          client: client,
          node: 'pve',
          refreshInterval: const Duration(milliseconds: 50),
          task: _task(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('line 1'), findsOneWidget);

    client.append(kLogLineCap + 1000);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    final list = tester.widget<ListView>(find.byType(ListView));
    final count =
        (list.childrenDelegate as SliverChildBuilderDelegate)
            .estimatedChildCount!;
    // 5 000 kept lines; the oldest ones are gone.
    expect(count, kLogLineCap);
    expect(find.text('line 1'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a poll without new lines does not rebuild the log', (
    tester,
  ) async {
    final client = _LogClient(5);
    await tester.pumpWidget(
      _app(
        TaskLogScreen(
          client: client,
          node: 'pve',
          refreshInterval: const Duration(milliseconds: 50),
          task: _task(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    final before = tester.widget<Text>(find.text('line 5'));
    final polls = client.logCalls;

    await tester.pump(const Duration(milliseconds: 400));

    expect(client.logCalls, greaterThan(polls)); // it did poll
    expect(
      identical(tester.widget<Text>(find.text('line 5')), before),
      isTrue,
    );

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('node logs use the journal and cap the list', (tester) async {
    final client = _JournalClient();
    await tester.pumpWidget(
      _app(NodeTasksLogsScreen(client: client, node: _node)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Logs'));
    await tester.pumpAndSettle();
    expect(client.endCursors, [null]);
    expect(client.syslogCalls, 0);
    expect(find.text('journal 100'), findsOneWidget);

    // 100 more per page up to the cap of 2 000 entries.
    for (var i = 0; i < 25 && client.endCursors.length < 40; i++) {
      final more = find.text('Load more');
      if (more.evaluate().isEmpty) break;
      await tester.ensureVisible(more);
      await tester.tap(more);
      await tester.pumpAndSettle();
    }
    expect(client.endCursors[1], 'cursor-1');
    expect(client.endCursors.length, kLogEntryCap ~/ 100);
    expect(find.text('Load more'), findsNothing);
  });

  testWidgets('node logs fall back to syslog when the journal 404s', (
    tester,
  ) async {
    final client = _JournalClient(missing: true);
    await tester.pumpWidget(
      _app(NodeTasksLogsScreen(client: client, node: _node)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Logs'));
    await tester.pumpAndSettle();
    expect(client.syslogCalls, 1);
    expect(find.text('syslog line'), findsOneWidget);
  });
}

const _node = PveNode(
  name: 'pve',
  status: 'online',
  cpu: 0,
  memoryUsed: 0,
  memoryTotal: 0,
);

class _LogClient extends ProxmoxClient {
  _LogClient(int count)
    : _lines = [
        for (var i = 0; i < count; i++)
          TaskLogLine(number: i + 1, text: 'line ${i + 1}'),
      ],
      super(
        origin: 'http://127.0.0.1:1',
        username: 'root',
        password: '',
        authMode: ProxmoxAuthMode.apiToken,
        apiTokenId: 'root@pam!t',
        apiTokenSecret: 's',
      );

  final List<TaskLogLine> _lines;
  var logCalls = 0;

  void append(int count) {
    final n = _lines.length;
    for (var i = 0; i < count; i++) {
      _lines.add(TaskLogLine(number: n + i + 1, text: 'line ${n + i + 1}'));
    }
  }

  @override
  Future<TaskStatus> getTaskStatus(String node, String upid) async =>
      const TaskStatus(status: 'running');

  @override
  Future<List<TaskLogLine>> getTaskLog(
    String node,
    String upid, {
    int start = 0,
    int limit = 500,
  }) async {
    logCalls += 1;
    return _lines.skip(start).take(limit).toList();
  }
}

class _JournalClient extends ProxmoxClient {
  _JournalClient({this.missing = false})
    : super(
        origin: 'http://127.0.0.1:1',
        username: 'root',
        password: '',
        authMode: ProxmoxAuthMode.apiToken,
        apiTokenId: 'root@pam!t',
        apiTokenSecret: 's',
      );

  final bool missing;
  final List<String?> endCursors = [];
  var syslogCalls = 0;

  @override
  ProxmoxClient forkSession() => this;

  @override
  void close() {}

  @override
  Future<PagedResult<NodeTask>> getNodeTasks(
    String node, {
    int start = 0,
    int limit = 20,
    int? vmid,
  }) async => const PagedResult<NodeTask>(items: <NodeTask>[], hasMore: false);

  @override
  Future<PagedResult<NodeLogEntry>> getNodeJournal(
    String node, {
    String? endCursor,
    int limit = 100,
  }) async {
    endCursors.add(endCursor);
    if (missing) {
      throw const ProxmoxApiException(
        ProxmoxErrorCode.requestFailed,
        values: {'statusCode': 404},
      );
    }
    final page = endCursors.length;
    return PagedResult<NodeLogEntry>(
      items: [
        for (var i = limit; i >= 1; i--)
          NodeLogEntry(
            lineNumber: i,
            text: page == 1 && i == limit ? 'journal $limit' : 'j$page-$i',
          ),
      ],
      hasMore: true,
      nextCursor: 'cursor-$page',
    );
  }

  @override
  Future<PagedResult<NodeLogEntry>> getNodeSyslog(
    String node, {
    int? start,
    int limit = 30,
  }) async {
    syslogCalls += 1;
    return const PagedResult<NodeLogEntry>(
      items: [NodeLogEntry(lineNumber: 1, text: 'syslog line')],
      hasMore: false,
    );
  }
}
