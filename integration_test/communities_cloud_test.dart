import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pawpilot/core/avatar/avatar_spec.dart';
import 'package:pawpilot/data/app_services.dart';
import 'package:pawpilot/data/cloud.dart';
import 'package:pawpilot/data/content.dart';
import 'package:pawpilot/features/admin/admin_api.dart';
import 'package:pawpilot/features/chat/chat_hub.dart';

/// Runs the real app code against our server (API_URL; needs the network), with three
/// throwaway accounts (deleted at the end):
///   A creates a community and an invite link, and lists a pet for breeding;
///   B asks to join with the link, sees A's listing and messages A directly;
///   A approves B, invites C and makes B an admin;
///   C accepts, can't post in Announcements and can't remove anyone;
///   B (admin) can't remove the owner, mutes C (C can't send), then removes and blocks C;
///   C can't come back with the link.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('communities, groups, admins, direct messages and breeding work online', (t) async {
    await AppContent.load();
    final cloud = await Cloud.start();
    expect(cloud, isNotNull, reason: 'could not connect to the server (set --dart-define=API_URL)');
    final app = AppServices(cloud: cloud);
    await app.init();
    final hub = app.chats;

    final stamp = DateTime.now().millisecondsSinceEpoch;
    final a = 'pawpilot.cm.a.$stamp@gmail.com', b = 'pawpilot.cm.b.$stamp@gmail.com', c = 'pawpilot.cm.c.$stamp@gmail.com';
    const pass = 'TestPass-123!';
    final made = <String>[];
    final fails = throwsA(isA<ChatError>());

    Future<void> as(String email) async {
      if (cloud!.myId != null) await app.signOut();
      expect(await app.logIn(email, pass), isNull, reason: 'could not log in as $email');
      await app.saveChatProfile();
      await hub.refresh();
    }

    Future<String> create(String email, String name) async {
      if (cloud!.myId != null) await app.signOut();
      expect(await app.createAccount(email: email, password: pass, name: name), isNull);
      made.add(email);
      await app.saveChatProfile();
      await hub.refresh();
      return hub.myId!;
    }

    try {
      // ---- A: community, invite link, breeding listing
      final aId = await create(a, 'Owner $stamp');
      final aName = 'ma${stamp % 1000000000}';
      expect(await ChatHub.usernameFree(cloud!.client, aName), isTrue);
      await hub.setUsername(aName);
      expect(await ChatHub.usernameFree(cloud.client, aName), isFalse);
      // log in with the username too (the email only comes back with the right password)
      expect((await cloud.emailForUsername('@$aName', pass)).$1, a);
      expect(await cloud.emailForUsername(aName, 'wrong-pass'), (null, Cloud.wrongPassword), reason: 'says the password is wrong');
      expect(await cloud.emailForUsername('nobody${stamp % 100000}', pass), (null, Cloud.noUsername), reason: 'says there is no such username');
      await app.signOut();
      expect(await app.logIn(aName, pass), isNull, reason: 'log in with the username');
      expect(cloud.myId, aId);
      await hub.refresh();
      // the rules: asked once per account, remembered online across logins
      expect(hub.rulesAgreed, isFalse, reason: 'a new account has not agreed yet');
      await hub.agreeRules();
      await app.signOut();
      expect(await app.logIn(a, pass), isNull);
      await hub.refresh();
      expect(hub.rulesAgreed, isTrue, reason: 'still agreed after logging in again');
      final id = await hub.createCommunity(name: 'Test walkers $stamp', description: 'Morning walks', avatarId: 'milo');
      final com = hub.community(id)!;
      expect(com.isOwner, isTrue);
      expect(com.needsApproval, isTrue);
      final mine = hub.chatsOf(id);
      expect(mine.where((x) => x.isAnnounce).length, 1, reason: 'no Announcements');
      expect(mine.where((x) => x.kind == 'group').length, 1, reason: 'no General group');
      final announce = mine.firstWhere((x) => x.isAnnounce).id;
      final general = mine.firstWhere((x) => x.kind == 'group').id;
      final token = await hub.inviteLink(id);
      expect(token, matches(RegExp(r'^[a-z0-9]{20}$')));
      expect(ChatHub.tokenIn(ChatHub.linkFor(token!)), token);
      await hub.send(announce, text: 'Welcome everyone');

      final listing = app.community.listForBreeding(petId: 'pet_$stamp', name: 'Rex', species: 'dog', breed: 'Beagle', sex: 'm', ageYears: 3, by: 'Owner', avatar: AvatarSpec.forSpecies('dog'), avatarId: 'biscuit', note: 'Calm', traits: ['Vaccinated']);
      for (var i = 0; i < 20 && !listing.synced; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
      expect(listing.synced, isTrue, reason: 'breeding listing was not saved online');

      // ---- B: asks to join with the link, sees the listing, messages A
      final bId = await create(b, 'Member $stamp');
      final pv = await hub.preview(token: token);
      expect(pv?.name, 'Test walkers $stamp');
      expect(pv?.status, 'none');
      expect(await hub.join(token: token, note: 'I walk on Street 4'), 'requested');
      expect(hub.community(id), isNull, reason: 'joined without approval');
      await expectLater(hub.send(general, text: 'sneaking in'), fails);

      await app.community.refreshBreeding();
      final seen = app.community.breeding.where((x) => x.petId == 'pet_$stamp').firstOrNull;
      expect(seen, isNotNull, reason: 'B cannot see A\'s breeding listing');
      expect(seen!.mine, isFalse);
      expect(seen.userId, aId);
      expect(seen.avatarId, 'biscuit');
      final dm = await hub.directChat(aId);
      await hub.send(dm, text: 'Hi! Is Rex available?');

      // usernames are unique: B can't take A's, and finds A by it
      await expectLater(hub.setUsername(aName), fails);
      final bName = 'mb${stamp % 1000000000}';
      await hub.setUsername(bName);
      expect(hub.myUsername, bName);
      await expectLater(hub.setUsername('x$bName'), fails, reason: 'a username is chosen once');
      expect(hub.isAdmin, isFalse);
      await expectLater(hub.adminReports(), fails, reason: 'only the Petlee team sees reports');
      // the admin portal refuses everyone who isn't on the team
      final admin = AdminApi(hub);
      await expectLater(admin.stats(), fails, reason: 'only admins see the numbers');
      await expectLater(admin.people(''), fails, reason: 'only admins find people');
      await expectLater(admin.addAdmin(b), fails, reason: 'nobody makes themself an admin');
      await expectLater(admin.log(), fails, reason: 'only admins read the activity log');
      expect(hub.adminRole, isNull);
      expect(hub.suspended, isFalse);
      expect((await hub.findPeople('@$aName')).map((p) => p.id), contains(aId));
      expect((await hub.findPeople('@$aName')).first.username, aName);

      // reports go in; nobody can read them back
      await hub.report(kind: 'user', ref: aId, reason: 'Testing', note: 'integration test', userId: aId);
      await expectLater(cloud.client.from('reports').select(), throwsA(anything), reason: 'reports must not be readable');

      // B blocks A: the direct chat stops both ways, A disappears from B's search
      await hub.blockUser(aId);
      expect(hub.isBlocked(aId), isTrue);
      await expectLater(hub.send(dm, text: 'blocked?'), fails);
      await expectLater(hub.directChat(aId), fails);
      expect((await hub.findPeople('@$aName')).map((p) => p.id), isNot(contains(aId)));
      expect((await hub.blockedPeople()).map((p) => p.id), contains(aId));
      await hub.unblockUser(aId);
      await hub.send(dm, text: 'Unblocked again');

      // ---- A: approves B, sees the message, invites C (made first), makes B admin
      final cId = await create(c, 'Third $stamp');
      await as(a);
      final waiting = await hub.waiting(id);
      final req = waiting.where((p) => p.id == bId && p.what == 'request').firstOrNull;
      expect(req, isNotNull, reason: 'A does not see B\'s request');
      expect(req!.note, 'I walk on Street 4');
      await hub.answerRequest(id, bId, true);
      expect((await hub.people(id)).map((p) => p.id), containsAll([aId, bId]));
      final dmRow = hub.chat(dm);
      expect(dmRow?.isDm, isTrue);
      expect(dmRow?.peerId, bId);
      expect(dmRow!.unread, greaterThan(0), reason: 'A has no unread message from B');
      final found = await hub.findPeople('Third $stamp');
      expect(found.map((p) => p.id), contains(cId), reason: 'A cannot find C by name');
      expect(await hub.invite(id, [cId]), 1);
      await hub.setAdmin(id, bId, true);

      // ---- C: accepts the invite; members can't post announcements or remove anyone
      await as(c);
      expect(hub.invites.map((i) => i.communityId), contains(id));
      await hub.answerInvite(id, true);
      expect(hub.community(id)?.role, 'member');
      await expectLater(hub.send(announce, text: 'not allowed'), fails);
      await expectLater(hub.removeMember(id, bId), fails);
      await expectLater(hub.setAdmin(id, cId, true), fails);
      await hub.send(general, text: 'Hello from C');

      // ---- B (admin): can't remove the owner, mutes C
      await as(b);
      expect(hub.community(id)?.role, 'admin');
      await expectLater(hub.removeMember(id, aId), fails);
      await expectLater(hub.setAdmin(id, cId, true), fails, reason: 'only the owner makes admins');
      await hub.mute(id, cId, 24);

      // ---- C: muted, can't send
      await as(c);
      await expectLater(hub.send(general, text: 'muted?'), fails);

      // ---- B: removes and blocks C
      await as(b);
      await hub.removeMember(id, cId, block: true);
      expect((await hub.waiting(id)).where((p) => p.id == cId && p.what == 'banned'), isNotEmpty);

      // ---- C: out, and the link doesn't let them back
      await as(c);
      expect(hub.community(id), isNull);
      expect((await hub.preview(token: token))?.status, 'banned');
      await expectLater(hub.join(token: token), fails);

      // ---- A: deletes the community and the listing
      await as(a);
      await hub.deleteCommunity(id);
      expect(hub.community(id), isNull);
      app.community.removeBreeding(listing.id);
      await Future<void>.delayed(const Duration(seconds: 2));
    } finally {
      for (final e in made.reversed) {
        if (cloud!.myId != null) await app.signOut();
        if (await app.logIn(e, pass) == null) {
          expect(await app.deleteAccount(), isNull, reason: 'could not delete $e');
        }
      }
    }
  });
}
