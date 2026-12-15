import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pawpilot/app.dart';
import 'package:pawpilot/core/avatar/avatar_catalog.dart';
import 'package:pawpilot/core/avatar/sticker_shape.dart';
import 'package:pawpilot/data/app_services.dart';
import 'package:pawpilot/data/content.dart';
import 'package:pawpilot/engine/symptom_engine.dart';
import 'package:pawpilot/features/home/home_scene.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The Home card's speech bubble and wellness chip never cover the pet: every avatar (the pictures
/// in supabase/avatars, which the app downloads), on a small, a normal and a big phone, with normal
/// and large text, and with a long streak.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final folder = Directory('supabase/avatars');
  final stickers = [
    for (final e in jsonDecode(File('${folder.path}/manifest.json').readAsStringSync()) as List) PetSticker.fromJson((e as Map).cast<String, dynamic>())!,
  ];
  // the avatars as if downloaded: read from the folder
  Future<void> useFolder() async => StickerLibrary.instance.init(await SharedPreferences.getInstance(), folder: folder, list: stickers);

  setUpAll(() async {
    final content = await AppContent.load();
    await SymptomEngine.load(content.raw);
  });

  // the sticker's visible pixels, 128 x 128, true where the pet is
  Future<List<List<bool>>> pixels(File file) async {
    const n = 128;
    final bytes = await file.readAsBytes();
    final img = (await (await ui.instantiateImageCodec(bytes, targetWidth: n, targetHeight: n)).getNextFrame()).image;
    final px = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List();
    return [for (var y = 0; y < n; y++) [for (var x = 0; x < n; x++) px[(y * n + x) * 4 + 3] > 40]];
  }

  test('every avatar in the list has its picture', () {
    expect(stickers.length, greaterThanOrEqualTo(18));
    expect(stickers.map((s) => s.id).toSet().length, stickers.length, reason: 'ids are unique');
    expect(stickers.where((s) => s.id == 'bella'), isEmpty, reason: 'the Black Lab was removed');
    for (final s in stickers) {
      expect(File('${folder.path}/${s.file}').existsSync(), isTrue, reason: s.file);
    }
  });

  for (final s in stickers) {
    testWidgets('bubble and chip stay off ${s.id}', (t) async {
      late List<List<bool>> on;
      await t.runAsync(() async {
        SharedPreferences.setMockInitialValues({});
        await useFolder();
        on = await pixels(File('${folder.path}/${s.file}'));
        await StickerShape.load(s.id);
      });
      expect(StickerShape.of(s.id), isNotNull);
      for (final (w, text) in const [(320.0, 1.0), (390.0, 1.0), (430.0, 1.0), (390.0, 1.4)]) {
        t.view.physicalSize = Size(w * 3, 2532);
        t.view.devicePixelRatio = 3;
        t.platformDispatcher.textScaleFactorTestValue = text;
        SharedPreferences.setMockInitialValues({});
        final app = AppServices();
        await t.runAsync(() async {
          await app.init();
          await useFolder();
          await app.startDemo();
        });
        final pet = app.pets.active!..photoPath = s.path;
        app.pets.update(pet);
        await t.pumpWidget(PetleeApp(services: app));
        await t.pump(const Duration(seconds: 2));

        final box = t.getRect(find.byType(LivelyPet)); // the sticker's square, before any trick moves it
        bool hitsPet(Rect r) {
          final n = on.length;
          for (var y = 0; y < n; y++) {
            for (var x = 0; x < n; x++) {
              if (!on[y][x]) continue;
              final p = Offset(box.left + (x + .5) / n * box.width, box.top + (y + .5) / n * box.height);
              if (r.deflate(1).contains(p)) return true;
            }
          }
          return false;
        }

        final bubble = t.getRect(find.byKey(const Key('home-bubble')));
        final chip = t.getRect(find.byKey(const Key('home-chip')));
        expect(hitsPet(bubble), isFalse, reason: 'bubble covers ${s.id} at $w pt, text x$text ($bubble, pet box $box)');
        expect(hitsPet(chip), isFalse, reason: 'chip covers ${s.id} at $w pt, text x$text ($chip, pet box $box)');
        expect(bubble.overlaps(chip), isFalse, reason: 'bubble and chip touch at $w pt, text x$text');
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      }
      t.view.reset();
      t.platformDispatcher.clearTextScaleFactorTestValue();
    });
  }
}
