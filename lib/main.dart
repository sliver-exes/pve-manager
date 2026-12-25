import 'dart:async';

import 'package:flutter/material.dart';

import 'package:pve_manager/app/app_links.dart';
import 'package:pve_manager/app/licenses.dart';
import 'package:pve_manager/app/pve_manager_app.dart';
import 'package:pve_manager/core/settings/app_preferences.dart';
import 'package:pve_manager/data/services/background_alerts.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerBundledLicenses();
  // The saved theme and scale are read before the first frame so the app
  // does not paint the defaults and then rebuild. A slow read must not hold
  // the launch: after the timeout the app starts and picks them up later.
  await AppPreferences.instance.load().timeout(
    const Duration(milliseconds: 800),
    onTimeout: () {},
  );
  runApp(const PveManagerApp());
  // Addresses shared to the app or opened as links add a server.
  unawaited(AppLinkBridge.start());
  // Notification taps (including the one that started the app) are handled as
  // soon as the first frame is up.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    AlertNotifications.listenForTaps().catchError((Object _) {});
  });
  // Keeps the periodic check scheduled after app updates (a no-op while the
  // setting is off). Deferred until the first screen is up, so WorkManager
  // setup never competes with startup.
  Future<void>.delayed(const Duration(seconds: 3), () {
    BackgroundAlertScheduler.restore().catchError((Object _) {});
  });
}
