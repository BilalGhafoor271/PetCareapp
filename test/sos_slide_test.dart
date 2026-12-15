import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pawpilot/core/theme/colors.dart';
import 'package:pawpilot/core/theme/theme.dart';
import 'package:pawpilot/features/ai/screens/first_aid_screens.dart';

/// The SOS call only starts after a full slide: a tap or a short drag does nothing.
void main() {
  testWidgets('slide to call needs a full slide', (t) async {
    var calls = 0;
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(PPColors.light),
      home: Scaffold(body: Center(child: SizedBox(width: 320, child: SlideToCall(label: 'Slide to call ASPCA', semanticLabel: 'Call ASPCA', onCall: () => calls++)))),
    ));
    final knob = find.byType(GestureDetector).last;
    await t.tap(knob);
    await t.pumpAndSettle();
    expect(calls, 0, reason: 'a tap must not call');
    await t.drag(knob, const Offset(120, 0));
    await t.pumpAndSettle();
    expect(calls, 0, reason: 'half a slide must not call');
    await t.drag(knob, const Offset(400, 0));
    await t.pump();
    expect(calls, 1);
    await t.pump(const Duration(seconds: 2));
  });
}
