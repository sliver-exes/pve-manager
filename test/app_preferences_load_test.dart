import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/settings/app_preferences.dart';
import 'package:pve_manager/core/theme/accent_choice.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('load notifies only for a changed value', () async {
    SharedPreferences.setMockInitialValues({
      'display_scale': 1.2,
      'accent_colour': AccentChoice.values.last.name,
    });
    final prefs = AppPreferences();
    var notified = 0;
    prefs.addListener(() => notified++);

    await prefs.load();
    expect(prefs.displayScale, 1.2);
    expect(notified, 1);

    await prefs.load();
    expect(notified, 1);
  });

  test('load with nothing saved does not notify', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = AppPreferences();
    var notified = 0;
    prefs.addListener(() => notified++);

    await prefs.load();
    expect(prefs.displayScale, 1);
    expect(notified, 0);
  });

  test(
    'dragging previews 20 steps without notifying, release saves once',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = AppPreferences();
      var notified = 0;
      prefs.addListener(() => notified++);

      for (var i = 0; i < 20; i++) {
        prefs.previewDisplayScale(0.85 + i * 0.02);
      }
      expect(notified, 0);
      expect(prefs.displayScaleListenable.value, closeTo(1.23, 0.001));
      expect(prefs.displayScale, 1, reason: 'not committed yet');
      expect(
        (await SharedPreferences.getInstance()).getDouble('display_scale'),
        isNull,
      );

      prefs.commitDisplayScale(1.2);
      expect(notified, 1);
      expect(prefs.displayScale, 1.2);
      await Future<void>.delayed(Duration.zero);
      expect(
        (await SharedPreferences.getInstance()).getDouble('display_scale'),
        1.2,
      );

      prefs.commitDisplayScale(1.2);
      expect(notified, 1, reason: 'same value: no notify');
    },
  );
}
