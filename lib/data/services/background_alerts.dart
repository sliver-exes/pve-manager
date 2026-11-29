import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:workmanager/workmanager.dart';

import 'package:pve_manager/core/alerts/hardware_alerts.dart';
import 'package:pve_manager/data/models/node_hardware.dart';
import 'package:pve_manager/data/models/pve_server_config.dart';
import 'package:pve_manager/data/repositories/app_settings_repository.dart';
import 'package:pve_manager/data/repositories/server_repository.dart';
import 'package:pve_manager/data/services/node_hardware_probe.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';

const backgroundAlertTask = 'pve_manager_hardware_check';

/// Text for one alert, shared by the banner and the notification.
String describeAlert(
  AppLocalizations l10n,
  HardwareAlert alert,
  AlertThresholds thresholds,
) {
  final value = alert.celsius?.toStringAsFixed(0) ?? '';
  return switch (alert.kind) {
    HardwareAlertKind.cpuHot => l10n.alertCpuHot(value, thresholds.cpuWarnC),
    HardwareAlertKind.boardHot => l10n.alertBoardHot(
      alert.subject,
      value,
      thresholds.boardWarnC,
    ),
    HardwareAlertKind.fanStall => l10n.alertFanStalled(alert.subject),
  };
}

/// Entry point run by WorkManager in a background isolate.
@pragma('vm:entry-point')
void backgroundAlertDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    try {
      await BackgroundAlertRunner().run();
    } on Object {
      // A failed check is retried at the next period.
    }
    return true;
  });
}

class AlertNotifications {
  AlertNotifications._();

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static var _ready = false;

  static Future<void> _init() async {
    if (_ready) {
      return;
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
    _ready = true;
  }

  /// Asks for POST_NOTIFICATIONS (Android 13+). True when allowed.
  static Future<bool> requestPermission() async {
    await _init();
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    return await android?.requestNotificationsPermission() ?? false;
  }

  static Future<void> show({
    required String key,
    required String title,
    required String body,
  }) async {
    await _init();
    final l10n = lookupAppLocalizations(const Locale('en'));
    await _plugin.show(
      id: key.hashCode & 0x7fffffff,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'hardware_alerts',
          l10n.alertChannelName,
          channelDescription: l10n.alertChannelDescription,
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
    );
  }
}

class BackgroundAlertRunner {
  /// One pass over every saved server. [readNode] and [notify] can be
  /// replaced in tests.
  Future<void> run({
    Future<NodeHardware?> Function(PveServerConfig server, String node)?
    readNode,
    Future<void> Function(String key, String title, String body)? notify,
    DateTime Function()? clock,
  }) async {
    final settings = AppSettingsRepository.instance;
    if (!await settings.getBackgroundChecksEnabled() ||
        !await settings.getHardwareProbeEnabled()) {
      return;
    }
    final thresholds = await settings.getAlertThresholds();
    final l10n = lookupAppLocalizations(const Locale('en'));
    final send =
        notify ??
        (key, title, body) =>
            AlertNotifications.show(key: key, title: title, body: body);
    var lastNotified = await settings.getLastNotified();

    final servers = await ServerRepository.instance.getServers();
    for (final server in servers) {
      final client = server.createClient();
      try {
        await client.login();
        final nodes = await client.getNodes();
        for (final node in nodes.where((n) => n.status == 'online')) {
          NodeHardware? hardware;
          try {
            hardware = readNode != null
                ? await readNode(server, node.name)
                : await readHardwareOnce(
                    () => NodeShellProbeTransport.open(client, node.name),
                  );
          } on Object {
            hardware = null;
          }
          if (hardware == null) {
            continue; // Probe unavailable on this node.
          }
          final nodeKey = '${server.origin}|${node.name}';
          final result = dedupeAlerts(
            lastNotified,
            nodeKey,
            evaluateHardware(hardware, thresholds),
            (clock ?? DateTime.now)(),
          );
          lastNotified = result.updated;
          if (result.fresh.isEmpty) {
            continue;
          }
          await send(
            nodeKey,
            l10n.alertNotificationTitle('${node.name} (${server.name})'),
            result.fresh
                .map((a) => describeAlert(l10n, a, thresholds))
                .join('\n'),
          );
        }
      } on Object {
        // Server unreachable or login failed (for example two-factor): skip.
      } finally {
        client.close();
      }
    }
    await settings.setLastNotified(lastNotified);
  }
}

/// Registers or cancels the periodic WorkManager task from the settings.
class BackgroundAlertScheduler {
  const BackgroundAlertScheduler._();

  static var _initialized = false;

  static Future<void> _init() async {
    if (_initialized) {
      return;
    }
    await Workmanager().initialize(backgroundAlertDispatcher);
    _initialized = true;
  }

  static Future<void> apply({
    required bool enabled,
    required int intervalMinutes,
  }) async {
    await _init();
    if (!enabled) {
      await Workmanager().cancelByUniqueName(backgroundAlertTask);
      return;
    }
    await Workmanager().registerPeriodicTask(
      backgroundAlertTask,
      backgroundAlertTask,
      frequency: Duration(minutes: intervalMinutes),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
      constraints: Constraints(networkType: NetworkType.connected),
    );
  }

  /// Re-applies the saved choice on app start, so the schedule survives
  /// updates. Does nothing (and loads no plugin) while the setting is off.
  static Future<void> restore() async {
    final settings = AppSettingsRepository.instance;
    if (!await settings.getBackgroundChecksEnabled()) {
      return;
    }
    await apply(
      enabled: true,
      intervalMinutes: await settings.getBackgroundIntervalMinutes(),
    );
  }
}
