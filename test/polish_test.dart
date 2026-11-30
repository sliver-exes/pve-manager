import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/theme/app_tokens.dart';
import 'package:pve_manager/core/ui/glass_tokens.dart';
import 'package:pve_manager/core/ui/status_glow_chip.dart';
import 'package:pve_manager/core/widgets/empty_state.dart';
import 'package:pve_manager/core/widgets/menu_row.dart';
import 'package:pve_manager/core/widgets/status_pill.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';

void main() {
  for (final b in Brightness.values) {
    for (final accent in AccentChoice.values.where(
      (a) => a != AccentChoice.dynamic,
    )) {
      test('AA contrast ${b.name} ${accent.name}', () {
        final t = buildGlassTheme(
          brightness: b,
          accent: accent,
          reduceTransparency: false,
        );
        final s = t.colorScheme;
        expect(contrastRatio(s.primary, s.surface), greaterThanOrEqualTo(4.5));
        expect(contrastRatio(s.onPrimary, s.primary), greaterThanOrEqualTo(4.5));
        expect(contrastRatio(s.onSurface, s.surface), greaterThanOrEqualTo(7));
        expect(
          contrastRatio(s.onSurfaceVariant, s.surface),
          greaterThanOrEqualTo(4.5),
        );
        for (final tone in AppTone.values) {
          final fill = tone.fill.withValues(alpha: 0.16);
          final bg = Color.alphaBlend(fill, s.surface);
          expect(
            contrastRatio(tone.text(bg), bg),
            greaterThanOrEqualTo(4.5),
            reason: tone.name,
          );
        }
      });
    }
  }

  testWidgets('compact widgets do not overflow at 1.3x text', (tester) async {
    tester.view.physicalSize = const Size(360 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildGlassTheme(
          brightness: Brightness.light,
          accent: AccentChoice.crimson,
          reduceTransparency: false,
        ),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: Scaffold(
          body: ListView(
            children: [
              const EmptyState(text: 'Nothing here yet, add a server to begin'),
              const ListTile(
                leading: Icon(Icons.sync_rounded),
                title: Text('Auto refresh interval'),
                subtitle: Text('Every 30 seconds'),
                trailing: StatusPill(status: 'running'),
              ),
              const MenuRow(icon: Icons.edit_rounded, label: 'Edit'),
              const StatusGlowChip(label: 'Stopped', color: AppPalette.stopped),
            ],
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    final h = tester.getSize(find.byType(ListTile)).height;
    expect(h, greaterThanOrEqualTo(kAppRowHeight));
  });

  test('ListTile theme is compact', () {
    final t = buildGlassTheme(
      brightness: Brightness.dark,
      accent: AccentChoice.cyan,
      reduceTransparency: false,
    );
    expect(t.listTileTheme.minTileHeight, 48);
    expect(t.visualDensity, VisualDensity.compact);
    expect(t.textTheme.bodyMedium?.fontFamily, 'Inter');
  });
}
