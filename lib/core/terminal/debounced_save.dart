import 'dart:async';

/// Saves the latest of a burst of values once, [delay] after the last one
/// (trailing debounce). A pinch reports the font size on every step; only the
/// final size needs to reach storage.
///
/// [flush] writes a pending value at once; [dispose] flushes and stops, so a
/// value is not lost when the owner goes away.
class DebouncedSave<T> {
  DebouncedSave({
    required this.save,
    this.delay = const Duration(milliseconds: 400),
  });

  final FutureOr<void> Function(T value) save;
  final Duration delay;

  Timer? _timer;
  T? _pending;
  bool _hasPending = false;
  bool _disposed = false;

  bool get hasPending => _hasPending;

  void schedule(T value) {
    if (_disposed) {
      return;
    }
    _pending = value;
    _hasPending = true;
    _timer?.cancel();
    _timer = Timer(delay, flush);
  }

  void flush() {
    _timer?.cancel();
    _timer = null;
    if (!_hasPending) {
      return;
    }
    final value = _pending as T;
    _pending = null;
    _hasPending = false;
    try {
      final result = save(value);
      if (result is Future<void>) {
        unawaited(result.catchError((Object _) {}));
      }
    } on Object {
      // Persisting a preference must never break the screen.
    }
  }

  void dispose() {
    flush();
    _disposed = true;
  }
}
