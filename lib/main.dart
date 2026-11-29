import 'package:flutter/material.dart';

import 'package:pve_manager/app/pve_manager_app.dart';
import 'package:pve_manager/data/services/background_alerts.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Keeps the periodic check scheduled after app updates; a no-op while the
  // setting is off.
  BackgroundAlertScheduler.restore().catchError((Object _) {});
  runApp(const PveManagerApp());
}
