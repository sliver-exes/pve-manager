import 'package:flutter/foundation.dart';

import 'package:pve_manager/core/alerts/hardware_alerts.dart';

/// Latest foreground alerts per node, so the node list can show a badge for
/// what the node screen last saw. In memory only.
class NodeAlertStore extends ChangeNotifier {
  NodeAlertStore._();

  static final NodeAlertStore instance = NodeAlertStore._();

  final Map<String, List<HardwareAlert>> _alerts =
      <String, List<HardwareAlert>>{};

  static String keyFor(String origin, String node) => '$origin|$node';

  List<HardwareAlert> alertsFor(String origin, String node) =>
      _alerts[keyFor(origin, node)] ?? const <HardwareAlert>[];

  void update(String origin, String node, List<HardwareAlert> alerts) {
    final key = keyFor(origin, node);
    final old = _alerts[key];
    if (alerts.isEmpty) {
      if (old == null) {
        return;
      }
      _alerts.remove(key);
    } else {
      _alerts[key] = List.unmodifiable(alerts);
    }
    notifyListeners();
  }
}
