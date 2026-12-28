import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pawpilot/data/app_services.dart';
import 'package:pawpilot/data/cloud.dart';
import 'package:pawpilot/data/content.dart';
import 'package:pawpilot/features/community/community_store.dart';

/// Runs the real app code against our server (API_URL; needs the network):
/// one person posts a found pet with its spot, another person sees it with the
/// same coordinates, photo and avatar, and adds a sighting, the first person sees it, reunites and
/// deletes (the photo goes with the post).
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<LostPet?> waitFor(AppServices app, String id, bool Function(LostPet l) ok) async {
    for (var i = 0; i < 20; i++) {
      await app.community.refreshLost();
      final l = app.community.lostById(id);
      if (l != null && ok(l)) return l;
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    return app.community.lostById(id);
  }

  testWidgets('lost & found reports are shared through the server with their spot', (t) async {
    await AppContent.load();
    final cloud = await Cloud.start();
    expect(cloud, isNotNull, reason: 'could not connect to the server (set --dart-define=API_URL)');
    final app = AppServices(cloud: cloud);
    await app.init();

    final stamp = DateTime.now().millisecondsSinceEpoch;
    final a = 'pawpilot.lf.a.$stamp@gmail.com', b = 'pawpilot.lf.b.$stamp@gmail.com';
    const pass = 'TestPass-123!';

    // a small JPEG-looking photo
    final photoBytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, for (var i = 0; i < 2000; i++) i % 251, 0xFF, 0xD9]);
    final photo = File('${Directory.systemTemp.createTempSync('lf').path}/cat.jpg')..writeAsBytesSync(photoBytes);

    // A posts a found cat at an exact spot, with a photo
    expect(await app.createAccount(email: a, password: pass, name: 'Finder Test'), isNull);
    final post = app.community.reportLost(
      kind: 'found', name: 'Grey cat', species: 'cat', area: 'Near the park gate',
      desc: 'Friendly, blue collar', by: 'Finder', phone: '+92 300 1112223',
      photo: photo.path, avatarId: 'miso',
      lat: 31.5204, lng: 74.3587,
    );
    final saved = await waitFor(app, post.id, (l) => l.synced);
    expect(saved?.synced, isTrue, reason: 'report was not saved online');
    final key = saved!.photoKey;
    expect(key, '${cloud!.myId}/${post.id}.jpg', reason: 'the photo was not uploaded into the poster\'s folder');
    await app.signOut();

    // B sees it with the same coordinates and phone, and adds a sighting
    expect(await app.createAccount(email: b, password: pass, name: 'Owner Test'), isNull);
    final seen = await waitFor(app, post.id, (_) => true);
    expect(seen, isNotNull, reason: 'the other person cannot see the report');
    expect(seen!.mine, isFalse);
    expect(seen.lat, closeTo(31.5204, 1e-9));
    expect(seen.lng, closeTo(74.3587, 1e-9));
    expect(seen.phone, '+92 300 1112223');
    expect(seen.photoKey, key);
    expect(seen.avatarId, 'miso');
    expect(await cloud.downloadLostPhoto(key!), photoBytes, reason: 'the other person cannot see the photo');
    // B cannot upload into A's folder, or remove A's photo
    await cloud.removeLostPhoto(key);
    expect(await cloud.downloadLostPhoto(key), photoBytes, reason: 'someone else removed the photo');
    app.community.addSighting(post.id, 'That is my cat Misty!', 'Owner');
    // B cannot change or delete someone else's report
    app.community.deleteLost(post.id);
    expect(app.community.lostById(post.id), isNotNull);
    await Future<void>.delayed(const Duration(seconds: 2));
    await app.signOut();

    // A sees the sighting, marks the cat reunited, then deletes the post
    expect(await app.logIn(a, pass), isNull);
    final back = await waitFor(app, post.id, (l) => l.sightings.isNotEmpty);
    expect(back?.mine, isTrue);
    expect(back!.sightings.map((r) => r.text), contains('That is my cat Misty!'));
    app.community.markReunited(post.id);
    await Future<void>.delayed(const Duration(seconds: 2));
    app.community.lost.clear();
    expect((await waitFor(app, post.id, (l) => l.status == 'reunited'))?.status, 'reunited');
    app.community.deleteLost(post.id);
    await Future<void>.delayed(const Duration(seconds: 2));
    await app.community.refreshLost();
    expect(app.community.lostById(post.id), isNull, reason: 'report still online after delete');
    await expectLater(cloud.downloadLostPhoto(key), throwsA(anything), reason: 'the photo is still online after the post was deleted');
    expect(await app.deleteAccount(), isNull);

    expect(await app.logIn(b, pass), isNull);
    expect(await app.deleteAccount(), isNull);
  });
}
