import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/data/models/guest_snapshot.dart';
import 'package:pve_manager/data/models/node_task.dart';
import 'package:pve_manager/data/models/paged_result.dart';
import 'package:pve_manager/data/models/proxmox_auth_mode.dart';
import 'package:pve_manager/data/models/pve_admin.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/view/guest/guest_tasks_screen.dart';
import 'package:pve_manager/view/node/task_log_screen.dart';

const _a = 'UPID:pve:0001:0002:65000000:qmstart:101:root@pam:';
const _b = 'UPID:pve:0001:0003:65000100:vzdump:102:root@pam:';

void main() {
  test('taskBelongsToGuest matches the vmid segment only', () {
    NodeTask t(String upid) => NodeTask.fromJson({'upid': upid, 'type': 'x'});
    expect(taskBelongsToGuest(t(_a), 101), isTrue);
    expect(taskBelongsToGuest(t(_a), 102), isFalse);
    expect(taskBelongsToGuest(t(_a), 10), isFalse);
  });

  testWidgets('guest tasks screen lists only this guest', (tester) async {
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
    expect(client.vmid, 101);
    expect(find.text('qmstart'), findsOneWidget);
    expect(find.text('vzdump'), findsNothing);
  });

  testWidgets('guest task row survives a long failure status at 2x text', (
    tester,
  ) async {
    final client = _Fake(longStatus: true);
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
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(2),
          ),
          child: child!,
        ),
        home: GuestTasksScreen(client: client, guest: guest),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('qmstart'), findsOneWidget);
  });

  testWidgets('task log polls one at a time and shows only the tail of a long log', (
    tester,
  ) async {
    final client = _LongLogClient(4500);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: TaskLogScreen(
          client: client,
          node: 'pve',
          refreshInterval: const Duration(milliseconds: 50),
          task: NodeTask.fromJson({
            'upid': _a,
            'type': 'vzdump',
            'status': 'running',
          }),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 4));

    // The first page is read from the top, then only the tail of the log.
    expect(client.starts.first, 0);
    expect(client.starts, contains(2500));
    expect(client.starts.where((s) => s > 4500), isNotEmpty);
    expect(client.peak, 1);
    expect(_itemCount(tester), 2001); // 2000 tail lines + "load earlier"

    client.append(3);
    await tester.pump(const Duration(seconds: 1));
    expect(_itemCount(tester), 2004);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}

int _itemCount(WidgetTester tester) =>
    (tester.widget<ListView>(find.byType(ListView)).childrenDelegate
            as SliverChildBuilderDelegate)
        .estimatedChildCount!;

class _LongLogClient extends ProxmoxClient {
  _LongLogClient(int count)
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
  final List<int> starts = [];
  var _active = 0;
  var peak = 0;

  void append(int count) {
    for (var i = 0; i < count; i++) {
      _lines.add(TaskLogLine(number: _lines.length + 1, text: 'more'));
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
    starts.add(start);
    _active += 1;
    if (_active > peak) {
      peak = _active;
    }
    await Future<void>.delayed(const Duration(milliseconds: 120));
    _active -= 1;
    return _lines.skip(start).take(limit).toList();
  }
}

class _Fake extends ProxmoxClient {
  _Fake({this.longStatus = false})
    : super(
        origin: 'http://127.0.0.1:1',
        username: 'root',
        password: '',
        authMode: ProxmoxAuthMode.apiToken,
        apiTokenId: 'root@pam!t',
        apiTokenSecret: 's',
      );

  final bool longStatus;
  int? vmid;

  @override
  Future<PagedResult<NodeTask>> getNodeTasks(
    String node, {
    int start = 0,
    int limit = 20,
    int? vmid,
  }) async {
    this.vmid = vmid;
    return PagedResult<NodeTask>(
      items: [
        NodeTask.fromJson({'upid': _a, 'type': 'qmstart', 'user': 'r', 'status': longStatus ? 'command failed: ${'x' * 200}' : 'OK', 'starttime': 1, 'endtime': 2}),
        NodeTask.fromJson({'upid': _b, 'type': 'vzdump', 'user': 'r', 'status': 'OK', 'starttime': 1, 'endtime': 2}),
      ],
      hasMore: false,
    );
  }
}
