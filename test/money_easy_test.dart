import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pawpilot/core/theme/theme.dart';
import 'package:pawpilot/core/widgets/widgets.dart';
import 'package:pawpilot/data/app_services.dart';
import 'package:pawpilot/data/content.dart';
import 'package:pawpilot/engine/symptom_engine.dart';
import 'package:pawpilot/features/money/money_routes.dart';
import 'package:pawpilot/features/money/money_tab.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Money: tap what you paid for, type the amount, Add expense.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final content = await AppContent.load();
    await SymptomEngine.load(content.raw);
  });

  testWidgets('Add spending: Food → amount → Add expense adds to this month', (t) async {
    SharedPreferences.setMockInitialValues({});
    final app = AppServices();
    await t.runAsync(() async {
      await app.init();
      await app.startDemo();
    });
    await t.binding.setSurfaceSize(const Size(430, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(AppScope(
      services: app,
      child: MaterialApp(theme: buildTheme(PPColors.light), onGenerateRoute: (s) => MaterialPageRoute(settings: s, builder: moneyRoutes[s.name]!), home: const Scaffold(body: MoneyTab())),
    ));
    await t.pump(const Duration(milliseconds: 800));
    expect(find.textContaining('spent so far'), findsOneWidget);
    final before = app.money.spentThisMonth();
    await t.tap(find.text('Food').first); // the Add spending tile
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Add expense'), findsWidgets);
    await t.enterText(find.byType(TextField).first, '12.50'); // the big amount
    await t.pump();
    await t.tap(find.text(app.pets.pets.first.name).last); // For
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.widgetWithText(PPButton, 'Add expense'));
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(app.money.spentThisMonth(), closeTo(before + 12.5, .001));
    expect(app.money.expensesFor().first.label, 'Food');
    await t.pump(const Duration(seconds: 3));
    expect(t.takeException(), isNull);
  });
}
