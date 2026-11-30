import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/data/models/node_task.dart';
import 'package:pve_manager/data/models/paged_result.dart';
import 'package:pve_manager/data/models/proxmox_auth_mode.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/view/guest/guest_tasks_screen.dart';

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
}

class _Fake extends ProxmoxClient {
  _Fake()
    : super(
        origin: 'http://127.0.0.1:1',
        username: 'root',
        password: '',
        authMode: ProxmoxAuthMode.apiToken,
        apiTokenId: 'root@pam!t',
        apiTokenSecret: 's',
      );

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
        NodeTask.fromJson({'upid': _a, 'type': 'qmstart', 'user': 'r', 'status': 'OK', 'starttime': 1, 'endtime': 2}),
        NodeTask.fromJson({'upid': _b, 'type': 'vzdump', 'user': 'r', 'status': 'OK', 'starttime': 1, 'endtime': 2}),
      ],
      hasMore: false,
    );
  }
}
