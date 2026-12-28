import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pawpilot/core/avatar/avatar_catalog.dart';
import 'package:pawpilot/core/avatar/sticker_rig.dart';
import 'package:pawpilot/core/avatar/sticker_shape.dart';
import 'package:pawpilot/data/app_services.dart';
import 'package:pawpilot/data/cloud.dart';
import 'package:pawpilot/data/content.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Runs the real app code against our server (API_URL; needs the network): a fresh install
/// downloads the avatar list and every picture, keeps them on the phone, and a pet's avatar can
/// be read and drawn from the downloaded file; a walking companion's pieces download and read.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('avatars are downloaded from the server after install', (t) async {
    SharedPreferences.setMockInitialValues({}); // as just installed
    await AppContent.load();
    final cloud = await Cloud.start();
    expect(cloud, isNotNull, reason: 'could not connect to the server (set --dart-define=API_URL)');

    final rows = await cloud!.fetchAvatars();
    expect(rows.length, greaterThanOrEqualTo(38), reason: 'the list in the avatars table');
    expect(rows.where((r) => r['id'] == 'bella'), isEmpty, reason: 'the Black Lab was removed');

    final app = AppServices(cloud: cloud);
    await app.init();
    final lib = StickerLibrary.instance;
    for (var i = 0; i < 240 && (lib.busy || lib.all.isEmpty); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    expect(lib.problem, isNull);
    expect(lib.all.length, rows.length);
    expect(lib.all.where((s) => s.species == 'dog').length, greaterThanOrEqualTo(17));
    expect(lib.all.where((s) => s.species == 'cat').length, greaterThanOrEqualTo(15));
    for (final s in lib.all) {
      final f = lib.fileFor(s.id);
      expect(f, isNotNull, reason: '${s.id} was not downloaded');
      expect(File(f!.path).lengthSync(), greaterThan(1000), reason: s.file);
    }
    // walking companions: their pieces come down when one is shown, and can be read
    final beagle = stickerById('biscuit');
    expect(beagle?.rig, isNotNull, reason: "the Beagle has a walking companion");
    expect(stickerById('walker'), isNull, reason: 'the Walking Beagle avatar became the Beagle pup\'s companion');
    expect(companions().map((s) => s.id), containsAll(['milo', 'biscuit']));
    expect(await RigArt.load(beagle!), isNotNull, reason: 'its pieces download and can be read');
    expect(lib.rigFileFor('biscuit'), isNotNull);
    for (final id in ['husky', 'tortie', 'golden']) {
      final shape = await StickerShape.load(id);
      expect(shape?.leftBetween(0, 1), isNotNull, reason: '$id could not be read');
    }

    // an older pet saved with the removed Black Lab gets the Golden Retriever
    expect(upgradeStickerPath('asset:assets/avatars/bella.webp'), 'sticker:golden');
    expect(stickerById('golden'), isNotNull);
  });
}
