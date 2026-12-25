import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/app/pve_manager_app.dart';
import 'package:pve_manager/core/widgets/usage_line.dart';
import 'package:pve_manager/data/models/proxmox_auth_mode.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/models/pve_server_config.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/ui/widgets/b_progress.dart';
import 'package:pve_manager/view/dashboard/widgets/storage_list.dart';
import 'package:pve_manager/view/home/widgets/server_card.dart';
import 'package:pve_manager/view/home/widgets/server_form_dialog.dart';

void main() {
  testWidgets('shows the server list home screen', (WidgetTester tester) async {
    await tester.pumpWidget(const PveManagerApp());
    await tester.pump();

    expect(find.text('PVE Manager'), findsOneWidget);
    expect(find.byIcon(Icons.add_rounded), findsWidgets);
  });

  testWidgets('server card shows last login below username while connecting', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(720, 1280);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 360,
              child: ServerCard(
                server: const PveServerConfig(
                  name: 'Public',
                  origin: 'https://canary233.eu.org:442',
                  username: 'root',
                  password: 'secret',
                  realm: 'pam',
                  ignoreCertificateErrors: true,
                  lastConnectedAt: 1783350000000,
                ),
                isConnecting: true,
                onTap: () {},
                onLongPress: () {},
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('root@pam'), findsOneWidget);
    expect(find.textContaining('Last login:'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('usage line shows loading animation without stale text', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 360,
            child: UsageLine(
              label: 'Disk',
              value: 0,
              text: '- / 512.3 MiB',
              isLoading: true,
            ),
          ),
        ),
      ),
    );

    await tester.pump();

    expect(find.text('Disk'), findsOneWidget);
    expect(find.text('- / 512.3 MiB'), findsNothing);
    // Two static empty tracks (the short placeholder and the bar), nothing
    // that repeats.
    final bars = tester.widgetList<BProgress>(find.byType(BProgress));
    expect(bars, hasLength(2));
    expect(bars.every((bar) => bar.value == null), isTrue);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('server form exposes api token credential fields', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: Locale('en'),
        home: Scaffold(body: ServerFormDialog()),
      ),
    );

    await tester.tap(find.text('API token'));
    await tester.pumpAndSettle();

    expect(find.text('Token ID'), findsOneWidget);
    expect(find.text('Token secret'), findsOneWidget);
    expect(find.text('Username'), findsNothing);
    expect(find.text('Realm'), findsNothing);
    expect(find.byIcon(Icons.badge_rounded), findsOneWidget);
  });

  testWidgets('new server form verifies TLS certificates by default', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: Locale('en'),
        home: Scaffold(body: ServerFormDialog()),
      ),
    );

    final certificateSwitch = tester.widget<SwitchListTile>(
      find.byType(SwitchListTile),
    );
    expect(certificateSwitch.value, isFalse);
    expect(find.text('Ignore TLS certificate errors'), findsOneWidget);
    expect(find.textContaining('is pinned and any other one is refused'), findsOneWidget);
    expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
  });

  testWidgets('api token edit form reconstructs the complete token id', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: Locale('en'),
        home: Scaffold(
          body: ServerFormDialog(
            server: PveServerConfig(
              name: 'API',
              origin: 'https://pve.example:8006',
              username: 'root',
              password: '',
              realm: 'pam',
              authMode: ProxmoxAuthMode.apiToken,
              apiTokenId: 'mobile',
              apiTokenSecret: 'secret-uuid',
              ignoreCertificateErrors: true,
            ),
          ),
        ),
      ),
    );

    final tokenIdFields = tester
        .widgetList<TextFormField>(find.byType(TextFormField))
        .where((field) => field.controller?.text == 'root@pam!mobile');
    expect(tokenIdFields, hasLength(1));
    expect(find.text('Username'), findsNothing);
    expect(find.text('Realm'), findsNothing);
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isTrue,
    );
  });

  testWidgets('editing a server keeps a realm outside pam and pve', (
    WidgetTester tester,
  ) async {
    PveServerConfig? saved;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => saved = await showDialog<PveServerConfig>(
              context: context,
              builder: (_) => const ServerFormDialog(
                server: PveServerConfig(
                  name: 'Corp',
                  origin: 'https://pve.example:8006',
                  username: 'alice',
                  password: 'secret',
                  realm: 'corp',
                  ignoreCertificateErrors: false,
                ),
              ),
            ),
            child: const Text('edit'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('edit'));
    await tester.pumpAndSettle();
    expect(find.text('corp'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(saved?.realm, 'corp');
  });

  testWidgets('storage list opens storage details when tapped', (
    WidgetTester tester,
  ) async {
    PveResource? tappedStorage;
    const storage = PveResource(
      id: 'storage/local-lvm',
      type: 'storage',
      name: 'local-lvm',
      node: 'pve',
      status: 'available',
      cpu: 0,
      memoryUsed: 0,
      memoryTotal: 0,
      diskUsed: 40 * 1000,
      diskTotal: 100 * 1000,
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              StorageList(
                storages: const [storage],
                permissionDenied: false,
                onStorageTap: (value) => tappedStorage = value,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('local-lvm'), findsOneWidget);
    expect(find.text('pve'), findsOneWidget);
    await tester.tap(find.text('local-lvm'));
    expect(tappedStorage, same(storage));
  });
}
