import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:pve_manager/app/app_links.dart';
import 'package:pve_manager/core/alerts/hardware_alerts.dart';
import 'package:pve_manager/core/security/certificate_pin.dart';
import 'package:pve_manager/data/models/node_hardware.dart';
import 'package:pve_manager/data/models/pve_server_config.dart';
import 'package:pve_manager/data/repositories/app_settings_repository.dart';
import 'package:pve_manager/data/repositories/server_repository.dart';
import 'package:pve_manager/data/services/node_hardware_probe.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:workmanager/workmanager.dart';

const backgroundAlertTask = 'pve_manager_hardware_check';

/// Ids of the two actions on an alert notification.
const alertOpenActionId = 'open';
const alertMuteActionId = 'mute';

/// How long the "Mute 1 h" action silences a node.
const alertMuteDuration = Duration(hours: 1);

/// Handles a tap on an alert notification or one of its actions. Mute is
/// stored (it can run in a background isolate); anything else opens the node.
Future<void> handleAlertResponse(
  NotificationResponse response, {
  AppLinkInbox? inbox,
  AppSettingsRepository? settings,
  DateTime Function()? clock,
}) async {
  final payload = AlertPayload.decode(response.payload);
  if (payload == null) {
    return;
  }
  if (response.actionId == alertMuteActionId) {
    final repository = settings ?? AppSettingsRepository.instance;
    await repository.muteAlert(
      payload.key,
      (clock ?? DateTime.now)()
          .add(alertMuteDuration)
          .millisecondsSinceEpoch,
    );
    return;
  }
  (inbox ?? AppLinkInbox.instance).post(
    OpenNodeLink(serverId: payload.serverId, node: payload.node),
  );
}

/// Entry point for actions that do not open the app.
@pragma('vm:entry-point')
void alertNotificationBackgroundResponse(NotificationResponse response) {
  unawaited(handleAlertResponse(response));
}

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
      onDidReceiveNotificationResponse: (response) =>
          unawaited(handleAlertResponse(response)),
      onDidReceiveBackgroundNotificationResponse:
          alertNotificationBackgroundResponse,
    );
    _ready = true;
  }

  /// Starts listening for taps on alerts, and handles the tap that launched
  /// the app, if any. Called once from the app, not from the background task.
  static Future<void> listenForTaps() async {
    await _init();
    final launch = await _plugin.getNotificationAppLaunchDetails();
    final response = launch?.notificationResponse;
    if (launch?.didNotificationLaunchApp == true && response != null) {
      await handleAlertResponse(response);
    }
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

  /// Whether the user allows notifications. Without it a background pass
  /// would spend a login and a shell per node for alerts nobody sees.
  static Future<bool> areEnabled() async {
    await _init();
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    // Other platforms have no such switch to read here.
    return await android?.areNotificationsEnabled() ?? true;
  }

  static Future<void> show({
    required String key,
    required String title,
    required String body,
    String? payload,
  }) async {
    await _init();
    final l10n = lookupAppLocalizations(const Locale('en'));
    await _plugin.show(
      id: key.hashCode & 0x7fffffff,
      title: title,
      body: body,
      payload: payload,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'hardware_alerts',
          l10n.alertChannelName,
          channelDescription: l10n.alertChannelDescription,
          importance: Importance.high,
          priority: Priority.high,
          actions: [
            AndroidNotificationAction(
              alertOpenActionId,
              l10n.alertActionOpen,
              showsUserInterface: true,
            ),
            AndroidNotificationAction(alertMuteActionId, l10n.alertActionMute),
          ],
        ),
      ),
    );
  }
}

class BackgroundAlertRunner {
  /// WorkManager can kill a task that runs for too long, which would also
  /// lose the notification bookkeeping, so one pass stops early.
  static const _deadline = Duration(minutes: 8);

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
    if (notify == null && !await AlertNotifications.areEnabled()) {
      return;
    }
    final thresholds = await settings.getAlertThresholds();
    final l10n = lookupAppLocalizations(const Locale('en'));
    // Set per node below; the default sender attaches it to the notification.
    String? payload;
    final send =
        notify ??
        (key, title, body) => AlertNotifications.show(
          key: key,
          title: title,
          body: body,
          payload: payload,
        );
    var lastNotified = await settings.getLastNotified();
    var writtenNotified = lastNotified;

    final servers = await ServerRepository.instance.getServers();
    final started = (clock ?? DateTime.now)();
    bool outOfTime() =>
        (clock ?? DateTime.now)().difference(started) >= _deadline;
    for (final server in servers) {
      if (outOfTime()) {
        break;
      }
      if (server.ignoreCertificateErrors &&
          server.certSha256 == adoptNextCertificate) {
        // No user is present to confirm trust in a first certificate.
        continue;
      }
      final client = server.createClient();
      try {
        await client.login();
        final nodes = await client.getNodes();
        for (final node in nodes.where((n) => n.status == 'online')) {
          if (outOfTime()) {
            break;
          }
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
          final now = (clock ?? DateTime.now)();
          // Read per node: a "Mute 1 h" tap can arrive while this pass runs.
          final mutedUntil = await settings.getAlertMutedUntil();
          if ((mutedUntil[nodeKey] ?? 0) > now.millisecondsSinceEpoch) {
            continue; // Muted from the notification for an hour.
          }
          final result = dedupeAlerts(
            lastNotified,
            nodeKey,
            evaluateHardware(hardware, thresholds),
            now,
          );
          if (result.fresh.isEmpty) {
            lastNotified = result.updated;
            continue;
          }
          final serverId = server.id;
          payload = serverId == null
              ? null
              : AlertPayload(
                  serverId: serverId,
                  node: node.name,
                  key: nodeKey,
                ).encode();
          await send(
            nodeKey,
            l10n.alertNotificationTitle('${node.name} (${server.name})'),
            result.fresh
                .map((a) => describeAlert(l10n, a, thresholds))
                .join('\n'),
          );
          // Only now is the alert suppressed for the dedupe window.
          lastNotified = result.updated;
        }
      } on Object {
        // Server unreachable or login failed (for example two-factor): skip.
      } finally {
        client.close();
      }
      if (!identical(lastNotified, writtenNotified)) {
        await settings.setLastNotified(lastNotified);
        writtenNotified = lastNotified;
      }
    }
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
    if (!await AlertNotifications.areEnabled()) {
      // Nothing could be shown, so do not schedule the probe.
      await Workmanager().cancelByUniqueName(backgroundAlertTask);
      return;
    }
    await Workmanager().registerPeriodicTask(
      backgroundAlertTask,
      backgroundAlertTask,
      frequency: Duration(minutes: intervalMinutes),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
      constraints: Constraints(
        networkType: NetworkType.connected,
        requiresBatteryNotLow: true,
      ),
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
