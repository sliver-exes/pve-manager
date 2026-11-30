import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/widgets/copyable_text.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';

void main() {
  testWidgets('long press copies the value and shows a toast', (tester) async {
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
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: Center(child: CopyableText('qemu 101 · pve1', copyValue: '101')),
        ),
      ),
    );
    await tester.longPress(find.byType(CopyableText));
    await tester.pump();
    expect(copied, '101');
    expect(find.text('Copied'), findsOneWidget);
  });
}
