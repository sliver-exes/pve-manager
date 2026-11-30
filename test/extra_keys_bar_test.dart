import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pve_manager/core/terminal/extra_keys_mode.dart';
import 'package:pve_manager/data/repositories/app_settings_repository.dart';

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

  test('setting defaults to auto and persists', () async {
    final repo = AppSettingsRepository.instance;
    expect(await repo.getExtraKeysBarMode(), ExtraKeysBarMode.auto);
    await repo.setExtraKeysBarMode(ExtraKeysBarMode.never);
    expect(await repo.getExtraKeysBarMode(), ExtraKeysBarMode.never);
    await repo.setExtraKeysBarMode(ExtraKeysBarMode.always);
    expect(await repo.getExtraKeysBarMode(), ExtraKeysBarMode.always);
  });
}
