import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/data/models/node_task.dart';
import 'package:pve_manager/data/models/paged_result.dart';
import 'package:pve_manager/data/models/proxmox_auth_mode.dart';
import 'package:pve_manager/data/models/pve_node.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/view/node/node_tasks_logs_screen.dart';

void main() {
  testWidgets('load more keeps the loaded tasks on screen', (tester) async {
    final secondPage = Completer<PagedResult<NodeTask>>();
    final client = _Fake(secondPage);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: NodeTasksLogsScreen(
          client: client,
          node: const PveNode(
            name: 'pve',
            status: 'online',
            cpu: 0,
            memoryUsed: 0,
            memoryTotal: 0,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('qmstart'), findsOneWidget);

    await tester.tap(find.text('Load more'));
    await tester.pump();

    expect(find.text('qmstart'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    secondPage.complete(
      PagedResult<NodeTask>(items: [_task('vzdump', 2)], hasMore: false),
    );
    await tester.pumpAndSettle();
    expect(find.text('qmstart'), findsOneWidget);
    expect(find.text('vzdump'), findsOneWidget);
  });

  testWidgets('failed only hides tasks that finished fine', (tester) async {
    final client = _Fake(Completer<PagedResult<NodeTask>>());
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: NodeTasksLogsScreen(
          client: client,
          node: const PveNode(
            name: 'pve',
            status: 'online',
            cpu: 0,
            memoryUsed: 0,
            memoryTotal: 0,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('qmstart'), findsOneWidget);

    await tester.tap(find.byKey(const Key('failedTasksChip')));
    await tester.pumpAndSettle();
    expect(find.text('qmstart'), findsNothing);
    expect(find.text('No tasks'), findsOneWidget);
    expect(find.text('Load more'), findsOneWidget);

    await tester.tap(find.byKey(const Key('failedTasksChip')));
    await tester.pumpAndSettle();
    expect(find.text('qmstart'), findsOneWidget);
  });
}

NodeTask _task(String type, int id) => NodeTask.fromJson({
  'upid': 'UPID:pve:0001:000$id:65000000:$type:101:root@pam:',
  'type': type,
  'user': 'root@pam',
  'status': 'OK',
  'starttime': 1,
  'endtime': 2,
});

class _Fake extends ProxmoxClient {
  _Fake(this._secondPage)
    : super(
        origin: 'http://127.0.0.1:1',
        username: 'root',
        password: '',
        authMode: ProxmoxAuthMode.apiToken,
        apiTokenId: 'root@pam!t',
        apiTokenSecret: 's',
      );

  final Completer<PagedResult<NodeTask>> _secondPage;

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
  }) {
    if (start == 0) {
      return Future.value(
        PagedResult<NodeTask>(items: [_task('qmstart', 1)], hasMore: true),
      );
    }
    return _secondPage.future;
  }
}
