import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pawpilot/core/routes.dart';
import 'package:pawpilot/core/theme/colors.dart';
import 'package:pawpilot/core/theme/theme.dart';
import 'package:pawpilot/data/app_services.dart';
import 'package:pawpilot/data/content.dart';
import 'package:pawpilot/engine/symptom_engine.dart';
import 'package:pawpilot/features/account/account_local.dart';
import 'package:pawpilot/features/account/screens/sign_up_screen.dart';
import 'package:pawpilot/features/ai/ai_routes.dart';
import 'package:pawpilot/features/community/community_tab.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The app never pretends: no automatic replies, no fake invites, sample data is labelled,
/// and screens fit the user's pet and country.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final content = await AppContent.load();
    await SymptomEngine.load(content.raw);
  });

  Future<AppServices> demo() async {
    SharedPreferences.setMockInitialValues({});
    final app = AppServices();
    await app.init();
    await app.startDemo();
    return app;
  }

  test('messages and posts get no made-up replies', () async {
    final app = await demo();
    final s = app.community;
    final t = s.threadFor(type: 'adopt', peerId: s.adopt.first.id, peerName: 'Shelter', about: 'Pumpkin');
    final before = t.msgs.length;
    s.send(t.id, 'Hello');
    final p = s.addPost(roomId: s.rooms.first.id, text: 'Hi all', by: 'Me', petName: 'Milo', avatar: app.pets.active!.avatar);
    await Future<void>.delayed(const Duration(seconds: 7));
    expect(t.msgs.length, before + 1);
    expect(t.msgs.last.mine, isTrue);
    expect(p.replies, isEmpty);
  });

  test('family helpers: no invites; check-ins record who logged', () async {
    final app = await demo();
    final local = AccountLocal.of(app);
    final m = local.addHelper('Zara Khan', 'carer');
    expect(m.status, 'active');
    expect(m.email, isEmpty);
    expect(app.account.helpers, contains('Zara'));
    app.account.loggedBy = 'Zara';
    expect(app.account.logger, 'Zara');
    local.removeMember(m.id);
    expect(app.account.helpers, isNot(contains('Zara')));
    expect(app.account.logger, app.account.firstName);
  });

  test('country guess is a supported region', () {
    expect(AppContent.instance.regions.map((r) => r.code), contains(guessRegion()));
  });

  testWidgets('Community says it is sample data', (t) async {
    late AppServices app;
    await t.runAsync(() async => app = await demo());
    await t.pumpWidget(AppScope(services: app, child: MaterialApp(theme: buildTheme(PPColors.light), home: const Scaffold(body: CommunityTab()))));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('Sample community'), findsOneWidget);
  });

  testWidgets('Body map for a cat shows body-area buttons, not a dog', (t) async {
    late AppServices app;
    await t.runAsync(() async => app = await demo());
    final cat = app.pets.pets.firstWhere((p) => p.species == 'cat');
    app.pets.select(cat.id);
    await t.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(AppScope(services: app, child: MaterialApp(theme: buildTheme(PPColors.light), initialRoute: Routes.bodyMap, routes: aiRoutes)));
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Ears'), findsOneWidget);
    expect(find.textContaining('Tap where ${cat.name}'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
