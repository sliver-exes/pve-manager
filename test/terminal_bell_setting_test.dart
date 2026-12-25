import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/data/repositories/app_settings_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('the bell does not vibrate until the user turns it on', () async {
    final repo = AppSettingsRepository.instance;
    expect(await repo.getBellVibrate(), isFalse);
    await repo.setBellVibrate(true);
    expect(await repo.getBellVibrate(), isTrue);
    await repo.setBellVibrate(false);
    expect(await repo.getBellVibrate(), isFalse);
  });
}
