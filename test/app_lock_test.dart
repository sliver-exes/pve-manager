import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/security/app_lock_controller.dart';
import 'package:pve_manager/core/security/app_lock_policy.dart';
import 'package:pve_manager/core/theme/accent_choice.dart';
import 'package:pve_manager/data/repositories/app_settings_repository.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/ui/theme.dart';
import 'package:pve_manager/view/lock/app_lock_gate.dart';

class _FakeController extends AppLockController {
  _FakeController({
    bool lockEnabled = true,
    AppLockTimeout lockTimeout = AppLockTimeout.immediately,
    this.available = true,
    this.authResult = true,
  }) {
    enabled = lockEnabled;
    timeout = lockTimeout;
  }

  bool available;
  bool authResult;
  bool availabilityThrows = false;
  int prompts = 0;

  @override
  Future<void> load() async {
    loaded = true;
    notifyListeners();
  }

  @override
  Future<bool> isAuthAvailable() async {
    if (availabilityThrows) {
      throw StateError('plugin error');
    }
    return available;
  }

  @override
  Future<bool> authenticate(String reason) async {
    prompts++;
    return authResult;
  }
}

class _FailingSettings implements AppSettingsRepository {
  @override
  Future<void> setAppLockEnabled(bool value) async =>
      throw StateError('disk full');

  @override
  Future<void> setAppLockTimeout(AppLockTimeout value) async =>
      throw StateError('disk full');

  @override
  Future<void> setHideInRecents(bool value) async =>
      throw StateError('disk full');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _AuthOk extends AppLockController {
  _AuthOk() : super(settings: _FailingSettings());

  @override
  Future<bool> isAuthAvailable() async => true;

  @override
  Future<bool> authenticate(String reason) async => true;
}

void main() {
  test('a failed write leaves the in-memory lock state unchanged', () async {
    final c = _AuthOk();
    expect(await c.enable('r'), isFalse);
    expect(c.enabled, isFalse);

    c.enabled = true;
    await c.disable();
    expect(c.enabled, isTrue);

    await c.setTimeout(AppLockTimeout.values.last);
    expect(c.timeout, AppLockTimeout.immediately);

    await c.setHideInRecents(true);
    expect(c.hideInRecents, isFalse);
  });

  group('shouldLockOnResume', () {
    final t0 = DateTime(2026, 11, 29, 9);

    bool lock(
      AppLockTimeout timeout,
      Duration away, {
      bool enabled = true,
      bool backgrounded = true,
    }) => shouldLockOnResume(
      enabled: enabled,
      backgroundedAt: backgrounded ? t0 : null,
      now: t0.add(away),
      timeout: timeout,
    );

    test('immediately locks on any resume', () {
      expect(lock(AppLockTimeout.immediately, Duration.zero), isTrue);
      expect(
        lock(AppLockTimeout.immediately, const Duration(seconds: 1)),
        isTrue,
      );
    });

    test('1 minute: locks at 1 minute, not before', () {
      expect(
        lock(AppLockTimeout.oneMinute, const Duration(seconds: 59)),
        isFalse,
      );
      expect(
        lock(AppLockTimeout.oneMinute, const Duration(minutes: 1)),
        isTrue,
      );
    });

    test('5 minutes: locks at 5 minutes, not before', () {
      expect(
        lock(AppLockTimeout.fiveMinutes, const Duration(minutes: 4)),
        isFalse,
      );
      expect(
        lock(AppLockTimeout.fiveMinutes, const Duration(minutes: 5)),
        isTrue,
      );
    });

    test('never locks when disabled or not backgrounded', () {
      expect(
        lock(
          AppLockTimeout.immediately,
          const Duration(hours: 1),
          enabled: false,
        ),
        isFalse,
      );
      expect(
        lock(
          AppLockTimeout.immediately,
          const Duration(hours: 1),
          backgrounded: false,
        ),
        isFalse,
      );
    });

    test('a clock that went backwards locks', () {
      expect(
        lock(AppLockTimeout.fiveMinutes, const Duration(minutes: -10)),
        isTrue,
      );
    });

    test('timeout names round trip, unknown falls back to immediately', () {
      for (final v in AppLockTimeout.values) {
        expect(AppLockTimeout.fromName(v.name), v);
      }
      expect(AppLockTimeout.fromName('zzz'), AppLockTimeout.immediately);
      expect(AppLockTimeout.fromName(null), AppLockTimeout.immediately);
    });
  });

  group('back handling after unlock', () {
    final calls = <bool>[];
    final navKey = GlobalKey<NavigatorState>();

    setUp(() {
      calls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'SystemNavigator.setFrameworkHandlesBack') {
              calls.add(call.arguments as bool);
            }
            return null;
          });
    });
    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    Widget app(_FakeController c, DateTime Function() clock) => MaterialApp(
      navigatorKey: navKey,
      theme: buildBTheme(
        brightness: Brightness.dark,
        accent: AccentChoice.crimson.color,
      ),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      builder: (context, child) => AppLockGate(
        controller: c,
        clock: clock,
        navigatorKey: navKey,
        child: child!,
      ),
      home: const Scaffold(body: Text('root')),
    );

    testWidgets('unlock at the root leaves back to the system (false)', (
      tester,
    ) async {
      final c = _FakeController();
      // WidgetsApp ignores navigation notifications until it knows the app
      // lifecycle (app.dart:1443-1446); a real app is resumed here.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(app(c, DateTime.now));
      await tester.pumpAndSettle();
      expect(find.text('PVE Manager is locked'), findsNothing);
      expect(calls, isNotEmpty);
      expect(calls.last, isFalse);
    });

    testWidgets('lock and unlock with a pushed route leaves it true', (
      tester,
    ) async {
      final c = _FakeController();
      var now = DateTime(2026, 11, 29, 9);
      await tester.pumpWidget(app(c, () => now));
      await tester.pumpAndSettle();

      unawaited(
        navKey.currentState!.push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('pushed')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(calls.last, isTrue);

      final binding = tester.binding;
      binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      now = now.add(const Duration(seconds: 5));
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('PVE Manager is locked'), findsNothing);
      expect(calls.last, isTrue);

      navKey.currentState!.pop();
      await tester.pumpAndSettle();
      expect(calls.last, isFalse);
    });
  });

  group('AppLockGate', () {
    Widget host(_FakeController c, DateTime Function() clock) => MaterialApp(
      theme: buildBTheme(
        brightness: Brightness.dark,
        accent: AccentChoice.crimson.color,
      ),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: AppLockGate(
        controller: c,
        clock: clock,
        child: const Scaffold(body: Text('secret content')),
      ),
    );

    testWidgets('cold start locks, unlock reveals the app', (tester) async {
      final c = _FakeController(authResult: false);
      final now = DateTime(2026, 11, 29, 9);
      await tester.pumpWidget(host(c, () => now));
      await tester.pumpAndSettle();
      expect(c.prompts, 1);
      expect(find.text('PVE Manager is locked'), findsOneWidget);
      expect(find.text('Authentication did not succeed.'), findsOneWidget);

      c.authResult = true;
      await tester.tap(find.text('Unlock'));
      await tester.pumpAndSettle();
      expect(find.text('PVE Manager is locked'), findsNothing);
      expect(find.text('secret content'), findsOneWidget);
    });

    testWidgets('lock panel scrolls instead of overflowing when tiny', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(640, 300);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final c = _FakeController(authResult: false);
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(640, 300),
            textScaler: TextScaler.linear(2.5),
          ),
          child: host(c, DateTime.now),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(SingleChildScrollView), findsWidgets);
      expect(find.text('Authentication did not succeed.'), findsOneWidget);
    });

    testWidgets('lock disabled shows the app straight away', (tester) async {
      final c = _FakeController(lockEnabled: false);
      await tester.pumpWidget(host(c, DateTime.now));
      await tester.pumpAndSettle();
      expect(c.prompts, 0);
      expect(find.text('PVE Manager is locked'), findsNothing);
    });

    testWidgets('resume after the timeout locks again, before it does not', (
      tester,
    ) async {
      final c = _FakeController(lockTimeout: AppLockTimeout.oneMinute);
      var now = DateTime(2026, 11, 29, 9);
      await tester.pumpWidget(host(c, () => now));
      await tester.pumpAndSettle();
      expect(find.text('secret content'), findsOneWidget);

      final binding = tester.binding;
      binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      now = now.add(const Duration(seconds: 30));
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('PVE Manager is locked'), findsNothing);

      binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      now = now.add(const Duration(minutes: 2));
      c.authResult = false;
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('PVE Manager is locked'), findsOneWidget);
    });

    testWidgets('no screen lock on the device means nothing to ask', (
      tester,
    ) async {
      final c = _FakeController(available: false);
      await tester.pumpWidget(host(c, DateTime.now));
      await tester.pumpAndSettle();
      expect(c.prompts, 0);
      expect(find.text('secret content'), findsOneWidget);
    });

    testWidgets('a failing availability check keeps the app locked', (
      tester,
    ) async {
      final c = _FakeController()..availabilityThrows = true;
      await tester.pumpWidget(host(c, DateTime.now));
      await tester.pumpAndSettle();
      expect(c.prompts, 0);
      expect(find.text('PVE Manager is locked'), findsOneWidget);
      expect(find.text('Authentication did not succeed.'), findsOneWidget);
    });
  });
}
