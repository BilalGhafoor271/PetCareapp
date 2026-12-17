import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pawpilot/core/routes.dart';
import 'package:pawpilot/core/theme/colors.dart';
import 'package:pawpilot/core/theme/theme.dart';
import 'package:pawpilot/data/app_services.dart';
import 'package:pawpilot/data/content.dart';
import 'package:pawpilot/features/community/community_routes.dart';
import 'package:pawpilot/features/community/community_store.dart';
import 'package:pawpilot/features/community/community_tab.dart';
import 'package:pawpilot/features/community/screens/breeding.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Breeding: find partners (same species, opposite sex), list your pet, message only in the app.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await AppContent.load();
  });

  Future<AppServices> demo() async {
    SharedPreferences.setMockInitialValues({});
    final app = AppServices();
    await app.init();
    await app.startDemo();
    return app;
  }

  test('matches: same species, opposite sex, same breed first', () async {
    final app = await demo();
    final s = app.community;
    final m = s.matchesFor(species: 'dog', sex: 'm', breed: 'Beagle');
    expect(m, isNotEmpty);
    expect(m.every((b) => b.species == 'dog' && b.sex == 'f' && !b.mine), isTrue);
    expect(m.first.breed, 'Beagle');
    final same = s.matchesFor(species: 'dog', sex: 'f', breed: 'German Shepherd', sameBreed: true);
    expect(same.every((b) => b.breed == 'German Shepherd' && b.sex == 'm'), isTrue);
    expect(s.matchesFor(species: 'cat', sex: 'f', breed: '').every((b) => b.species == 'cat'), isTrue);
  });

  test('list, no duplicates, edit, stop listing', () async {
    final app = await demo();
    final s = app.community;
    final pet = app.pets.active!;
    final l = s.listForBreeding(petId: pet.id, name: pet.name, species: pet.species, breed: pet.breed, sex: pet.sex, by: 'Me', avatar: pet.avatar, note: 'Hi');
    expect(s.listForBreeding(petId: pet.id, name: pet.name, species: pet.species, breed: pet.breed, sex: pet.sex, by: 'Me', avatar: pet.avatar).id, l.id);
    expect(s.matchesFor(species: pet.species, sex: pet.sex == 'f' ? 'm' : 'f', breed: pet.breed).any((b) => b.id == l.id), isFalse, reason: 'own listing never shows as a match');
    s.updateBreeding(l.id, note: ' Healthy ', traits: ['Vaccinated']);
    expect(s.myBreedListing(pet.id)!.note, 'Healthy');
    s.removeBreeding(l.id);
    expect(s.myBreedListing(pet.id), isNull);
    final other = s.breeding.firstWhere((b) => !b.mine);
    s.removeBreeding(other.id);
    expect(s.breedById(other.id), isNotNull);
  });

  test('every other listing can be browsed, not only matches', () async {
    final app = await demo();
    final s = app.community;
    final others = s.othersListings();
    final matches = s.matchesFor(species: 'dog', sex: 'm', breed: 'Beagle');
    expect(others.length, greaterThan(matches.length), reason: 'males and cats are listed too');
    expect(others.any((b) => b.sex == 'm' && b.species == 'dog'), isTrue);
    expect(others.every((b) => !b.mine), isTrue);
    s.hidden.add('breed|${others.first.id}');
    expect(s.othersListings().any((b) => b.id == others.first.id), isFalse, reason: 'hidden ones stay hidden');
  });

  test('neutered or too young pets cannot be listed', () {
    expect(CommunityStore.cannotBreed(name: 'Kongo', neutered: true), contains('neutered'));
    expect(CommunityStore.cannotBreed(name: 'Kongo', neutered: false, ageYears: .5), contains('1 year'));
    expect(CommunityStore.cannotBreed(name: 'Kongo', neutered: false, ageYears: 3), isNull);
  });

  testWidgets('Breeding tab and listing page render; contact is a message', (tester) async {
    late AppServices app;
    await tester.runAsync(() async => app = await demo());
    app.pets.active!.neutered = false;
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(AppScope(
      services: app,
      child: MaterialApp(theme: buildTheme(PPColors.light), onGenerateRoute: (s) => MaterialPageRoute(settings: s, builder: communityRoutes[s.name]!), home: const Scaffold(body: CommunityTab())),
    ));
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await settle();
    await tester.drag(find.text('Chats'), const Offset(-300, 0)); // the tab chips scroll sideways
    await settle();
    await tester.tap(find.text('Breeding'));
    await settle();
    expect(find.textContaining('near you'), findsOneWidget);
    final card = find.byType(BreedCard).first;
    await tester.ensureVisible(card);
    await tester.tap(card);
    await settle();
    expect(find.textContaining('Message '), findsOneWidget);
    expect(find.textContaining('Call'), findsNothing);
    expect(tester.takeException(), isNull);
    expect(Routes.breedDetail, isNotEmpty);
  });

  testWidgets('your own listing: a full card that says whether it is live', (tester) async {
    late AppServices app;
    await tester.runAsync(() async => app = await demo());
    final pet = app.pets.active!..neutered = false;
    final l = app.community.listForBreeding(petId: pet.id, name: pet.name, species: pet.species, breed: pet.breed, sex: pet.sex, ageYears: 3, by: 'Me', avatar: pet.avatar, note: 'Friendly and healthy', traits: ['Vaccinated']);
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(AppScope(
      services: app,
      child: MaterialApp(theme: buildTheme(PPColors.light), onGenerateRoute: (s) => MaterialPageRoute(settings: s, builder: communityRoutes[s.name]!), home: Scaffold(body: SingleChildScrollView(child: BreedSection(store: app.community)))),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(MyBreedCard), findsOneWidget);
    expect(find.text('Live for everyone'), findsOneWidget);
    expect(find.text('"Friendly and healthy"'), findsOneWidget);
    expect(find.text('Vaccinated'), findsOneWidget);
    expect(find.text('Edit'), findsOneWidget);
    l.synced = false; // no internet when it was listed
    app.community.save();
    await tester.pumpWidget(AppScope(
      services: app,
      child: MaterialApp(theme: buildTheme(PPColors.light), onGenerateRoute: (s) => MaterialPageRoute(settings: s, builder: communityRoutes[s.name]!), home: Scaffold(body: SingleChildScrollView(child: BreedSection(key: UniqueKey(), store: app.community)))),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Not online yet'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
