import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pawpilot/app.dart';
import 'package:pawpilot/data/app_services.dart';
import 'package:pawpilot/features/account/screens/pet_basics_screen.dart';
import 'package:pawpilot/data/content.dart';
import 'package:pawpilot/engine/symptom_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Accounts live on this phone: email + password (stored only as a salted hash).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final content = await AppContent.load();
    await SymptomEngine.load(content.raw);
  });

  Future<AppServices> fresh([Map<String, Object> prefs = const {}]) async {
    SharedPreferences.setMockInitialValues(prefs);
    final app = AppServices();
    await app.init();
    return app;
  }

  test('create, log out, log in', () async {
    final app = await fresh();
    expect(await app.createAccount(email: 'Ana@Example.com', password: 'goodpass1', name: 'Ana'), isNull);
    expect(app.signedIn, isTrue);
    expect(app.account.name, 'Ana');
    await app.signOut();
    expect(app.signedIn, isFalse);

    expect(await app.logIn('ana@example.com', 'wrongpass'), contains('Wrong password'));
    expect(app.signedIn, isFalse);
    expect(await app.logIn('  ANA@example.com ', 'goodpass1'), isNull);
    expect(app.signedIn, isTrue);
    expect(app.account.name, 'Ana');
  });

  test('password is never stored in plain text', () async {
    final app = await fresh();
    await app.createAccount(email: 'b@example.com', password: 'secret-pass-42');
    final raw = app.prefs.getString('pp:auth:b@example.com')!;
    expect(raw, isNot(contains('secret-pass-42')));
    expect(raw, contains('salt'));
  });

  test('duplicate email and unknown email', () async {
    final app = await fresh();
    await app.createAccount(email: 'c@example.com', password: 'password1');
    await app.signOut();
    expect(await app.createAccount(email: 'c@example.com', password: 'other1234'), contains('already exists'));
    expect(await app.logIn('nobody@example.com', 'password1'), contains('No account'));
  });

  test('account made before passwords: first password is saved', () async {
    final app = await fresh({'pp:old@example.com:account': '{"email":"old@example.com","name":"Old"}'});
    expect(await app.logIn('old@example.com', 'newpass12'), isNull);
    await app.signOut();
    expect(await app.logIn('old@example.com', 'wrong'), contains('Wrong password'));
    expect(await app.logIn('old@example.com', 'newpass12'), isNull);
  });

  test('delete account removes the password too', () async {
    final app = await fresh();
    await app.createAccount(email: 'd@example.com', password: 'password1');
    await app.deleteAccount();
    expect(app.accountExists('d@example.com'), isFalse);
  });

  testWidgets('signed out: app opens on Log in, with a link to Create account', (t) async {
    t.view.physicalSize = const Size(1170, 2532);
    t.view.devicePixelRatio = 3;
    final app = await fresh();
    await t.pumpWidget(PetleeApp(services: app));
    for (var i = 0; i < 15; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Welcome back.'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Log in'), findsOneWidget);

    await t.tap(find.text('Create account'));
    for (var i = 0; i < 15; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Create your account'), findsOneWidget);
    expect(find.text('Confirm password'), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('logging in: Log in stays up until the account is loaded (no "add your pet" flash)', (t) async {
    t.view.physicalSize = const Size(1170, 2532);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final app = await fresh();
    await t.pumpWidget(PetleeApp(services: app));
    await t.pump(const Duration(milliseconds: 300));
    // signed in, its pets still on the way
    app.opening.value = true;
    await t.runAsync(() => app.signIn('new-phone@example.com'));
    app.opening.value = true;
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Welcome back.'), findsOneWidget, reason: 'still Log in while it loads');
    expect(find.byType(PetBasicsScreen), findsNothing, reason: 'not the "add your pet" screen');
    // loaded (this account has no pets): now it asks for the first pet
    app.opening.value = false;
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(PetBasicsScreen), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
  });

  test('forgot password: reset with the recovery code', () async {
    final app = await fresh();
    await app.createAccount(email: 'bo@example.com', password: 'firstpass1', name: 'Bo');
    final code = await app.newRecoveryCode();
    expect(code, matches(RegExp(r'^[A-Z2-9]{4}-[A-Z2-9]{4}-[A-Z2-9]{4}$')));
    expect(app.prefs.getKeys().any((k) => (app.prefs.get(k)?.toString() ?? '').contains(code.replaceAll('-', ''))), isFalse, reason: 'code stored only as a hash');
    await app.signOut();
    expect(await app.resetPassword(email: 'bo@example.com', code: 'AAAA-BBBB-CCCC', newPassword: 'newpass123'), contains('not right'));
    expect(await app.resetPassword(email: 'bo@example.com', code: code.toLowerCase().replaceAll('-', ' '), newPassword: 'newpass123'), isNull);
    expect(app.signedIn, isTrue);
    await app.signOut();
    expect(await app.logIn('bo@example.com', 'firstpass1'), isNotNull);
    expect(await app.logIn('bo@example.com', 'newpass123'), isNull);
    expect(await app.changePassword(current: 'wrong', newPassword: 'another12'), isNotNull);
    expect(await app.changePassword(current: 'newpass123', newPassword: 'another12'), isNull);
  });

  test('locked account without a recovery code can be removed to start again', () async {
    final app = await fresh();
    await app.createAccount(email: 'old@example.com', password: 'oldpass12');
    await app.signOut();
    expect(app.hasRecoveryCode('old@example.com'), isFalse);
    expect(await app.resetPassword(email: 'old@example.com', code: 'x', newPassword: 'newpass12'), contains('no recovery code'));
    await app.removeLockedAccount('old@example.com');
    expect(app.accountExists('old@example.com'), isFalse);
  });
}
