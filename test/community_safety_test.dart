import 'package:flutter_test/flutter_test.dart';
import 'package:pawpilot/data/app_services.dart';
import 'package:pawpilot/data/content.dart';
import 'package:pawpilot/engine/symptom_engine.dart';
import 'package:pawpilot/features/community/community_store.dart';
import 'package:pawpilot/features/community/widgets/safety.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App Store / Google Play community rules: rude words are blocked, reported things are hidden,
/// blocked people disappear everywhere and can't be messaged, sample posts sit on the map.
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

  test('rude words are caught, normal pet talk is not', () {
    expect(CommunitySafety.isOffensive('you are a fucking idiot'), isTrue);
    expect(CommunitySafety.isOffensive('SHIT'), isTrue);
    expect(CommunitySafety.isOffensive('fuuuuck off'), isTrue);
    expect(CommunitySafety.isOffensive('sh1t'), isTrue, reason: 'simple letter swaps are caught too');
    expect(CommunitySafety.isOffensive('Our cocker spaniel loves Scunthorpe'), isFalse);
    expect(CommunitySafety.isOffensive('My pussy cat is a female dog, a bitch, ready for her first litter'), isFalse);
    expect(CommunitySafety.isOffensive('Small cubes of apple, no seeds.'), isFalse);
  });

  test('report hides it for me; block hides the person everywhere and stops messages', () async {
    final app = await demo();
    final s = app.community;
    final post = s.posts.firstWhere((p) => !p.mine);
    s.report(kind: 'post', ref: post.id, why: 'Rude or harmful');
    expect(s.roomPosts(post.roomId).any((p) => p.id == post.id), isFalse);

    final lost = s.openLost().firstWhere((l) => !l.mine);
    final t = s.threadFor(type: 'lost', peerId: lost.id, peerName: lost.by, about: lost.name);
    s.block(lost.by);
    expect(s.isBlocked(lost.by), isTrue);
    expect(s.openLost().any((l) => l.id == lost.id), isFalse);
    expect(s.sortedThreads.any((x) => x.id == t.id), isFalse);
    final before = t.msgs.length;
    s.send(t.id, 'hello');
    expect(t.msgs.length, before, reason: 'can\'t message someone you blocked');

    s.unblock(CommunityStore.personKey(lost.by));
    expect(s.openLost().any((l) => l.id == lost.id), isTrue);
  });

  test('blocked people and reports are saved', () async {
    final app = await demo();
    final s = app.community;
    s.block('Hira (Biscuit)');
    s.acceptRules();
    final copy = CommunityStore()..fromJson(s.toJson());
    expect(copy.isBlocked('hira'), isTrue);
    expect(copy.rulesOk, isTrue);
  });

  test('sample posts sit at their distance on the map', () async {
    final app = await demo();
    final l = app.community.openLost().firstWhere((x) => !x.mine);
    const centre = (lat: 51.5, lng: -0.12);
    final at = CommunityStore.spotOf(l, centre);
    expect(CommunityStore.kmBetween(centre.lat, centre.lng, at.lat, at.lng), closeTo(l.distKm < .15 ? .15 : l.distKm, .01));
  });
}
