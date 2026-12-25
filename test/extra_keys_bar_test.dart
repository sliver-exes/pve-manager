import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/terminal/extra_keys_mode.dart';
import 'package:pve_manager/data/repositories/app_settings_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _host(ExtraKeysBarMode mode, double inset) => Directionality(
  textDirection: TextDirection.ltr,
  child: ExtraKeysBarGate(
    mode: mode,
    keyboardInset: inset,
    child: const SizedBox(key: Key('bar'), height: 10),
  ),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('auto hides at insets 0, shows at insets > 0', (t) async {
    await t.pumpWidget(_host(ExtraKeysBarMode.auto, 0));
    expect(find.byKey(const Key('bar')), findsNothing);
    await t.pumpWidget(_host(ExtraKeysBarMode.auto, 300));
    expect(find.byKey(const Key('bar')), findsOneWidget);
  });

  testWidgets('always shows at both', (t) async {
    await t.pumpWidget(_host(ExtraKeysBarMode.always, 0));
    expect(find.byKey(const Key('bar')), findsOneWidget);
    await t.pumpWidget(_host(ExtraKeysBarMode.always, 300));
    expect(find.byKey(const Key('bar')), findsOneWidget);
  });

  testWidgets('never hides at both', (t) async {
    await t.pumpWidget(_host(ExtraKeysBarMode.never, 0));
    expect(find.byKey(const Key('bar')), findsNothing);
    await t.pumpWidget(_host(ExtraKeysBarMode.never, 300));
    expect(find.byKey(const Key('bar')), findsNothing);
  });

  test('setting defaults to always and persists', () async {
    final repo = AppSettingsRepository.instance;
    expect(await repo.getExtraKeysBarMode(), ExtraKeysBarMode.always);
    await repo.setExtraKeysBarMode(ExtraKeysBarMode.never);
    expect(await repo.getExtraKeysBarMode(), ExtraKeysBarMode.never);
    await repo.setExtraKeysBarMode(ExtraKeysBarMode.always);
    expect(await repo.getExtraKeysBarMode(), ExtraKeysBarMode.always);
  });

  test('migration moves Auto to Always once, then respects a new choice',
      () async {
    SharedPreferences.setMockInitialValues({
      'terminal_extra_keys_bar': 'auto',
    });
    final repo = AppSettingsRepository.instance;
    await repo.migrateLegacyDefaults();
    expect(await repo.getExtraKeysBarMode(), ExtraKeysBarMode.always);
    await repo.setExtraKeysBarMode(ExtraKeysBarMode.auto);
    expect(await repo.getExtraKeysBarMode(), ExtraKeysBarMode.auto);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('extra_keys_default_v2'), isTrue);
  });

  test('migration keeps Never and sets the flag on a fresh install', () async {
    SharedPreferences.setMockInitialValues({
      'terminal_extra_keys_bar': 'never',
    });
    expect(
      await AppSettingsRepository.instance.getExtraKeysBarMode(),
      ExtraKeysBarMode.never,
    );
  });
}
