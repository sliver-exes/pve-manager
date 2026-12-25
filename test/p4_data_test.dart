import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/refresh/refresh_scheduler.dart';
import 'package:pve_manager/core/terminal/extra_keys_mode.dart';
import 'package:pve_manager/data/models/pve_node.dart';
import 'package:pve_manager/data/repositories/app_settings_repository.dart';
import 'package:pve_manager/data/repositories/snapshot_cache.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/view/terminal_visuals.dart'
    show TerminalThemeChoice;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('a skipped tick keeps the failure count and last tick', (
    t,
  ) async {
    final results = <bool?>[false, null, true];
    var calls = 0;
    final s = RefreshScheduler(
      interval: () => const Duration(seconds: 10),
      onTick: () async => results[calls++],
      observeLifecycle: false,
    )..start();
    await t.pump(const Duration(seconds: 10));
    expect(s.failures, 1);
    await t.pump(s.nextDelay);
    expect(calls, 2);
    expect(s.failures, 1); // skipped: not reset to 0
    await t.pump(s.nextDelay);
    expect(calls, 3);
    expect(s.failures, 0);
    s.stop();
  });

  test('server key uses the saved id, so one host and user stay apart', () {
    ProxmoxClient client(int? id) => ProxmoxClient(
      origin: 'https://h:8006',
      username: 'root',
      password: '',
      serverId: id,
    );
    expect(client(1).serverKey, isNot(client(2).serverKey));
    expect(client(null).serverKey, 'https://h:8006|root');
  });

  test('forgetServer drops cache, prefs, display keys and alert state', () async {
    SharedPreferences.setMockInitialValues({
      'snapshot_cache|id3': 'x',
      'dashboard_prefs|id3': '{}',
      'prefer_display:id3:100': true,
      'prefer_display:id4:100': true,
      'alert_last_notified': '{"https://h|n1":5,"https://o|n2":6}',
      'alert_muted_until': '{"https://h|n1":5}',
    });
    final repo = AppSettingsRepository.instance;
    await SnapshotCache.instance.clear('id3');
    await repo.forgetServer('id3', alertOrigin: 'https://h');
    final p = await SharedPreferences.getInstance();
    expect(p.containsKey('snapshot_cache|id3'), isFalse);
    expect(p.containsKey('dashboard_prefs|id3'), isFalse);
    expect(p.containsKey('prefer_display:id3:100'), isFalse);
    expect(p.containsKey('prefer_display:id4:100'), isTrue);
    expect(await repo.getLastNotified(), {'https://o|n2': 6});
    expect(await repo.getAlertMutedUntil(), isEmpty);
  });

  test('concurrent mutes both survive', () async {
    final repo = AppSettingsRepository.instance;
    await Future.wait([repo.muteAlert('a|1', 10), repo.muteAlert('b|2', 20)]);
    expect(await repo.getAlertMutedUntil(), {'a|1': 10, 'b|2': 20});
  });

  test('getters do not write; migration runs once at startup', () async {
    SharedPreferences.setMockInitialValues({
      'terminal_theme': TerminalThemeChoice.ubuntu.name,
      'terminal_extra_keys_bar': ExtraKeysBarMode.auto.name,
    });
    final repo = AppSettingsRepository.instance;
    final p = await SharedPreferences.getInstance();
    await repo.getTerminalTheme();
    await repo.getExtraKeysBarMode();
    expect(p.getBool(AppSettingsRepository.extraKeysDefaultV2Key), isNull);
    expect(p.getString('terminal_theme'), TerminalThemeChoice.ubuntu.name);

    await repo.migrateLegacyDefaults();
    expect(
      await repo.getTerminalTheme(),
      TerminalThemeChoice.terminalBlack,
    );
    expect(await repo.getExtraKeysBarMode(), ExtraKeysBarMode.always);
  });

  test('node uptime round-trips through the cache form', () {
    const node = PveNode(
      name: 'n',
      status: 'online',
      cpu: 0.1,
      memoryUsed: 1,
      memoryTotal: 2,
      uptime: 99,
    );
    expect(PveNode.fromCacheJson(node.toCacheJson()).uptime, 99);
  });
}
