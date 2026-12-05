import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pawpilot/app.dart';
import 'package:pawpilot/data/app_services.dart';
import 'package:pawpilot/data/content.dart';
import 'package:pawpilot/engine/symptom_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Full journeys tapped through the real app, like a new user would.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final content = await AppContent.load();
    await SymptomEngine.load(content.raw);
  });

  Future<void> settle(WidgetTester t, [int n = 12]) async {
    for (var i = 0; i < n; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> tapText(WidgetTester t, String text) async {
    final f = find.text(text).last;
    await t.ensureVisible(f);
    await t.pump();
    await t.tap(f);
    await settle(t);
  }

  testWidgets('sign up → recovery code → add pet screen; then forgot password works', (t) async {
    await t.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => t.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues({});
    final app = AppServices();
    await t.runAsync(() => app.init());
    await t.pumpWidget(PetleeApp(services: app));
    await settle(t);

    // 1. Log-in is the first screen
    expect(find.text('Welcome back'), findsOneWidget);
    await tapText(t, 'Create an account');

    // 2. Sign up
    await t.enterText(find.widgetWithText(TextField, 'e.g. Sara'), 'Nadia');
    await t.enterText(find.widgetWithText(TextField, 'you@example.com'), 'nadia@example.com');
    await t.enterText(find.widgetWithText(TextField, 'At least 8 characters'), 'goodpass1');
    await t.enterText(find.widgetWithText(TextField, 'Type it again'), 'goodpass1');
    expect(find.text('Country'), findsOneWidget);
    final create = find.text('Create account').last;
    await t.ensureVisible(create);
    await t.runAsync(() async {
      await t.tap(create);
      await Future<void>.delayed(const Duration(seconds: 2)); // password hashing
    });
    await settle(t, 20);

    // 3. Recovery code is shown once
    expect(find.text('Your recovery code'), findsOneWidget);
    final code = (t.widget<SelectableText>(find.byType(SelectableText)).data)!;
    expect(code, matches(RegExp(r'^[A-Z2-9]{4}-[A-Z2-9]{4}-[A-Z2-9]{4}$')));
    final saved = find.text("I've saved it");
    await t.ensureVisible(saved);
    await t.pump();
    await t.runAsync(() async {
      await t.tap(saved);
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await settle(t, 20);

    // 4. New user lands on "add your pet"
    expect(find.textContaining('Who are we caring'), findsOneWidget);
    expect(app.account.name, 'Nadia');

    // 5. Sign out, then "Forgot password?" with the code
    await t.runAsync(() => app.signOut());
    await settle(t, 20);
    expect(find.text('Welcome back'), findsOneWidget);
    await tapText(t, 'Forgot password?');
    expect(find.text('Forgot password'), findsWidgets);
    await t.enterText(find.widgetWithText(TextField, 'you@example.com'), 'nadia@example.com');
    await t.enterText(find.widgetWithText(TextField, 'e.g. K7QD-M2PX-9HTA'), code);
    await t.enterText(find.widgetWithText(TextField, 'At least 8 characters'), 'brandnew22');
    await t.runAsync(() async {
      await t.tap(find.text('Set new password'));
      await Future<void>.delayed(const Duration(seconds: 2));
    });
    await settle(t, 20);
    expect(app.signedIn, isTrue);
    await t.runAsync(() => app.signOut());
    expect(await t.runAsync(() => app.logIn('nadia@example.com', 'brandnew22')), isNull);
    expect(t.takeException(), isNull);
  });

  testWidgets('tapping outside a text field closes the keyboard', (t) async {
    SharedPreferences.setMockInitialValues({});
    final app = AppServices();
    await t.runAsync(() => app.init());
    await t.pumpWidget(PetleeApp(services: app));
    await settle(t);
    await t.tap(find.widgetWithText(TextField, 'you@example.com'));
    await t.pump();
    expect(FocusManager.instance.primaryFocus, isNot(isA<FocusScopeNode>()), reason: 'a text field has focus');
    await t.tapAt(const Offset(200, 200)); // empty space near the pictures
    await t.pump();
    expect(FocusManager.instance.primaryFocus, isA<FocusScopeNode>(), reason: 'no text field has focus');
  });
}
