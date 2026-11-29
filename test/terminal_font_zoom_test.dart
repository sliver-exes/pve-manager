import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pve_manager/core/settings/app_preferences.dart';
import 'package:pve_manager/core/settings/terminal_font.dart';
import 'package:pve_manager/data/repositories/app_settings_repository.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('settings persistence', () {
    test('defaults: Ubuntu Mono, 13 pt, 100% display size, 5000 lines', () async {
      final repo = AppSettingsRepository.instance;
      expect(await repo.getTerminalFont(), TerminalFont.ubuntuMono);
      expect(await repo.getTerminalFontSize(), 13);
      expect(await repo.getDisplayScale(), 1.0);
      expect(await repo.getTerminalScrollback(), 5000);
    });

    test('font, size and display scale round-trip and clamp', () async {
      final repo = AppSettingsRepository.instance;
      await repo.setTerminalFont(TerminalFont.firaCode);
      await repo.setTerminalFontSize(40);
      await repo.setDisplayScale(0.1);
      expect(await repo.getTerminalFont(), TerminalFont.firaCode);
      expect(await repo.getTerminalFontSize(), 28);
      expect(await repo.getDisplayScale(), 0.85);
      await repo.setTerminalFontSize(16.5);
      expect(await repo.getTerminalFontSize(), 16.5);
    });

    test('unknown stored font falls back to the default', () async {
      SharedPreferences.setMockInitialValues({'terminal_font': 'comicSans'});
      expect(
        await AppSettingsRepository.instance.getTerminalFont(),
        TerminalFont.defaultFont,
      );
    });

    test('AppPreferences persists display size', () async {
      final prefs = AppPreferences();
      var notified = 0;
      prefs.addListener(() => notified++);
      prefs.setDisplayScale(1.2);
      expect(prefs.displayScale, 1.2);
      expect(notified, 1);
      await Future<void>.delayed(Duration.zero);
      expect(await AppSettingsRepository.instance.getDisplayScale(), 1.2);
      prefs.setDisplayScale(5);
      expect(prefs.displayScale, 1.30);
    });
  });

  group('zoom clamping', () {
    test('clamps to 8..28', () {
      expect(clampTerminalFontSize(2), 8);
      expect(clampTerminalFontSize(99), 28);
      expect(clampTerminalFontSize(double.nan), 13);
    });

    test('pinch scale applies to the start size, snapped to half points', () {
      expect(zoomedTerminalFontSize(13, 1.0), 13);
      expect(zoomedTerminalFontSize(13, 1.5), 19.5);
      expect(zoomedTerminalFontSize(13, 10), 28);
      expect(zoomedTerminalFontSize(13, 0.1), 8);
    });
  });

  group('stty after zoom', () {
    test('sent at a shell prompt on a serial console', () {
      expect(
        shouldSendSttyAfterZoom(
          serial: true,
          recentOutput: 'x\r\nroot@vm:~# ',
        ),
        isTrue,
      );
    });

    test('not sent when the last line is not a prompt', () {
      expect(
        shouldSendSttyAfterZoom(serial: true, recentOutput: 'vm login: '),
        isFalse,
      );
      expect(
        shouldSendSttyAfterZoom(serial: true, recentOutput: 'top - 12:00\r\n'),
        isFalse,
      );
    });

    test('never for non-serial sessions', () {
      expect(
        shouldSendSttyAfterZoom(serial: false, recentOutput: 'root@vm:~# '),
        isFalse,
      );
    });

    test('command text', () {
      expect(sttyCommand(24, 80), 'stty rows 24 cols 80\r');
    });
  });
}
