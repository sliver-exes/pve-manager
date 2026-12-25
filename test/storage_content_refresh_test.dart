import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/data/models/proxmox_auth_mode.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/models/pve_storage.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/view/storage/storage_detail_screen.dart';

void main() {
  testWidgets('auto refresh leaves the content list alone, a failed manual '
      'refresh keeps its rows', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final client = _Fake();
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: StorageDetailScreen(
          client: client,
          storage: const PveResource(
            id: 'storage/pve/local',
            type: 'storage',
            name: 'local',
            node: 'pve',
            status: 'available',
            cpu: 0,
            memoryUsed: 0,
            memoryTotal: 0,
            diskUsed: 0,
            diskTotal: 0,
          ),
          autoRefreshIntervalListenable: ValueNotifier(
            const Duration(seconds: 30),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Backups'));
    await tester.pumpAndSettle();
    expect(find.text('local:backup/one'), findsOneWidget);
    expect(client.contentCalls, 1);

    final detailCalls = client.detailCalls;
    await tester.pump(const Duration(seconds: 31));
    await tester.pump();
    expect(client.detailCalls, greaterThan(detailCalls));
    expect(client.contentCalls, 1);

    client.failContent = true;
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pumpAndSettle();
    expect(client.contentCalls, 2);
    expect(find.text('local:backup/one'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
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

  var contentCalls = 0;
  var detailCalls = 0;
  var failContent = false;

  @override
  Future<PveStorageDetail> getNodeStorageDetail(
    String node,
    String storage,
  ) async {
    detailCalls += 1;
    return const PveStorageDetail(
      node: 'pve',
      status: PveStorageStatus(
        storage: 'local',
        type: 'dir',
        active: true,
        enabled: true,
        shared: false,
        total: 100,
        used: 10,
        available: 90,
        usedFraction: 0.1,
      ),
    );
  }

  @override
  Future<List<PveStorageContent>> getNodeStorageContent(
    String node,
    String storage, {
    String? content,
  }) async {
    contentCalls += 1;
    if (failContent) {
      throw Exception('storage offline');
    }
    return const [
      PveStorageContent(
        volumeId: 'local:backup/one',
        contentType: 'backup',
        format: 'vma',
        size: 1,
        used: 0,
      ),
    ];
  }
}
