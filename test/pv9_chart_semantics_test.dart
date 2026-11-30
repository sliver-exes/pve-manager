import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/widgets/cpu_history_chart.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';

void main() {
  testWidgets('chart announces latest, peak and average', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: MetricHistoryChart(
            values: const [0.2, 0.8, 0.5],
            semanticTitle: 'CPU',
            valueLabelBuilder: (v) => '${(v * 100).round()} %',
          ),
        ),
      ),
    );
    expect(
      find.bySemanticsLabel(
        'CPU: now 50 %, peak 80 %, average 50 % over the period shown',
      ),
      findsOneWidget,
    );
    handle.dispose();
  });
}
