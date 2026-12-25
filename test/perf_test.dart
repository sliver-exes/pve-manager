import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/refresh/refresh_scheduler.dart';
import 'package:pve_manager/data/models/pve_node.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/models/pve_snapshot.dart';
import 'package:pve_manager/data/repositories/snapshot_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';

PveSnapshot sample() => const PveSnapshot(
  nodes: [
    PveNode(
      name: 'pve1',
      status: 'online',
      cpu: 0.25,
      memoryUsed: 4,
      memoryTotal: 8,
    ),
  ],
  resources: [
    PveResource(
      id: 'qemu/100',
      type: 'qemu',
      name: 'vm',
      node: 'pve1',
      status: 'running',
      cpu: 0.1,
      memoryUsed: 1,
      memoryTotal: 2,
      diskUsed: 3,
      diskTotal: 4,
      vmid: 100,
    ),
  ],
  clusterStatus: {'name': 'lab'},
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('backoff', () {
    const base = Duration(seconds: 10);
    test('doubles per failure and caps', () {
      expect(backoffDelay(base, 0), base);
      expect(backoffDelay(base, 1), const Duration(seconds: 20));
      expect(backoffDelay(base, 3), const Duration(seconds: 80));
      expect(backoffDelay(base, 20), const Duration(minutes: 5));
    });
    test('a base above the cap is kept', () {
      expect(
        backoffDelay(const Duration(minutes: 10), 2),
        const Duration(minutes: 10),
      );
    });
  });

  group('RefreshScheduler', () {
    testWidgets('ticks, backs off on failure, resets on success', (t) async {
      var calls = 0;
      var ok = false;
      final s = RefreshScheduler(
        interval: () => const Duration(seconds: 10),
        onTick: () async {
          calls++;
          return ok;
        },
        observeLifecycle: false,
      )..start();
      await t.pump(const Duration(seconds: 10));
      expect(calls, 1);
      expect(s.failures, 1);
      await t.pump(const Duration(seconds: 19));
      expect(calls, 1); // next one is at +20 s
      await t.pump(const Duration(seconds: 1));
      expect(calls, 2);
      expect(s.failures, 2);
      ok = true;
      await t.pump(const Duration(seconds: 40));
      expect(calls, 3);
      expect(s.failures, 0);
      expect(s.nextDelay, const Duration(seconds: 10));
      s.stop();
    });

    testWidgets('pauses in the background and catches up on resume', (t) async {
      var calls = 0;
      var clock = DateTime(2026);
      final s = RefreshScheduler(
        clock: () => clock,
        interval: () => const Duration(seconds: 10),
        onTick: () async {
          calls++;
          return true;
        },
        observeLifecycle: false,
      )..start();
      await t.pump(const Duration(seconds: 10));
      expect(calls, 1);
      s.pauseForBackground(true);
      expect(s.isPaused, isTrue);
      await t.pump(const Duration(minutes: 5));
      clock = clock.add(const Duration(minutes: 5));
      expect(calls, 1);
      s.pauseForBackground(false);
      await t.pump(const Duration(milliseconds: 1));
      expect(calls, 2); // overdue, so refreshed at once
      s.stop();
    });

    testWidgets('lifecycle observer drives pause and resume', (t) async {
      var calls = 0;
      final s = RefreshScheduler(
        interval: () => const Duration(seconds: 10),
        onTick: () async {
          calls++;
          return true;
        },
      )..start();
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await t.pump(const Duration(minutes: 1));
      expect(calls, 0);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pump(const Duration(milliseconds: 1));
      expect(calls, 1);
      s.stop();
    });

    testWidgets('never runs two ticks at once', (t) async {
      var calls = 0;
      final pending = Completer<bool>();
      final s = RefreshScheduler(
        interval: () => const Duration(seconds: 10),
        onTick: () {
          calls++;
          return pending.future;
        },
        observeLifecycle: false,
      )..start();
      await t.pump(const Duration(seconds: 10));
      expect(calls, 1);
      s.pauseForBackground(true);
      s.pauseForBackground(false);
      await t.pump(const Duration(milliseconds: 1));
      s.restart();
      await t.pump(const Duration(seconds: 30));
      expect(calls, 1);
      pending.complete(true);
      await t.pump();
      await t.pump(const Duration(seconds: 10));
      expect(calls, 2);
      s.stop();
    });

    testWidgets('skips ticks while the screen is not visible', (t) async {
      var calls = 0;
      var visible = false;
      final s = RefreshScheduler(
        interval: () => const Duration(seconds: 10),
        isVisible: () => visible,
        onTick: () async {
          calls++;
          return true;
        },
        observeLifecycle: false,
      )..start();
      await t.pump(const Duration(seconds: 30));
      expect(calls, 0);
      visible = true;
      await t.pump(const Duration(seconds: 10));
      expect(calls, 1);
      s.stop();
    });
  });

  group('PveSnapshot.fingerprint', () {
    test('is memoized and equals the encoded cache json', () {
      final snap = sample();
      expect(snap.fingerprint, jsonEncode(snap.toCacheJson()));
      expect(identical(snap.fingerprint, snap.fingerprint), isTrue);
    });
  });

  group('SnapshotCache', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('round-trips a snapshot quickly and keeps servers apart', () async {
      final cache = SnapshotCache.instance;
      await cache.save('https://a:8006', 'root', sample());
      final sw = Stopwatch()..start();
      final loaded = await cache.load('https://a:8006', 'root');
      sw.stop();
      expect(sw.elapsedMilliseconds, lessThan(200));
      expect(loaded, isNotNull);
      expect(loaded!.nodes.single.name, 'pve1');
      expect(loaded.resources.single.vmid, 100);
      expect(loaded.clusterName, 'lab');
      expect(await cache.load('https://b:8006', 'root'), isNull);
    });

    test('too old or corrupt entries are ignored', () async {
      final cache = SnapshotCache.instance;
      final old = DateTime.now().subtract(const Duration(days: 8));
      await cache.save('o', 'u', sample(), now: old);
      expect(await cache.load('o', 'u'), isNull);
      SharedPreferences.setMockInitialValues({
        SnapshotCache.keyFor('o', 'u'): '{not json',
      });
      expect(await cache.load('o', 'u'), isNull);
    });
  });
}
