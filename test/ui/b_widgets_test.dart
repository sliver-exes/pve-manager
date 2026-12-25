import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/theme/accent_choice.dart';
import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/theme.dart';
import 'package:pve_manager/ui/tokens.dart';
import 'package:pve_manager/ui/widgets/b_button.dart';
import 'package:pve_manager/ui/widgets/b_chip.dart';
import 'package:pve_manager/ui/widgets/b_dialog.dart';
import 'package:pve_manager/ui/widgets/b_empty_state.dart';
import 'package:pve_manager/ui/widgets/b_input.dart';
import 'package:pve_manager/ui/widgets/b_kbd.dart';
import 'package:pve_manager/ui/widgets/b_nav_bar.dart';
import 'package:pve_manager/ui/widgets/b_progress.dart';
import 'package:pve_manager/ui/widgets/b_row.dart';
import 'package:pve_manager/ui/widgets/b_section.dart';
import 'package:pve_manager/ui/widgets/b_sheet.dart';
import 'package:pve_manager/ui/widgets/b_status_dot.dart';
import 'package:pve_manager/ui/widgets/b_tab_bar.dart';
import 'package:pve_manager/ui/widgets/b_toast.dart';

Widget host(Widget child, {double scale = 1, Brightness b = Brightness.dark}) {
  return MaterialApp(
    theme: buildBTheme(brightness: b, accent: AccentChoice.crimson.color),
    builder: (context, c) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(scale)),
      child: c!,
    ),
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );
}

void main() {
  Future<void> phone(WidgetTester t) async {
    t.view.physicalSize = const Size(360 * 3, 800 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
  }

  group('BRow', () {
    testWidgets('is at least 48 dp high, taps, and shows the subtitle', (
      t,
    ) async {
      await phone(t);
      var taps = 0;
      await t.pumpWidget(
        host(
          BRow(
            title: const Text('pve1.lan'),
            subtitle: const Text('8006'),
            leading: const Icon(Icons.dns_rounded),
            trailing: const Text('12 ms'),
            onTap: () => taps++,
          ),
        ),
      );
      expect(t.getSize(find.byType(BRow)).height, greaterThanOrEqualTo(48));
      await t.tap(find.text('pve1.lan'));
      expect(taps, 1);
      expect(find.text('8006'), findsOneWidget);
    });

    testWidgets('does not overflow at text scale 2.0', (t) async {
      await phone(t);
      await t.pumpWidget(
        host(
          const BRow(
            title: Text('a-very-long-host-name.example.internal'),
            subtitle: Text('a long subtitle that has to wrap on a narrow row'),
            leading: Icon(Icons.dns_rounded),
            trailing: Text('12 ms'),
          ),
          scale: 2,
        ),
      );
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('BStatusDot is a 14 px box with a 6 px dot', (t) async {
    await phone(t);
    await t.pumpWidget(host(const BStatusDot(color: Colors.green, glow: true)));
    expect(t.getSize(find.byType(BStatusDot)), const Size(14, 14));
  });

  testWidgets('BChip and BKbd render and do not overflow at 2.0', (t) async {
    await phone(t);
    var taps = 0;
    await t.pumpWidget(
      host(
        Wrap(
          children: [
            const BChip(label: 'running', accent: true),
            BChip(label: 'lxc', onTap: () => taps++),
            const BKbd('Ctrl'),
          ],
        ),
        scale: 2,
      ),
    );
    expect(t.takeException(), isNull);
    expect(t.getSize(find.text('lxc')).height, greaterThan(0));
    await t.tap(find.text('lxc'));
    expect(taps, 1);
    expect(
      t.getSize(find.byType(InkWell).first).height,
      greaterThanOrEqualTo(48),
    );
  });

  group('BButton', () {
    testWidgets('has a 48 dp hit area and fires', (t) async {
      await phone(t);
      var taps = 0;
      await t.pumpWidget(
        host(
          Column(
            children: [
              BButton(
                label: 'Start',
                icon: Icons.play_arrow,
                onPressed: () => taps++,
              ),
              BButton(label: 'Cancel', primary: false, onPressed: () {}),
              BButton(label: 'Delete', destructive: true, onPressed: () {}),
            ],
          ),
          scale: 2,
        ),
      );
      expect(t.takeException(), isNull);
      for (final type in [FilledButton, OutlinedButton]) {
        expect(
          t.getSize(find.byType(type).first).height,
          greaterThanOrEqualTo(48),
        );
      }
      await t.tap(find.text('Start'));
      expect(taps, 1);
    });
  });

  testWidgets('BTabBar switches and keeps a 48 dp hit area', (t) async {
    await phone(t);
    var index = 0;
    await t.pumpWidget(
      host(
        StatefulBuilder(
          builder: (context, set) => BTabBar(
            labels: const ['Summary', 'Console', 'Tasks'],
            index: index,
            onChanged: (i) => set(() => index = i),
          ),
        ),
        scale: 2,
      ),
    );
    expect(t.takeException(), isNull);
    final tab = find.ancestor(
      of: find.text('Console'),
      matching: find.byType(InkWell),
    );
    expect(t.getSize(tab).height, greaterThanOrEqualTo(48));
    await t.tap(find.text('Console'));
    await t.pump();
    expect(index, 1);
  });

  testWidgets('BTabBar scrolls the selected tab into view', (t) async {
    await phone(t);
    var index = 0;
    late void Function(void Function()) rebuild;
    await t.pumpWidget(
      host(
        StatefulBuilder(
          builder: (context, set) {
            rebuild = set;
            return BTabBar(
              labels: [for (var i = 0; i < 12; i++) 'Tab number $i'],
              index: index,
              onChanged: (i) => set(() => index = i),
            );
          },
        ),
      ),
    );
    final screen = t.view.physicalSize.width / t.view.devicePixelRatio;
    expect(t.getTopLeft(find.text('Tab number 11')).dx, greaterThan(screen));
    rebuild(() => index = 11);
    await t.pumpAndSettle();
    final rect = t.getRect(find.text('Tab number 11'));
    expect(rect.left, greaterThanOrEqualTo(0));
    expect(rect.right, lessThanOrEqualTo(screen));
  });

  testWidgets('BTabBar and BNavBar expose a tap action to TalkBack', (t) async {
    await phone(t);
    final handle = t.ensureSemantics();
    final tabs = <int>[];
    final navs = <int>[];
    await t.pumpWidget(
      host(
        Column(
          children: [
            BTabBar(
              labels: const ['Summary', 'Console'],
              index: 0,
              onChanged: tabs.add,
            ),
            BNavBar(
              index: 0,
              onChanged: navs.add,
              items: const [
                BNavItem(icon: Icons.dns_rounded, label: 'SERVERS'),
                BNavItem(icon: Icons.dashboard_rounded, label: 'NODE'),
              ],
            ),
          ],
        ),
      ),
    );
    final tab = t.getSemantics(find.bySemanticsLabel('Console'));
    expect(tab.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    t.semantics.performAction(
      find.semantics.byLabel('Console'),
      SemanticsAction.tap,
    );
    expect(tabs, [1]);
    final nav = t.getSemantics(find.bySemanticsLabel('NODE'));
    expect(nav.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    t.semantics.performAction(
      find.semantics.byLabel('NODE'),
      SemanticsAction.tap,
    );
    expect(navs, [1]);
    handle.dispose();
  });

  testWidgets('BNavBar slides its marker to the tapped item', (t) async {
    await phone(t);
    var index = 0;
    await t.pumpWidget(
      host(
        StatefulBuilder(
          builder: (context, set) => BNavBar(
            index: index,
            onChanged: (i) => set(() => index = i),
            items: const [
              BNavItem(icon: Icons.dns_rounded, label: 'SERVERS'),
              BNavItem(icon: Icons.dashboard_rounded, label: 'NODE'),
              BNavItem(icon: Icons.settings_rounded, label: 'SETTINGS'),
            ],
          ),
        ),
        scale: 2,
      ),
    );
    expect(t.takeException(), isNull);
    expect(t.getSize(find.byType(BNavBar)).height, greaterThanOrEqualTo(78));
    await t.tap(find.text('SETTINGS'));
    await t.pump(const Duration(milliseconds: 200));
    expect(index, 2);
    expect(
      t.widget<AnimatedSlide>(find.byType(AnimatedSlide)).offset,
      const Offset(2, 0),
    );
  });

  testWidgets('BSectionHeader, BPanel, BProgress and BEmptyState render', (
    t,
  ) async {
    await phone(t);
    await t.pumpWidget(
      host(
        const Column(
          children: [
            BSectionHeader('NODES', trailing: Text('3')),
            BPanel(child: Text('panel body')),
            BProgress(value: 0.4),
            SizedBox(height: 200, child: BEmptyState(text: 'Nothing here')),
          ],
        ),
        scale: 2,
      ),
    );
    expect(t.takeException(), isNull);
    expect(find.text('panel body'), findsOneWidget);
    expect(find.text('Nothing here'), findsOneWidget);
    expect(find.byType(BProgress), findsOneWidget);
    final p = t.widget<CustomPaint>(
      find.descendant(
        of: find.byType(BProgress),
        matching: find.byType(CustomPaint),
      ),
    );
    expect(p.painter, isA<BBarPainter>());
  });

  testWidgets('BInput takes text and is about 40 dp painted', (t) async {
    await phone(t);
    final c = TextEditingController();
    addTearDown(c.dispose);
    await t.pumpWidget(
      host(BInput(controller: c, hint: 'search', prefixIcon: Icons.search)),
    );
    await t.enterText(find.byType(TextField), 'pve');
    expect(c.text, 'pve');
    expect(t.getSize(find.byType(TextField)).height, lessThanOrEqualTo(48));
  });

  testWidgets('sheet, dialog and toast open without a backdrop blur', (
    t,
  ) async {
    await phone(t);
    late BuildContext ctx;
    await t.pumpWidget(
      MaterialApp(
        theme: buildBTheme(
          brightness: Brightness.dark,
          accent: AccentChoice.crimson.color,
        ),
        home: Scaffold(
          body: Builder(
            builder: (c) {
              ctx = c;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    showBSheet<void>(
      context: ctx,
      surfaceKey: const Key('surface'),
      builder: (_) => const SizedBox(height: 60, child: Text('sheet')),
    );
    await t.pumpAndSettle();
    expect(find.text('sheet'), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNothing);
    final surface = t.widget<Material>(find.byKey(const Key('surface')));
    expect(surface.color, BPalette.dark.surf);
    Navigator.of(ctx).pop();
    await t.pumpAndSettle();

    showBDialog<void>(
      context: ctx,
      builder: (_) => const BDialog(title: Text('t'), content: Text('dialog')),
    );
    await t.pumpAndSettle();
    expect(find.text('dialog'), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNothing);
    Navigator.of(ctx).pop();
    await t.pumpAndSettle();

    showBToast(ctx, 'copied');
    await t.pump();
    expect(find.text('copied'), findsOneWidget);
    await t.pumpAndSettle(const Duration(seconds: 3));
  });

  testWidgets('theme extensions resolve under a plain MaterialApp', (t) async {
    late BColors colors;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            colors = c.b;
            return const SizedBox();
          },
        ),
      ),
    );
    expect(colors.bg, BPalette.light.bg);
  });
}
