import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/terminal/debounced_save.dart';

const _delay = Duration(milliseconds: 40);

Future<void> _wait(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  test('a burst saves once, with the last value, after the delay', () async {
    final saved = <double>[];
    final save = DebouncedSave<double>(save: saved.add, delay: _delay);
    for (var i = 0; i < 6; i++) {
      save.schedule(10.0 + i);
      await _wait(10);
    }
    expect(saved, isEmpty);
    await _wait(120);
    expect(saved, [15.0]);
    expect(save.hasPending, isFalse);
    await _wait(120);
    expect(saved, [15.0]);
  });

  test('dispose flushes a pending value and later values are ignored', () async {
    final saved = <double>[];
    final save = DebouncedSave<double>(save: saved.add, delay: _delay);
    save.schedule(14);
    save.dispose();
    expect(saved, [14.0]);
    save.schedule(15);
    await _wait(120);
    expect(saved, [14.0]);
  });

  test('flush with nothing pending does nothing', () {
    final saved = <int>[];
    final save = DebouncedSave<int>(save: saved.add, delay: _delay)..flush();
    expect(saved, isEmpty);
    save.dispose();
    expect(saved, isEmpty);
  });

  test('a failing save does not throw', () async {
    final save = DebouncedSave<int>(
      save: (_) => throw StateError('disk full'),
      delay: _delay,
    );
    save.schedule(1);
    await _wait(120);
    expect(save.hasPending, isFalse);
  });
}
