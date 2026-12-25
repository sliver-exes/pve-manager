import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/data/models/guest_snapshot.dart';
import 'package:pve_manager/data/models/node_log_entry.dart';
import 'package:pve_manager/data/models/node_task.dart';
import 'package:pve_manager/data/models/paged_result.dart';
import 'package:pve_manager/data/models/proxmox_auth_mode.dart';
import 'package:pve_manager/data/models/pve_admin.dart';
import 'package:pve_manager/data/models/pve_node.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/view/guest/guest_tasks_screen.dart';
import 'package:pve_manager/view/node/node_tasks_logs_screen.dart';

const _node = PveNode(
  name: 'pve',
  status: 'online',
  cpu: 0,
  memoryUsed: 0,
  memoryTotal: 0,
);

Widget _app(ProxmoxClient client) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: NodeTasksLogsScreen(client: client, node: _node),
);

NodeTask _task(int id) => NodeTask.fromJson({
  'upid': 'UPID:pve:0001:000$id:65000000:task$id:101:root@pam:',
  'type': 'task$id',
  'user': 'root@pam',
  'status': 'OK',
  'starttime': 1,
  'endtime': 2,
});

void main() {
  testWidgets('a failed load-more shows the message and keeps the rows', (
    tester,
  ) async {
    final client = _Fake()..failMore = true;
    await tester.pumpWidget(_app(client));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Load more'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('listLoadMoreError')), findsOneWidget);
    expect(find.text('task0'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('the tasks tab keeps its scroll position across tabs', (
    tester,
  ) async {
    final client = _Fake(count: 40);
    await tester.pumpWidget(_app(client));
    await tester.pumpAndSettle();
    final scrollable = find.descendant(
      of: find.byKey(const PageStorageKey<String>('nodeTasksList')),
      matching: find.byType(Scrollable),
    );
    await tester.drag(scrollable, const Offset(0, -400));
    await tester.pumpAndSettle();
    final before = tester.state<ScrollableState>(scrollable).position.pixels;
    expect(before, greaterThan(0));

    await tester.tap(find.text('Logs'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tasks').first);
    await tester.pumpAndSettle();
    expect(
      tester.state<ScrollableState>(scrollable).position.pixels,
      before,
    );
    expect(client.taskCalls, 1);
  });

  testWidgets('a refresh during a load runs once after it', (tester) async {
    final client = _Fake()..hold = Completer<void>();
    await tester.pumpWidget(_app(client));
    await tester.pump();
    expect(client.taskCalls, 1);

    await tester.tap(find.byTooltip('Refresh'));
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pump();
    expect(client.taskCalls, 1);

    client.hold!.complete();
    client.hold = null;
    await tester.pumpAndSettle();
    expect(client.taskCalls, 2);
    expect(find.text('task0'), findsOneWidget);
  });

  testWidgets('back from a task log refreshes in place', (tester) async {
    final client = _Fake();
    await tester.pumpWidget(_app(client));
    await tester.pumpAndSettle();
    await tester.tap(find.text('task0'));
    await tester.pumpAndSettle();

    client.hold = Completer<void>();
    await tester.pageBack();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(client.taskCalls, 2);
    // Rows stay while the refresh is pending.
    expect(find.text('task0'), findsOneWidget);
    client.hold!.complete();
    await tester.pumpAndSettle();
    expect(find.text('task0'), findsOneWidget);
  });

  testWidgets('guest tasks keep their rows while a reload is running', (
    tester,
  ) async {
    final client = _Fake();
    final guest = PveResource.fromJson({
      'type': 'qemu',
      'vmid': 101,
      'node': 'pve',
      'name': 'web',
    });
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: GuestTasksScreen(client: client, guest: guest),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('task0'), findsOneWidget);

    client.hold = Completer<void>();
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pump();
    expect(find.text('task0'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    client.hold!.complete();
    await tester.pumpAndSettle();
    expect(find.text('task0'), findsOneWidget);
  });
}

class _Fake extends ProxmoxClient {
  _Fake({this.count = 1})
    : super(
        origin: 'http://127.0.0.1:1',
        username: 'root',
        password: '',
        authMode: ProxmoxAuthMode.apiToken,
        apiTokenId: 'root@pam!t',
        apiTokenSecret: 's',
      );

  final int count;
  var failMore = false;
  var taskCalls = 0;
  Completer<void>? hold;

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
  }) async {
    taskCalls += 1;
    if (start > 0 && failMore) {
      throw StateError('offline');
    }
    final gate = hold;
    if (gate != null) {
      await gate.future;
    }
    return PagedResult<NodeTask>(
      items: [for (var i = 0; i < count; i++) _task(i)],
      hasMore: failMore,
    );
  }

  @override
  Future<PagedResult<NodeLogEntry>> getNodeJournal(
    String node, {
    String? endCursor,
    int limit = 100,
  }) async => const PagedResult<NodeLogEntry>(items: [], hasMore: false);

  @override
  Future<TaskStatus> getTaskStatus(String node, String upid) async =>
      const TaskStatus(status: 'stopped', exitStatus: 'OK');

  @override
  Future<List<TaskLogLine>> getTaskLog(
    String node,
    String upid, {
    int start = 0,
    int limit = 500,
  }) async => const [];
}
