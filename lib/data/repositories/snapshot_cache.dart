import 'dart:convert';
import 'dart:developer' as developer;

import 'package:pve_manager/data/models/pve_snapshot.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
    // snapshot.fingerprint is already the encoded cache JSON, so the snapshot
    // is not encoded a second time.
    final at = (now ?? DateTime.now()).millisecondsSinceEpoch;
    await prefs.setString(
      keyFor(origin, username),
      '{"at":$at,"snapshot":${snapshot.fingerprint}}',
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

  static const _prefix = 'snapshot_cache|';

  /// Stored bytes (UTF-8) of every cached snapshot.
  Future<int> sizeBytes() async {
    final prefs = await SharedPreferences.getInstance();
    var total = 0;
    for (final key in prefs.getKeys().where((k) => k.startsWith(_prefix))) {
      total += utf8.encode(prefs.getString(key) ?? '').length;
    }
    return total;
  }

  /// Removes the cached snapshots of all servers; returns how many.
  Future<int> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys().where((k) => k.startsWith(_prefix)).toList();
    for (final key in keys) {
      await prefs.remove(key);
    }
    return keys.length;
  }

  Future<void> clear(String origin, String username) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(keyFor(origin, username));
  }
}
