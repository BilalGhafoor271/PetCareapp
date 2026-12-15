import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pawpilot/core/routes.dart';
import 'package:pawpilot/core/theme/theme.dart';
import 'package:pawpilot/core/widgets/widgets.dart';
import 'package:pawpilot/data/app_services.dart';
import 'package:pawpilot/data/content.dart';
import 'package:pawpilot/engine/symptom_engine.dart';
import 'package:pawpilot/features/money/money_routes.dart';
import 'package:pawpilot/features/money/money_tab.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Explain a bill: open from Money, see the example explained line by line, save it to Money.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final content = await AppContent.load();
    await SymptomEngine.load(content.raw);
  });

  Future<void> settle(WidgetTester t, [int n = 10]) async {
    for (var i = 0; i < n; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('Money → Explain a bill → example → Save to Money', (t) async {
    SharedPreferences.setMockInitialValues({});
    final app = AppServices();
    await t.runAsync(() async {
      await app.init();
      await app.startDemo();
    });
    await t.binding.setSurfaceSize(const Size(430, 4000));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(AppScope(
      services: app,
      child: MaterialApp(theme: buildTheme(PPColors.light), onGenerateRoute: (s) => MaterialPageRoute(settings: s, builder: moneyRoutes[s.name]!), home: const Scaffold(body: MoneyTab())),
    ));
    await settle(t, 8);
    await t.tap(find.text('Explain a bill'));
    await settle(t);
    expect(find.text('What did I\npay for?'), findsOneWidget);
    // one button; it offers the camera, the photo library or a file (PDF, Word, picture)
    expect(find.text('Take a photo'), findsNothing);
    await t.tap(find.text('Upload a bill'));
    await settle(t);
    expect(find.text('Take a photo'), findsOneWidget);
    expect(find.text('Choose a photo'), findsOneWidget);
    expect(find.text('Choose a file'), findsOneWidget);
    expect(find.text('PDF, Word file or picture'), findsOneWidget);
    await t.tapAt(const Offset(20, 20)); // close the sheet
    await settle(t);

    await t.tap(find.text('See an example first'));
    await settle(t);
    expect(find.text('Bill, explained'), findsOneWidget);
    await settle(t);
    expect(find.text('Line by line'), findsOneWidget);
    expect(find.text('Blood count and blood chemistry'), findsOneWidget);
    expect(find.text('Anti-sickness medicine'), findsOneWidget);
    expect(find.textContaining('add up to the total', findRichText: true), findsOneWidget);
    expect(find.textContaining('No double charges found', findRichText: true), findsOneWidget);
    expect(find.textContaining('Most of this bill', findRichText: true), findsOneWidget);
    expect(find.textContaining('Nov 14, 2026'), findsOneWidget);
    expect(t.takeException(), isNull);

    final before = app.money.expenses.length;
    // the download button in the bar saves the bill to Money
    await t.tap(find.byWidgetPredicate((w) => w is PPIconButton && w.label == 'Save to Money'));
    await settle(t);
    await t.tap(find.widgetWithText(PPButton, 'Save'));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await settle(t);
    expect(app.money.expenses.length, before + 1);
    final e = app.money.expenses.firstWhere((e) => e.label == 'Riverside Animal Clinic');
    expect(e.amount, 445.08);
    expect(e.category, 'vet');
    expect(e.note, contains('X-ray'));
    expect(find.text('Bill, explained'), findsOneWidget); // stays on the explanation
    expect(Routes.bill, '/money/bill');
  });
}
