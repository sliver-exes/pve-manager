import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/view/home/widgets/server_form_dialog.dart';

Widget app() => const MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: Locale('en'),
  home: Scaffold(body: ServerFormDialog()),
);

bool obscured(WidgetTester t, Finder f) =>
    t.widget<EditableText>(find.descendant(of: f, matching: find.byType(EditableText))).obscureText;

void main() {
  testWidgets('password eye toggles visibility', (tester) async {
    await tester.pumpWidget(app());
    final field = find.widgetWithText(TextFormField, 'Password');
    expect(obscured(tester, field), isTrue);
    await tester.tap(find.byKey(const Key('passwordReveal')));
    await tester.pump();
    expect(obscured(tester, field), isFalse);
  });

  testWidgets('token secret reveals and drops pasted whitespace', (tester) async {
    await tester.pumpWidget(app());
    await tester.tap(find.text('API token'));
    await tester.pumpAndSettle();
    final field = find.widgetWithText(TextFormField, 'Token secret');
    await tester.enterText(field, ' 1234-abcd \n');
    await tester.pump();
    await tester.tap(find.byKey(const Key('secretReveal')));
    await tester.pump();
    expect(obscured(tester, field), isFalse);
    expect(find.text('1234-abcd'), findsOneWidget);
  });
}
