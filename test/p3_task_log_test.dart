import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/data/models/guest_snapshot.dart';
import 'package:pve_manager/data/models/node_task.dart';
import 'package:pve_manager/data/models/proxmox_auth_mode.dart';
import 'package:pve_manager/data/models/pve_admin.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/view/node/task_log_screen.dart';

const _upid = 'UPID:pve:0001:0002:65000000:vzdump:101:root@pam:';

NodeTask _task() =>
    NodeTask.fromJson({'upid': _upid, 'type': 'vzdump', 'status': 'running'});

Widget _app(ProxmoxClient client, {Size? size, double scale = 1}) {
  Widget screen = TaskLogScreen(
    client: client,
    node: 'pve',
    refreshInterval: const Duration(seconds: 1),
    task: _task(),
  );
  screen = MediaQuery(
    data: MediaQueryData(
      size: size ?? const Size(800, 600),
      textScaler: TextScaler.linear(scale),
    ),
    child: screen,
  );
  return MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: screen,
  );
}

void main() {
  testWidgets('app bar keeps stop and follow at 320 dp, scale 2.0', (
    tester,
  ) async {
    final client = _Client(50);
    await tester.pumpWidget(_app(client, size: const Size(320, 640), scale: 2));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('taskStopButton')), findsOneWidget);
    expect(find.byKey(const Key('taskFollowButton')), findsOneWidget);
    expect(find.byKey(const Key('taskCopyButton')), findsNothing);
    expect(find.byKey(const Key('taskMoreButton')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('follow pauses on scroll up and resumes at the bottom', (
    tester,
  ) async {
    final client = _Client(300);
    await tester.pumpWidget(_app(client));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    IconButton follow() =>
        tester.widget<IconButton>(find.byKey(const Key('taskFollowButton')));
    expect(follow().isSelected, isTrue);

    await tester.drag(
      find.byKey(const Key('taskLogList')),
      const Offset(0, 400),
    );
    await tester.pump();
    expect(follow().isSelected, isFalse);

    await tester.fling(
      find.byKey(const Key('taskLogList')),
      const Offset(0, -20000),
      8000,
    );
    await tester.pumpAndSettle();
    expect(follow().isSelected, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a failed poll shows a banner with Retry, lines stay', (
    tester,
  ) async {
    final client = _Client(20);
    await tester.pumpWidget(_app(client));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('line 1'), findsOneWidget);

    client.fail = true;
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('taskLogErrorBanner')), findsOneWidget);
    expect(find.text('line 1'), findsOneWidget);

    client.fail = false;
    await tester.tap(find.byKey(const Key('taskLogRetry')));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('taskLogErrorBanner')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a failed poll on an empty log still offers Retry', (
    tester,
  ) async {
    final client = _Client(0);
    await tester.pumpWidget(_app(client));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('taskLogErrorBanner')), findsNothing);

    client.fail = true;
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('taskLogErrorBanner')), findsOneWidget);
    expect(find.byKey(const Key('taskLogRetry')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}

class _Client extends ProxmoxClient {
  _Client(int count)
    : _count = count,
      super(
        origin: 'http://127.0.0.1:1',
        username: 'root',
        password: '',
        authMode: ProxmoxAuthMode.apiToken,
        apiTokenId: 'root@pam!t',
        apiTokenSecret: 's',
      );

  final int _count;
  var fail = false;

  @override
  Future<TaskStatus> getTaskStatus(String node, String upid) async {
    if (fail) throw StateError('offline');
    return const TaskStatus(status: 'running');
  }

  @override
  Future<List<TaskLogLine>> getTaskLog(
    String node,
    String upid, {
    int start = 0,
    int limit = 500,
  }) async {
    if (fail) throw StateError('offline');
    return [
      for (var i = start; i < _count && i < start + limit; i++)
        TaskLogLine(number: i + 1, text: 'line ${i + 1}'),
    ];
  }
}
