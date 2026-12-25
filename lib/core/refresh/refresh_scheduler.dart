import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Delay before the next refresh: [base] while all is well, doubling with every
/// consecutive failure up to [max].
Duration backoffDelay(Duration base, int failures, {Duration? max}) {
  final cap = max ?? const Duration(minutes: 5);
  if (failures <= 0) {
    return base;
  }
  final factor = math.pow(2, math.min(failures, 10)).toInt();
  final scaled = base * factor;
  return scaled > cap ? (base > cap ? base : cap) : scaled;
}

/// Auto-refresh loop shared by the screens.
///
/// * one timer chain, so refreshes never overlap;
/// * paused while the app is in the background (and caught up on resume);
/// * skips ticks while the screen is not the visible route;
/// * exponential backoff after failed refreshes, reset by the first success.
class RefreshScheduler with WidgetsBindingObserver {
  RefreshScheduler({
    required this.interval,
    required this.onTick,
    this.isVisible,
    this.maxBackoff = const Duration(minutes: 5),
    DateTime Function()? clock,
    bool observeLifecycle = true,
  }) : _now = clock ?? DateTime.now,
       _observe = observeLifecycle;

  /// Current base interval (read at every schedule, so changes apply).
  final Duration Function() interval;

  /// Runs one refresh. Returns true when it worked, false (or throws) when it
  /// failed, and null when it was skipped (a load was already in flight): a
  /// skipped tick neither resets nor raises the failure count.
  final Future<bool?> Function() onTick;

  /// Return false to skip a tick, for example when another route is on top.
  final bool Function()? isVisible;
  final Duration maxBackoff;
  final DateTime Function() _now;
  final bool _observe;

  Timer? _timer;
  var _running = false;
  var _background = false;
  var _inFlight = false;
  var _failures = 0;
  DateTime? _lastTick;

  int get failures => _failures;
  bool get isPaused => _background;
  bool get isRunning => _running;
  Duration get nextDelay =>
      backoffDelay(interval(), _failures, max: maxBackoff);

  void start() {
    if (_running) {
      restart();
      return;
    }
    _running = true;
    if (_observe) {
      WidgetsBinding.instance.addObserver(this);
    }
    _schedule(nextDelay);
  }

  /// Re-arms the timer, for example after the interval setting changed.
  void restart() {
    if (_running) {
      _schedule(nextDelay);
    }
  }

  void stop() {
    _running = false;
    _timer?.cancel();
    _timer = null;
    if (_observe) {
      WidgetsBinding.instance.removeObserver(this);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    pauseForBackground(
      state == AppLifecycleState.paused ||
          state == AppLifecycleState.hidden ||
          state == AppLifecycleState.detached,
    );
  }

  /// Visible for tests; called from the lifecycle observer.
  void pauseForBackground(bool background) {
    if (!_running || background == _background) {
      return;
    }
    _background = background;
    if (background) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    // Back in the foreground: catch up if a refresh is overdue.
    final last = _lastTick;
    final due = last == null || _now().difference(last) >= nextDelay;
    _schedule(due ? Duration.zero : nextDelay - _now().difference(last));
  }

  void _schedule(Duration delay) {
    _timer?.cancel();
    _timer = null;
    if (!_running || _background) {
      return;
    }
    _timer = Timer(delay, _fire);
  }

  Future<void> _fire() async {
    if (!_running || _background) {
      return;
    }
    if (isVisible != null && !isVisible!()) {
      _schedule(nextDelay);
      return;
    }
    if (_inFlight) {
      return; // The running tick schedules the next one when it ends.
    }
    _inFlight = true;
    bool? ok = false;
    try {
      ok = await onTick();
    } on Object {
      ok = false;
    } finally {
      _inFlight = false;
    }
    if (!_running) {
      return; // Stopped while the tick was running.
    }
    if (ok == null) {
      _schedule(nextDelay);
      return;
    }
    _lastTick = _now();
    _failures = ok ? 0 : _failures + 1;
    _schedule(nextDelay);
  }
}
