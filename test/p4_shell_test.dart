import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/security/app_lock_controller.dart';
import 'package:pve_manager/data/models/proxmox_auth_mode.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/view/home/widgets/server_form_dialog.dart';
import 'package:pve_manager/view/lock/app_lock_gate.dart';

class _Controller extends AppLockController {
  _Controller() {
    enabled = true;
  }

  bool authResult = false;

  @override
  Future<void> load() async {
    loaded = true;
    notifyListeners();
  }

  @override
  Future<bool> isAuthAvailable() async => true;

  @override
  Future<bool> authenticate(String reason) async => authResult;
}

Widget _app(Widget home, {double scale = 1}) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: child!,
  ),
  home: home,
);

void main() {
  testWidgets('locked gate reports itself, drops focus and stops tickers', (
    tester,
  ) async {
    final c = _Controller();
    final field = FocusNode();
    addTearDown(field.dispose);
    late BuildContext childContext;
    await tester.pumpWidget(
      _app(
        AppLockGate(
          controller: c,
          child: Scaffold(
            body: Builder(
              builder: (context) {
                childContext = context;
                return TextField(focusNode: field);
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(AppLockGate.isLocked, isTrue);
    expect(TickerMode.valuesOf(childContext).enabled, isFalse);
    field.requestFocus();
    await tester.pump();
    expect(field.hasFocus, isFalse, reason: 'ExcludeFocus while locked');

    c.authResult = true;
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();
    expect(AppLockGate.isLocked, isFalse);
    expect(TickerMode.valuesOf(childContext).enabled, isTrue);
  });

  for (final width in [320.0, 360.0]) {
    testWidgets('server form auth mode fits at 2.0 scale, ${width}dp', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _app(const Scaffold(body: ServerFormDialog()), scale: 2),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(ChoiceChip), findsNWidgets(2));
      await tester.tap(find.text('API token'));
      await tester.pumpAndSettle();
      expect(find.text('Token ID'), findsOneWidget);
    });
  }

  testWidgets('server form keeps the segmented control at normal scale', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const Scaffold(body: ServerFormDialog())));
    await tester.pumpAndSettle();
    expect(find.byType(SegmentedButton<ProxmoxAuthMode>), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNothing);
  });
}
