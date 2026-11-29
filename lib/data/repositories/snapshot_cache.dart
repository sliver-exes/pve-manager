import 'dart:convert';
import 'dart:developer' as developer;

import 'package:shared_preferences/shared_preferences.dart';

import 'package:pve_manager/data/models/pve_snapshot.dart';

/// Offline copy of the last dashboard snapshot per server, in app-private
/// shared preferences. Lets the dashboard paint instantly on open while the
/// real refresh runs in the background. Holds names and usage numbers only.
class SnapshotCache {
  SnapshotCache._();

  static final SnapshotCache instance = SnapshotCache._();

  /// Older entries are ignored (the data would mislead).
  static const maxAge = Duration(days: 7);

  static String keyFor(String origin, String username) =>
      'snapshot_cache|$origin|$username';

  Future<void> save(
    String origin,
    String username,
    PveSnapshot snapshot, {
    DateTime? now,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      keyFor(origin, username),
      jsonEncode({
        'at': (now ?? DateTime.now()).millisecondsSinceEpoch,
        'snapshot': snapshot.toCacheJson(),
      }),
    );
  }

  /// The cached snapshot, or null when there is none, it is too old, or it
  /// cannot be read.
  Future<PveSnapshot?> load(
    String origin,
    String username, {
    DateTime? now,
  }) async {
    final task = developer.TimelineTask()..start('snapshotCache.load');
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(keyFor(origin, username));
      if (raw == null) {
        return null;
      }
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final at = DateTime.fromMillisecondsSinceEpoch(json['at'] as int);
      if ((now ?? DateTime.now()).difference(at) > maxAge) {
        return null;
      }
      return PveSnapshot.fromCacheJson(
        json['snapshot'] as Map<String, dynamic>,
      );
    } on Object {
      return null;
    } finally {
      task.finish();
    }
  }

  Future<void> clear(String origin, String username) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(keyFor(origin, username));
  }
}
