import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/diagnostics/diagnostics_log.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/view/settings/diagnostics_settings_section.dart';

void main() {
  test('report lists versions and the last error, hiding secrets', () {
    final log = DiagnosticsLog.instance
      ..pveVersion = '8.2.4'
      ..recordError('401 PVEAPIToken=root@pam!x=abcd-1234 rejected');
    final text = log.report(os: 'android 14');
    expect(text, contains('PVE version: 8.2.4'));
    expect(text, contains('OS: android 14'));
    expect(text, contains('Last error: 401'));
    expect(text, isNot(contains('abcd-1234')));
  });

  test('redact hides the vncticket of a websocket failure', () {
    final shown = DiagnosticsLog.redact(
      "Connection to 'https://pve:8006/x?port=1&vncticket=abc' was not upgraded",
    );
    expect(shown, contains('vncticket=[hidden]'));
    expect(shown, isNot(contains('abc')));
  });

  test('redact hides quoted JSON secrets', () {
    final shown = DiagnosticsLog.redact('{"password":"hunter2","a":1}');
    expect(shown, isNot(contains('hunter2')));
  });

  testWidgets('tap copies the report', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    DiagnosticsLog.instance.pveVersion = '8.2.4';
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: Locale('en'),
        home: Scaffold(body: DiagnosticsSettingsSection()),
      ),
    );
    await tester.tap(find.byKey(const Key('copyDiagnostics')));
    await tester.pump();
    expect(copied, contains('PVE Manager'));
    expect(copied, contains('8.2.4'));
    expect(find.text('Copied'), findsOneWidget);
  });
}
