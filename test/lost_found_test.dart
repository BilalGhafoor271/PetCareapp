import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pawpilot/core/routes.dart';
import 'package:pawpilot/core/theme/colors.dart';
import 'package:pawpilot/core/theme/theme.dart';
import 'package:pawpilot/features/community/community_routes.dart';
import 'package:pawpilot/features/community/screens/tag.dart';
import 'package:pawpilot/data/app_services.dart';
import 'package:pawpilot/data/content.dart';
import 'package:pawpilot/engine/symptom_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Lost & found: post, no duplicates, edit, reunite, delete. Everything stays on this phone.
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

  test('lost post: no duplicates, edit, reunite clears the tag', () async {
    final app = await demo();
    final store = app.community;
    final pet = app.pets.active!;
    final before = store.lost.length;

    final l = store.reportLost(kind: 'lost', name: pet.name, species: pet.species, area: 'Oak park', desc: '', by: 'Me', phone: '123', petId: pet.id);
    expect(store.lost.length, before + 1);
    expect(store.tagFor(pet.id).lost, isTrue);
    expect(store.openLost().first.id, l.id, reason: 'own lost post is listed first');

    final again = store.reportLost(kind: 'lost', name: pet.name, species: pet.species, area: 'Elsewhere', desc: '', by: 'Me', phone: '', petId: pet.id);
    expect(again.id, l.id);
    expect(store.lost.length, before + 1);

    store.updateLost(l.id, area: ' Maple Street ', desc: 'Red collar');
    expect(store.lostById(l.id)!.area, 'Maple Street');
    expect(store.lostById(l.id)!.desc, 'Red collar');

    await Future<void>.delayed(const Duration(seconds: 9));
    expect(store.lostById(l.id)!.sightings, isEmpty, reason: 'no made-up sightings');

    store.markReunited(l.id);
    expect(store.lostById(l.id)!.open, isFalse);
    expect(store.tagFor(pet.id).lost, isFalse);
    expect(store.openLost().any((x) => x.id == l.id), isFalse);
  });

  test('found post can be deleted; other people\'s posts cannot', () async {
    final app = await demo();
    final store = app.community;
    final l = store.reportLost(kind: 'found', name: 'Unknown cat', species: 'cat', area: 'Bus stop', desc: '', by: 'Me', phone: '');
    store.deleteLost(l.id);
    expect(store.lostById(l.id), isNull);

    final other = store.lost.firstWhere((x) => !x.mine);
    store.deleteLost(other.id);
    store.updateLost(other.id, area: 'x', desc: 'x');
    expect(store.lostById(other.id), isNotNull);
    expect(store.lostById(other.id)!.area, isNot('x'));
  });

  testWidgets('someone else\'s post: Call when they gave a phone, otherwise Share; no fake chat', (tester) async {
    late AppServices app;
    await tester.runAsync(() async => app = await demo());
    final other = app.community.openLost().firstWhere((x) => !x.mine && x.isLost);
    Future<void> open() async {
      await tester.pumpWidget(AppScope(
        services: app,
        child: MaterialApp(
          key: UniqueKey(),
          theme: buildTheme(PPColors.light),
          onGenerateRoute: (s) => MaterialPageRoute(settings: s, builder: communityRoutes[s.name]!),
          initialRoute: Routes.lostDetail,
          onGenerateInitialRoutes: (_) => [MaterialPageRoute(settings: RouteSettings(name: Routes.lostDetail, arguments: other.id), builder: communityRoutes[Routes.lostDetail]!)],
        ),
      ));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final first = other.by.split(' ').first;
    other.phone = '';
    await open();
    expect(find.text('Call $first', skipOffstage: false), findsNothing);
    expect(find.text('Message $first', skipOffstage: false), findsNothing);
    expect(find.text('Share', skipOffstage: false), findsOneWidget);
    expect(find.text('Open in Google Maps', skipOffstage: false), findsOneWidget);

    other.phone = '+92 300 1234567';
    await open();
    expect(find.text('Call $first', skipOffstage: false), findsOneWidget);
  });

  testWidgets('QR tag finder view: message only, no call or phone', (tester) async {
    late AppServices app;
    await tester.runAsync(() async => app = await demo());
    final pet = app.pets.active!;
    await tester.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(AppScope(
      services: app,
      child: MaterialApp(
        theme: buildTheme(PPColors.light),
        onGenerateRoute: (s) => MaterialPageRoute(settings: s, builder: communityRoutes[s.name]!),
        onGenerateInitialRoutes: (_) => [MaterialPageRoute(settings: RouteSettings(name: Routes.tagFinder, arguments: pet.id), builder: communityRoutes[Routes.tagFinder]!)],
      ),
    ));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.textContaining('Call'), findsNothing);
    expect(find.textContaining('Text '), findsNothing);
    expect(find.textContaining('Message'), findsWidgets);
    expect(tagPayload(pet, app.account, app.community.tagFor(pet.id)), isNot(contains('Phone')));
  });
}
