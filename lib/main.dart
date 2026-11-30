import 'dart:async';

import 'package:flutter/material.dart';

import 'package:pve_manager/app/app_links.dart';
import 'package:pve_manager/app/licenses.dart';
import 'package:pve_manager/app/pve_manager_app.dart';
import 'package:pve_manager/data/services/background_alerts.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  registerBundledLicenses();
  runApp(const PveManagerApp());
  // Addresses shared to the app or opened as links add a server.
  unawaited(AppLinkBridge.start());
  // Keeps the periodic check scheduled after app updates (a no-op while the
  // setting is off). Deferred until the first screen is up, so WorkManager
  // setup never competes with startup.
  Future<void>.delayed(const Duration(seconds: 3), () {
    BackgroundAlertScheduler.restore().catchError((Object _) {});
    AlertNotifications.listenForTaps().catchError((Object _) {});
  });
}
