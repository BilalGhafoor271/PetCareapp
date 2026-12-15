import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pawpilot/app.dart';
import 'package:pawpilot/core/avatar/avatar_catalog.dart';
import 'package:pawpilot/core/avatar/companion_preview.dart';
import 'package:pawpilot/core/avatar/sticker_rig.dart';
import 'package:pawpilot/core/routes.dart';
import 'package:pawpilot/core/widgets/widgets.dart';
import 'package:pawpilot/data/app_services.dart';
import 'package:pawpilot/data/content.dart';
import 'package:pawpilot/engine/symptom_engine.dart';
import 'package:pawpilot/data/pets_store.dart';
import 'package:pawpilot/features/account/screens/companion_screen.dart';
import 'package:pawpilot/features/account/screens/reveal_screen.dart';
import 'package:pawpilot/features/account/screens/studio_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The walking companion: off until it is turned on (no pet roams the app), then the chosen one
/// walks around; picking one in Settings > Walking companion turns it on.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final folder = Directory('supabase/avatars');
  final stickers = [
    for (final e in jsonDecode(File('${folder.path}/manifest.json').readAsStringSync()) as List) PetSticker.fromJson((e as Map).cast<String, dynamic>())!,
  ];
  Future<void> useFolder() async => StickerLibrary.instance.init(await SharedPreferences.getInstance(), folder: folder, list: stickers);

  setUpAll(() async {
    final content = await AppContent.load();
    await SymptomEngine.load(content.raw);
  });

  test('which companion walks', () async {
    SharedPreferences.setMockInitialValues({});
    await useFolder();
    expect(companions().map((s) => s.id), containsAll(['milo', 'biscuit', 'golden', 'husky', 'miso', 'luna']));
    expect(companions().every((s) => s.rig != null), isTrue);
    expect(companions('cat').take(2).map((s) => s.species), ['cat', 'cat'], reason: 'a cat gets a cat first');
    expect(companionFor('', photoPath: 'sticker:husky')?.id, 'husky');
    expect(companionFor('', photoPath: 'sticker:luna', species: 'cat')?.id, 'luna');
    expect(companionFor('', photoPath: 'sticker:smokey', species: 'cat')?.species, 'cat', reason: 'a cat avatar without one');
    // the chosen one
    expect(companionFor('biscuit', photoPath: 'sticker:milo')?.id, 'biscuit');
    // none chosen: the pet's own avatar's companion
    expect(companionFor('', photoPath: 'sticker:biscuit')?.id, 'biscuit');
    expect(companionFor('', photoPath: 'sticker:milo')?.id, 'milo');
    expect(companionFor('', photoPath: 'sticker:walker')?.id, 'milo', reason: 'the old Walking Beagle avatar');
    // a removed choice, or an avatar without one: the first of the species, else any
    expect(companionFor('gone', photoPath: 'sticker:pug')?.species, 'dog');
    expect(companionFor('', photoPath: 'sticker:thumper', species: 'rabbit')?.rig, isNotNull);
  });

  testWidgets('off at first; turned on and picked in Settings, it walks around the app', (t) async {
    t.view.physicalSize = const Size(1170, 2532);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    final app = AppServices();
    await t.runAsync(() async {
      await app.init();
      await useFolder();
      await app.startDemo();
      // the pieces, as if downloaded (read here, where real file reading works)
      for (final id in ['milo', 'biscuit']) {
        expect(await RigArt.load(stickerById(id)!), isNotNull);
      }
    });
    final roaming = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is RigPainter && w.size == const Size(64, 64));
    Future<void> wait([int k = 20]) async {
      for (var i = 0; i < k; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    await t.pumpWidget(PetleeApp(services: app));
    await wait();
    expect(app.account.companion, isFalse);
    expect(roaming, findsNothing, reason: 'no pet roams until the companion is turned on');

    // Settings > Walking companion
    final nav = t.state<NavigatorState>(find.byType(Navigator).first);
    nav.pushNamed(Routes.companion);
    await wait();
    expect(find.byType(CompanionScreen), findsOneWidget);
    expect(find.text('Off'), findsOneWidget);
    expect(find.byType(CompanionPreview), findsNWidgets(1 + companions().length), reason: 'the big one and a tile each');

    // the switch turns it on: Milo's own (the Beagle pup's companion)
    await t.tap(find.byType(PPSwitch));
    await wait();
    expect(app.account.companion, isTrue);
    expect(companionFor(app.account.companionId, photoPath: app.pets.active!.photoPath)?.id, 'milo');

    // picking another one
    await t.tap(find.bySemanticsLabel(RegExp(r'^Beagle companion')));
    await wait();
    expect(app.account.companionId, 'biscuit');
    expect(app.account.companion, isTrue);

    // back in the app it walks around
    nav.pop();
    await wait(40);
    expect(roaming, findsOneWidget);
    final painter = t.widget<CustomPaint>(roaming).painter! as RigPainter;
    expect(painter.rig.atlas, 'biscuit_rig3.webp');

    // turned off again: gone
    app.account.set((a) => a.companion = false);
    await wait();
    expect(roaming, findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('setting up after sign-up: avatar → walking companion → profile ready', (t) async {
    t.view.physicalSize = const Size(1170, 2532);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    final app = AppServices();
    await t.runAsync(() async {
      await app.init();
      await useFolder();
      await app.signIn('new@example.com', name: 'Nadia');
      for (final id in ['milo', 'biscuit']) {
        await RigArt.load(stickerById(id)!);
      }
    });
    app.pets.add(Pet(id: 'p1', name: 'Biscuit', species: 'dog', photoPath: 'sticker:biscuit'));
    await t.pumpWidget(PetleeApp(services: app));
    Future<void> wait([int k = 20]) async {
      for (var i = 0; i < k; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    await wait(10);
    final nav = t.state<NavigatorState>(find.byType(Navigator).first);
    nav.pushNamed(Routes.studio, arguments: const StudioFlow('p1'));
    await wait();
    await t.ensureVisible(find.text('Save avatar'));
    await t.tap(find.text('Save avatar'));
    await wait();
    // the companion step, off until turned on
    expect(find.byType(CompanionScreen), findsOneWidget);
    expect(find.text('Skip for now'), findsOneWidget);
    expect(app.account.companion, isFalse);
    await t.tap(find.byType(PPSwitch));
    await wait(5);
    expect(app.account.companion, isTrue);
    expect(find.text('Continue'), findsOneWidget);
    expect(companionFor(app.account.companionId, photoPath: 'sticker:biscuit')?.id, 'biscuit', reason: "its avatar's companion");
    await t.ensureVisible(find.text('Continue'));
    await t.tap(find.text('Continue'));
    await wait();
    expect(find.byType(RevealScreen), findsOneWidget);
    expect(find.text('Walking companion'), findsNothing, reason: 'not on the reveal');
    await t.pump(const Duration(seconds: 2));
  });
}
