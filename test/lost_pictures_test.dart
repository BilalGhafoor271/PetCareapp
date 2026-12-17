import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pawpilot/core/avatar/avatar_catalog.dart';
import 'package:pawpilot/features/community/community_store.dart';
import 'package:pawpilot/features/community/lost_pictures.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Lost & found shows the same picture everywhere: the photo added to the report, else the avatar
/// saved with it (a lost pet's own avatar from its home page), else one of its kind.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final folder = Directory('supabase/avatars');
  final stickers = [
    for (final e in jsonDecode(File('${folder.path}/manifest.json').readAsStringSync()) as List) PetSticker.fromJson((e as Map).cast<String, dynamic>())!,
  ];

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await StickerLibrary.instance.init(await SharedPreferences.getInstance(), folder: folder, list: stickers);
  });

  LostPet report({String kind = 'lost', String species = 'dog', String? photo, String? photoKey, String? avatarId}) =>
      LostPet(id: 'r1', kind: kind, name: 'Gogu', species: species, area: 'Park', when: DateTime(2026, 12, 16), photo: photo, photoKey: photoKey, avatarId: avatarId);

  test('a photo added to the report comes first', () {
    final dir = Directory.systemTemp.createTempSync('lost');
    final f = File('${dir.path}/gogu.jpg')..writeAsBytesSync(List.filled(200, 1));
    expect(lostPicture(report(photo: f.path, avatarId: 'milo')), f.path);
    dir.deleteSync(recursive: true);
  });

  test('no photo: the avatar saved with the report (the pet\'s own, from its home page)', () {
    expect(lostPicture(report(avatarId: 'milo')), 'sticker:milo');
    expect(lostPicture(report(kind: 'found', species: 'cat', avatarId: 'miso')), 'sticker:miso');
  });

  test('an online photo not downloaded yet shows the avatar meanwhile', () {
    expect(lostPicture(report(photoKey: 'u/r1.jpg', avatarId: 'milo')), 'sticker:milo');
  });

  test('no photo and no avatar saved: the own pet\'s avatar, else one of its kind', () {
    expect(lostPicture(report(), ownPhoto: 'sticker:golden'), 'sticker:golden');
    final cat = lostPicture(report(kind: 'found', species: 'cat'));
    expect(cat, startsWith('sticker:'));
    expect(stickerById(stickerIdOf(cat)!)!.species, 'cat');
    expect(lostPicture(report(avatarId: 'gone')), startsWith('sticker:')); // a removed avatar: one of its kind
  });

  test('the photo key and avatar are kept on the phone', () {
    final l = LostPet.fromJson(report(photoKey: 'u/r1.jpg', avatarId: 'milo').toJson());
    expect(l.photoKey, 'u/r1.jpg');
    expect(l.avatarId, 'milo');
  });
}
