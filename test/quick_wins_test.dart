import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/app/app_links.dart';
import 'package:pve_manager/core/theme/accent_choice.dart';
import 'package:pve_manager/core/widgets/hold_to_confirm_button.dart';
import 'package:pve_manager/core/widgets/skeleton_list.dart';
import 'package:pve_manager/core/widgets/stale_banner.dart';
import 'package:pve_manager/data/models/guest_action.dart';
import 'package:pve_manager/data/models/guest_rrd_point.dart';
import 'package:pve_manager/data/models/guest_snapshot.dart';
import 'package:pve_manager/data/models/node_task.dart';
import 'package:pve_manager/data/models/proxmox_auth_mode.dart';
import 'package:pve_manager/data/models/pve_admin.dart';
import 'package:pve_manager/data/models/pve_node.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/models/pve_server_config.dart';
import 'package:pve_manager/data/models/pve_snapshot.dart';
import 'package:pve_manager/data/repositories/app_settings_repository.dart';
import 'package:pve_manager/data/repositories/server_repository.dart';
import 'package:pve_manager/data/repositories/snapshot_cache.dart';
import 'package:pve_manager/data/services/background_alerts.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/ui/theme.dart';
import 'package:pve_manager/view/dashboard/dashboard_screen.dart';
import 'package:pve_manager/view/guest/guest_admin_actions.dart';
import 'package:pve_manager/view/guest/guest_detail_screen.dart';
import 'package:pve_manager/view/home/home_screen.dart';
import 'package:pve_manager/view/home/widgets/server_card.dart';
import 'package:pve_manager/view/node/task_log_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _host(Widget home) => MaterialApp(
  theme: buildBTheme(
    brightness: Brightness.dark,
    accent: AccentChoice.crimson.color,
  ),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: home,
);

PveServerConfig _server(int id, String name, {String? origin}) =>
    PveServerConfig(
      id: id,
      name: name,
      origin: origin ?? 'https://pve$id.lan:8006',
      username: 'root',
      password: 'secret',
      realm: 'pam',
      ignoreCertificateErrors: false,
    );

class _FakeRepo implements ServerRepository {
  _FakeRepo(this.servers);

  final List<PveServerConfig> servers;
  final deleted = <int>[];
  var reads = 0;

  @override
  Future<List<PveServerConfig>> getServers() async {
    reads++;
    return [
      for (final s in servers)
        if (!deleted.contains(s.id)) s,
    ];
  }

  @override
  Future<void> deleteServer(int id) async => deleted.add(id);

  @override
  Future<PveServerConfig> saveServer(
    PveServerConfig server, {
    bool writeCertPin = false,
  }) async => server;

  @override
  Future<void> updateCertPin(int id, String pin) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _GuestClient extends ProxmoxClient {
  _GuestClient()
    : super(
        origin: 'http://127.0.0.1:1',
        username: 'root',
        password: '',
        authMode: ProxmoxAuthMode.apiToken,
        apiTokenId: 'root@pam!t',
        apiTokenSecret: 's',
      );

  final actions = <GuestAction>[];
  String status = 'stopped';

  @override
  Future<List<GuestRrdPoint>> getGuestRrdData(
    PveResource guest, {
    String timeframe = 'hour',
  }) async => const [];

  @override
  Future<PveResource> getGuestCurrentStatus(PveResource guest) async =>
      guest.copyWith(status: status);

  @override
  Future<void> executeGuestAction(PveResource guest, GuestAction action) async {
    actions.add(action);
    status = switch (action) {
      GuestAction.start || GuestAction.resume => 'running',
      _ => 'stopped',
    };
  }
}

const _ct = PveResource(
  id: 'lxc/100',
  type: 'lxc',
  name: 'web',
  node: 'pve1',
  status: 'stopped',
  cpu: 0,
  memoryUsed: 0,
  memoryTotal: 0,
  diskUsed: 0,
  diskTotal: 0,
  vmid: 100,
);

class _TaskClient extends ProxmoxClient {
  _TaskClient()
    : super(
        origin: 'http://127.0.0.1:1',
        username: 'root',
        password: '',
        authMode: ProxmoxAuthMode.apiToken,
        apiTokenId: 'root@pam!t',
        apiTokenSecret: 's',
      );

  @override
  Future<List<TaskLogLine>> getTaskLog(
    String node,
    String upid, {
    int start = 0,
    int limit = 500,
  }) async => const [
    TaskLogLine(number: 1, text: 'starting backup'),
    TaskLogLine(number: 2, text: 'transferred 50%'),
  ].skip(start).take(limit).toList();

  @override
  Future<TaskStatus> getTaskStatus(String node, String upid) async =>
      const TaskStatus(status: 'running');
}

class _DashClient extends ProxmoxClient {
  _DashClient({this.gate})
    : super(
        origin: 'http://127.0.0.1:1',
        username: 'root',
        password: '',
        authMode: ProxmoxAuthMode.apiToken,
        apiTokenId: 'root@pam!t',
        apiTokenSecret: 's',
      );

  final Completer<void>? gate;

  @override
  Future<List<PveResource>> getResources({String? type}) async {
    final gate = this.gate;
    if (gate != null) {
      await gate.future;
      return const [];
    }
    throw StateError('offline');
  }

  @override
  Future<List<PveNode>> getNodes() async => const [];

  @override
  Future<Map<String, dynamic>> getClusterStatus() async => {};
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('P1/P2/P9 server list', () {
    final autoRefresh = ValueNotifier<Duration>(const Duration(hours: 1));

    Future<_FakeRepo> pumpHome(
      WidgetTester tester, {
      List<PveServerConfig>? servers,
      AppLinkInbox? inbox,
    }) async {
      final repo = _FakeRepo(servers ?? [_server(1, 'Lab')]);
      await tester.pumpWidget(
        _host(
          HomeScreen(
            autoRefreshIntervalListenable: autoRefresh,
            onAutoRefreshIntervalChanged: (_) {},
            repository: repo,
            linkInbox: inbox ?? AppLinkInbox(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      return repo;
    }

    Future<void> chooseFromMenu(WidgetTester tester, String label) async {
      await tester.tap(find.byKey(const Key('serverCardMenu')).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pump();
    }

    testWidgets('the saved list is read once, not on every refresh tick', (
      tester,
    ) async {
      final repo = _FakeRepo([_server(1, 'Lab')]);
      await tester.pumpWidget(
        _host(
          HomeScreen(
            autoRefreshIntervalListenable: ValueNotifier(
              const Duration(milliseconds: 50),
            ),
            onAutoRefreshIntervalChanged: (_) {},
            repository: repo,
            linkInbox: AppLinkInbox(),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Lab'), findsOneWidget);
      expect(repo.reads, 1);
    });

    testWidgets('overflow menu offers Edit, Duplicate and Delete', (
      tester,
    ) async {
      await pumpHome(tester);
      await tester.tap(find.byKey(const Key('serverCardMenu')));
      await tester.pumpAndSettle();
      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Duplicate'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
    });

    testWidgets('long press stays a shortcut on the card', (tester) async {
      var pressed = 0;
      await tester.pumpWidget(
        _host(
          Scaffold(
            body: ServerCard(
              server: _server(1, 'Lab'),
              isConnecting: false,
              onTap: () {},
              onLongPress: () => pressed++,
            ),
          ),
        ),
      );
      expect(find.byKey(const Key('serverCardMenu')), findsNothing);
      await tester.longPress(find.text('Lab'));
      expect(pressed, 1);
    });

    testWidgets('duplicate opens the form with a copy name', (tester) async {
      await pumpHome(tester);
      await chooseFromMenu(tester, 'Duplicate');
      await tester.pumpAndSettle();
      expect(find.text('Lab (copy)'), findsOneWidget);
    });

    testWidgets('delete shows Undo and wipes only after 6 s', (tester) async {
      final repo = await pumpHome(tester);
      await chooseFromMenu(tester, 'Delete');
      // Let the snack bar slide in: its 6 s timer starts once it is shown.
      await tester.pumpAndSettle();
      expect(find.text('Lab'), findsNothing);
      expect(find.text('Deleted Lab'), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);
      expect(repo.deleted, isEmpty);

      await tester.pump(const Duration(seconds: 5));
      expect(repo.deleted, isEmpty);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(repo.deleted, [1]);
    });

    testWidgets('Undo brings the server back and deletes nothing', (
      tester,
    ) async {
      final repo = await pumpHome(tester);
      await chooseFromMenu(tester, 'Delete');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.text('Lab'), findsOneWidget);
      await tester.pump(const Duration(seconds: 8));
      expect(repo.deleted, isEmpty);
    });

    testWidgets('two columns from 840 px, one column below', (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.devicePixelRatio = 1;
      final servers = [_server(1, 'Alpha'), _server(2, 'Beta')];

      tester.view.physicalSize = const Size(1000, 800);
      await pumpHome(tester, servers: servers);
      final alpha = tester.getTopLeft(find.text('Alpha'));
      final beta = tester.getTopLeft(find.text('Beta'));
      expect(alpha.dy, beta.dy);
      expect(alpha.dx, isNot(beta.dx));

      tester.view.physicalSize = const Size(500, 900);
      await pumpHome(tester, servers: servers);
      expect(
        tester.getTopLeft(find.text('Alpha')).dy,
        lessThan(tester.getTopLeft(find.text('Beta')).dy),
      );
    });

    test('settings open as a pane when wide or in landscape', () {
      expect(useSettingsPane(const Size(1000, 700)), isTrue);
      expect(useSettingsPane(const Size(800, 400)), isTrue);
      expect(useSettingsPane(const Size(400, 800)), isFalse);
    });

    testWidgets('a shared address opens the Add server dialog filled in', (
      tester,
    ) async {
      final inbox = AppLinkInbox();
      await pumpHome(tester, inbox: inbox);
      inbox.post(const AddServerLink('https://shared.example:8006'));
      await tester.pumpAndSettle();
      expect(find.text('https://shared.example:8006'), findsOneWidget);
    });
  });

  group('P7 links', () {
    test('finds the address in shared text', () {
      expect(
        serverOriginFromText('https://pve.lan:8006/'),
        'https://pve.lan:8006',
      );
      expect(
        serverOriginFromText('Join: <https://pve.lan:8006>.'),
        'https://pve.lan:8006',
      );
      expect(
        serverOriginFromText('my node pve.example.com'),
        'https://pve.example.com:8006',
      );
      expect(serverOriginFromText('192.168.1.5'), 'https://192.168.1.5:8006');
      expect(
        serverOriginFromText('http://10.0.0.2:8007/#v1:0:18:4'),
        'http://10.0.0.2:8007',
      );
      expect(serverOriginFromText('hello world'), isNull);
      expect(serverOriginFromText(''), isNull);
    });

    test('the inbox hands a link over once', () {
      final inbox = AppLinkInbox()
        ..post(const OpenNodeLink(serverId: 3, node: 'pve1'));
      expect(inbox.take(), isA<OpenNodeLink>());
      expect(inbox.take(), isNull);
    });

    test('the native bridge delivers links to the inbox', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        const MethodChannel('pve_manager/links'),
        (call) async => call.method == 'initial' ? 'pve.lan' : null,
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(
          const MethodChannel('pve_manager/links'),
          null,
        ),
      );
      final inbox = AppLinkInbox();
      await AppLinkBridge.start(inbox);
      final link = inbox.take();
      expect(link, isA<AddServerLink>());
      expect((link! as AddServerLink).origin, 'https://pve.lan:8006');
    });
  });

  group('P6 notifications', () {
    test('payload round-trips and rejects junk', () {
      const payload = AlertPayload(serverId: 4, node: 'pve1', key: 'k');
      final decoded = AlertPayload.decode(payload.encode())!;
      expect(decoded.serverId, 4);
      expect(decoded.node, 'pve1');
      expect(decoded.key, 'k');
      expect(AlertPayload.decode('nope'), isNull);
      expect(AlertPayload.decode('{"s":"x"}'), isNull);
      expect(AlertPayload.decode(null), isNull);
    });

    test('a tap deep-links to the node', () async {
      final inbox = AppLinkInbox();
      await handleAlertResponse(
        NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotification,
          payload: const AlertPayload(
            serverId: 4,
            node: 'pve1',
            key: 'k',
          ).encode(),
        ),
        inbox: inbox,
      );
      final link = inbox.take()! as OpenNodeLink;
      expect(link.serverId, 4);
      expect(link.node, 'pve1');
    });

    test('Mute 1 h stores the end time and opens nothing', () async {
      final inbox = AppLinkInbox();
      final now = DateTime(2026, 11, 30, 12);
      await handleAlertResponse(
        NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          actionId: alertMuteActionId,
          payload: const AlertPayload(
            serverId: 4,
            node: 'pve1',
            key: 'https://x|pve1',
          ).encode(),
        ),
        inbox: inbox,
        clock: () => now,
      );
      expect(inbox.take(), isNull);
      final muted = await AppSettingsRepository.instance.getAlertMutedUntil();
      expect(
        muted['https://x|pve1'],
        now.add(const Duration(hours: 1)).millisecondsSinceEpoch,
      );
    });
  });

  group('P5 stale data and skeleton', () {
    testWidgets('banner shows the age and retries on tap', (tester) async {
      var retried = 0;
      final now = DateTime(2026, 11, 30, 12);
      await tester.pumpWidget(
        _host(
          Scaffold(
            body: StaleBanner(
              lastUpdated: now.subtract(const Duration(minutes: 3)),
              now: () => now,
              onRetry: () => retried++,
            ),
          ),
        ),
      );
      expect(
        find.text('Last updated 3 min ago - offline. Tap to retry.'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('staleBanner')));
      expect(retried, 1);
    });

    testWidgets('banner without a time says it shows saved data', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(Scaffold(body: StaleBanner(onRetry: () {}))),
      );
      expect(
        find.text('Offline - showing saved data. Tap to retry.'),
        findsOneWidget,
      );
    });

    testWidgets('banner is at least 48 dp high and is a retry button', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(Scaffold(body: StaleBanner(onRetry: () {}))),
      );
      expect(
        tester.getSize(find.byKey(const Key('staleBanner'))).height,
        greaterThanOrEqualTo(48),
      );
      expect(
        tester.getSemantics(find.byKey(const Key('staleBanner'))),
        matchesSemantics(
          isButton: true,
          hasTapAction: true,
          hasFocusAction: true,
          isFocusable: true,
          label: 'Offline - showing saved data. Tap to retry.',
        ),
      );
    });

    testWidgets('dashboard shows a skeleton, not a spinner, on first load', (
      tester,
    ) async {
      final gate = Completer<void>();
      final client = _DashClient(gate: gate);
      await tester.pumpWidget(
        _host(
          DashboardScreen(
            client: client,
            serverName: 'Lab',
            autoRefreshIntervalListenable: ValueNotifier(
              const Duration(hours: 1),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(SkeletonList), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      gate.complete();
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('dashboard keeps saved data under an offline banner', (
      tester,
    ) async {
      final client = _DashClient();
      await SnapshotCache.instance.save(
        client.serverKey,
        const PveSnapshot(nodes: [], resources: [], clusterStatus: {}),
      );
      await tester.pumpWidget(
        _host(
          DashboardScreen(
            client: client,
            serverName: 'Lab',
            autoRefreshIntervalListenable: ValueNotifier(
              const Duration(hours: 1),
            ),
          ),
        ),
      );
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byKey(const Key('staleBanner')), findsOneWidget);
      expect(find.byType(SkeletonList), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('P8 hold to confirm', () {
    testWidgets('a quick tap does not confirm, a hold does', (tester) async {
      var confirmed = 0;
      await tester.pumpWidget(
        _host(
          Scaffold(
            body: Center(
              child: HoldToConfirmButton(
                key: const Key('hold'),
                label: 'Hold to stop',
                onConfirmed: () => confirmed++,
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('hold')));
      await tester.pump(const Duration(seconds: 2));
      expect(confirmed, 0);

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('hold'))),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1000));
      await gesture.up();
      await tester.pump();
      expect(confirmed, 1);
    });

    testWidgets('stop and reset ask for a hold, not a tap', (tester) async {
      bool? result;
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async => result = await confirmGuestAction(
                  context,
                  actionLabel: 'Stop',
                  guestName: 'web',
                ),
                child: const Text('go'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      expect(find.text('Hold to Stop'), findsOneWidget);

      await tester.tap(find.byKey(const Key('confirmActionButton')));
      await tester.pumpAndSettle();
      expect(find.text('Hold to Stop'), findsOneWidget);
      expect(result, isNull);

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('confirmActionButton'))),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1000));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(result, isTrue);
    });
  });

  group('P3/P4 guest power', () {
    testWidgets('primary button starts a stopped guest and stays on screen', (
      tester,
    ) async {
      final client = _GuestClient();
      bool? popped;
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async =>
                    popped = await Navigator.of(context).push<bool>(
                      MaterialPageRoute<bool>(
                        builder: (_) => GuestDetailScreen(
                          client: client,
                          guest: _ct,
                          autoRefreshIntervalListenable: ValueNotifier(
                            const Duration(hours: 1),
                          ),
                          statusPollInterval: const Duration(milliseconds: 10),
                        ),
                      ),
                    ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      final button = find.byKey(const Key('guestPrimaryPowerButton'));
      expect(button, findsOneWidget);
      expect(
        find.descendant(
          of: button,
          matching: find.byIcon(GuestAction.start.icon),
        ),
        findsOneWidget,
      );

      await tester.tap(button);
      await tester.pump();
      expect(find.byKey(const Key('guestPendingAction')), findsOneWidget);
      expect(find.text('Starting...'), findsOneWidget);

      await tester.pumpAndSettle(const Duration(milliseconds: 50));
      expect(client.actions, [GuestAction.start]);
      expect(find.text('web is now running'), findsOneWidget);
      // Still on the guest screen, now offering Shutdown.
      expect(find.byType(GuestDetailScreen), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('guestPrimaryPowerButton')),
          matching: find.byIcon(GuestAction.shutdown.icon),
        ),
        findsOneWidget,
      );

      // Backing out tells the dashboard to refresh.
      await tester.state<NavigatorState>(find.byType(Navigator)).maybePop();
      await tester.pumpAndSettle();
      expect(popped, isTrue);
    });
  });

  group('P10 task log', () {
    Future<void> pumpLog(WidgetTester tester) async {
      await tester.pumpWidget(
        _host(
          TaskLogScreen(
            client: _TaskClient(),
            node: 'pve1',
            refreshInterval: const Duration(hours: 1),
            task: const NodeTask(
              upid: 'UPID:pve1:1',
              node: 'pve1',
              type: 'vzdump',
              user: 'root@pam',
              status: 'running',
              startTime: 1700000000,
              endTime: 0,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('follow toggles and copy puts the log on the clipboard', (
      tester,
    ) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await pumpLog(tester);

      final follow = tester.widget<IconButton>(
        find.byKey(const Key('taskFollowButton')),
      );
      expect(follow.isSelected, isTrue);
      await tester.tap(find.byKey(const Key('taskFollowButton')));
      await tester.pump();
      expect(
        tester
            .widget<IconButton>(find.byKey(const Key('taskFollowButton')))
            .isSelected,
        isFalse,
      );

      await tester.tap(find.byKey(const Key('taskCopyButton')));
      await tester.pump();
      expect(copied, 'starting backup\ntransferred 50%');
      expect(find.text('Log copied'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('share sends the log text to the share sheet', (tester) async {
      Map<Object?, Object?>? shared;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('pve_manager/links'),
        (call) async {
          if (call.method == 'share') {
            shared = call.arguments as Map<Object?, Object?>;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('pve_manager/links'),
          null,
        ),
      );
      await pumpLog(tester);
      await tester.tap(find.byKey(const Key('taskShareButton')));
      await tester.pump();
      expect(shared?['text'], 'starting backup\ntransferred 50%');
      await tester.pumpWidget(const SizedBox());
    });
  });
}
