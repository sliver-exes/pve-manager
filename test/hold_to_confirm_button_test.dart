import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/widgets/hold_to_confirm_button.dart';

void main() {
  testWidgets('semantic long press confirms once', (tester) async {
    final handle = tester.ensureSemantics();
    addTearDown(handle.dispose);
    var confirmed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HoldToConfirmButton(
            label: 'Hold to stop',
            onConfirmed: () => confirmed++,
          ),
        ),
      ),
    );
    final node = tester.getSemantics(find.byType(HoldToConfirmButton));
    final owner = node.owner!;
    owner.performAction(node.id, SemanticsAction.longPress);
    owner.performAction(node.id, SemanticsAction.longPress);
    expect(confirmed, 1);
  });

  testWidgets('a short tap does not confirm', (tester) async {
    var confirmed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HoldToConfirmButton(
            label: 'Hold to stop',
            onConfirmed: () => confirmed++,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Hold to stop'));
    await tester.pumpAndSettle();
    expect(confirmed, 0);
  });
}
