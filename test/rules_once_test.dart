import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pawpilot/core/theme/colors.dart';
import 'package:pawpilot/core/theme/theme.dart';
import 'package:pawpilot/data/app_services.dart';
import 'package:pawpilot/data/content.dart';
import 'package:pawpilot/features/community/widgets/safety.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The community rules are asked once on this phone, before the first message, never again.
void main() {
  setUpAll(() async => AppContent.load());

  testWidgets('rules: asked once, then never again', (t) async {
    t.view.physicalSize = const Size(1170, 2532);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    final app = AppServices();
    await t.runAsync(app.init);
    late BuildContext ctx;
    await t.pumpWidget(AppScope(
      services: app,
      child: MaterialApp(
        theme: buildTheme(PPColors.light),
        home: Scaffold(body: Builder(builder: (c) {
          ctx = c;
          return const SizedBox();
        })),
      ),
    ));
    final results = <bool>[];
    Future<void> pumpABit() async {
      for (var i = 0; i < 12; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    CommunitySafety.check(ctx, 'Hi').then(results.add);
    await pumpABit();
    expect(find.text('Community rules'), findsOneWidget, reason: 'asked before the first message');
    await t.tap(find.text('I agree'));
    await pumpABit();
    expect(results, [true]);
    expect(app.prefs.getBool('pp:rulesAgreed'), isTrue);

    for (var i = 0; i < 3; i++) {
      CommunitySafety.check(ctx, 'Hello again').then(results.add);
      await pumpABit();
      expect(find.text('Community rules'), findsNothing, reason: 'message ${i + 2} must not ask again');
    }
    expect(results, [true, true, true, true]);
  });
}
