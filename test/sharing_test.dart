import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pawpilot/data/content.dart';
import 'package:pawpilot/data/pets_store.dart';
import 'package:pawpilot/data/sharing.dart';
import 'package:pawpilot/features/health/health_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The database side of sharing, with the same rules as the migration (who can read what).
class FakeServer {
  final invites = <Map<String, dynamic>>[];
  final pets = <String, Map<String, dynamic>>{}; // owner/pet -> row
  final actions = <Map<String, dynamic>>[];
  final names = <String, String>{};
  var _n = 0;

  bool canCare(String uid, String owner, String pet) =>
      invites.any((i) => i['owner_id'] == owner && i['carer_id'] == uid && i['status'] == 'accepted' && (i['pet_ids'] == null || (i['pet_ids'] as List).contains(pet)));

  Map<String, dynamic> json(Map<String, dynamic> i) => {
    ...i,
    'owner_name': names[i['owner_id']],
    'carer_name': i['carer_id'] == null ? null : names[i['carer_id']],
  };
}

class FakeApi implements SharingApi {
  FakeApi(this.s, this.uid, this.email, String name) {
    s.names[uid] = name;
  }
  final FakeServer s;
  final String uid, email;

  @override
  String? get myId => uid;

  @override
  Future<Map<String, dynamic>> myShares() async => {
    'given': [for (final i in s.invites) if (i['owner_id'] == uid && i['status'] != 'removed' && i['status'] != 'declined') s.json(i)],
    'received': [
      for (final i in s.invites)
        if (i['owner_id'] != uid && ((i['status'] == 'accepted' && i['carer_id'] == uid) || (i['status'] == 'pending' && i['email'] == email))) s.json(i),
    ],
  };

  @override
  Future<Share> invite(String email, List<String>? petIds) async {
    if (email == this.email) throw SharingError('That’s your own email');
    final i = {'id': 'i${s._n++}', 'owner_id': uid, 'email': email.toLowerCase(), 'carer_id': null, 'pet_ids': petIds, 'status': 'pending', 'created_at': DateTime.now().toIso8601String()};
    s.invites.add(i);
    return Share.fromJson(s.json(i));
  }

  @override
  Future<void> answer(String id, bool accept) async {
    final i = s.invites.firstWhere((i) => i['id'] == id && i['email'] == email && i['status'] == 'pending');
    i['status'] = accept ? 'accepted' : 'declined';
    if (accept) i['carer_id'] = uid;
  }

  @override
  Future<void> remove(String id) async {
    final i = s.invites.firstWhere((i) => i['id'] == id && (i['owner_id'] == uid || i['carer_id'] == uid));
    i['status'] = 'removed';
  }

  @override
  Future<Share> changePets(String id, List<String>? petIds) async {
    final i = s.invites.firstWhere((i) => i['id'] == id && i['owner_id'] == uid);
    i['pet_ids'] = petIds;
    return Share.fromJson(s.json(i));
  }

  @override
  Future<List<Map<String, dynamic>>> sharedPets() async => [
    for (final r in s.pets.values)
      if (r['owner_id'] != uid && s.canCare(uid, r['owner_id'], r['pet_id'])) jsonDecode(jsonEncode(r)) as Map<String, dynamic>,
  ];

  @override
  Future<void> publish(List<Map<String, dynamic>> rows) async {
    for (final r in rows) {
      expect(r['owner_id'], uid);
      s.pets['$uid/${r['pet_id']}'] = jsonDecode(jsonEncode(r)) as Map<String, dynamic>;
    }
  }

  @override
  Future<void> unpublish(List<String> keep) async => s.pets.removeWhere((k, r) => r['owner_id'] == uid && !keep.contains(r['pet_id']));

  @override
  Future<List<Map<String, dynamic>>> openActions({required bool owner}) async => [
    for (final a in s.actions)
      if (a['applied'] != true && (owner ? a['owner_id'] == uid : a['owner_id'] != uid && s.canCare(uid, a['owner_id'], a['pet_id']))) a,
  ];

  @override
  Future<void> addActions(List<Map<String, dynamic>> rows) async {
    for (final r in rows) {
      if (!s.canCare(uid, r['owner_id'], r['pet_id'])) throw SharingError('not allowed');
      s.actions.add({...jsonDecode(jsonEncode(r)) as Map<String, dynamic>, 'id': 'a${s._n++}', 'by_user': uid, 'by_name': s.names[uid], 'applied': false});
    }
  }

  @override
  Future<void> markApplied(List<String> ids) async {
    for (final a in s.actions) {
      if (ids.contains(a['id']) && a['owner_id'] == uid) a['applied'] = true;
    }
  }

  @override
  Future<void> uploadPhoto(String petId, Uint8List bytes) async {}

  @override
  Future<Uint8List> downloadPhoto(String ownerId, String petId) async => Uint8List(0);
}

class Phone {
  Phone(this.api);
  final FakeApi api;
  final pets = PetsStore();
  final health = HealthStore();
  final sharing = SharingStore();

  Future<void> open(SharedPreferences prefs) async {
    await pets.attach(prefs, api.email);
    await health.attach(prefs, api.email);
    health.bindPets(pets);
    await sharing.attach(prefs, api.email, api, pets, health);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeServer server;
  late Phone sara, ali;

  setUpAll(() async {
    await AppContent.load();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    server = FakeServer();
    sara = Phone(FakeApi(server, 'u-sara', 'sara@example.com', 'Sara'));
    ali = Phone(FakeApi(server, 'u-ali', 'ali@example.com', 'Ali'));
    await sara.open(prefs);
    await ali.open(prefs);
    sara.pets.add(Pet(id: 'p_milo', name: 'Milo', species: 'dog'));
    sara.pets.add(Pet(id: 'p_luna', name: 'Luna', species: 'cat'));
    sara.health.syncPets(sara.pets);
    ali.pets.add(Pet(id: 'p_rex', name: 'Rex', species: 'dog'));
    ali.health.syncPets(ali.pets);
  });

  tearDown(() {
    sara.sharing.dispose();
    ali.sharing.dispose();
  });

  Future<void> shareMilo() async {
    await sara.sharing.invite('ali@example.com', ['p_milo']);
    await ali.sharing.refresh();
    await ali.sharing.answer(ali.sharing.invites.single, true);
    await sara.sharing.refresh(); // publishes Milo
    await ali.sharing.refresh();
  }

  test('an invite shows for that email only, and nothing can be read before it is accepted', () async {
    await sara.sharing.invite('ali@example.com', ['p_milo']);
    await sara.sharing.refresh();
    await ali.sharing.refresh();
    expect(ali.sharing.invites.single.ownerName, 'Sara');
    expect(sara.sharing.given.single.accepted, isFalse);
    expect(server.pets.keys, ['u-sara/p_milo'], reason: 'published at once, only the invited pet');
    expect(await ali.api.sharedPets(), isEmpty, reason: 'readable only after accepting');
    expect(ali.pets.pets.map((p) => p.name), ['Rex']);
  });

  test('after accepting, the carer sees only the shared pet, and it is not saved as theirs', () async {
    await shareMilo();
    expect(ali.pets.pets.map((p) => p.name), ['Rex', 'Milo']);
    final milo = ali.pets.byId('p_milo')!;
    expect(milo.isShared, isTrue);
    expect(milo.sharedBy, 'Sara');
    expect(ali.pets.active?.id, 'p_milo', reason: 'the shared pet is shown after accepting');
    expect((ali.pets.toJson()['pets'] as List).map((p) => p['id']), ['p_rex']);
    expect(ali.health.careTasks('p_milo'), isNotEmpty);
    expect(jsonEncode(ali.health.toJson()), isNot(contains('p_milo')));
    expect(sara.sharing.given.single.carerName, 'Ali');
  });

  test('a carer can do care but not change the set-up', () async {
    await shareMilo();
    final h = ali.health;
    final tasks = h.careTasks('p_milo').length;
    h.saveCareTask(CareTask(id: 'x', petId: 'p_milo', kind: 'food', label: 'Snack'));
    h.saveMedicine(Medicine(id: 'm', petId: 'p_milo', name: 'Pill', start: DateTime.now()));
    h.saveReminder(Reminder(id: 'r', petId: 'p_milo', title: 'Bath', due: DateTime.now()));
    expect(h.careTasks('p_milo').length, tasks);
    expect(h.medicinesFor('p_milo'), isEmpty);
    expect(h.remindersFor('p_milo'), isEmpty);
    expect(h.canEdit('p_milo'), isFalse);
    expect(h.canEdit('p_rex'), isTrue);
    ali.pets.remove('p_milo');
    expect(ali.pets.byId('p_milo'), isNotNull);
  });

  test('care a carer logs reaches the owner, by their name, and stays done for both', () async {
    await shareMilo();
    final task = ali.health.careTasks('p_milo').first;
    ali.health.completeCareTask('p_milo', task.id, by: 'Ali');
    expect(ali.health.isCareDone('p_milo', task.id), isTrue);
    await ali.sharing.refresh(); // sends it
    expect(server.actions.single['by_name'], 'Ali');

    await sara.sharing.refresh(); // takes it in, publishes again
    expect(sara.health.isCareDone('p_milo', task.id), isTrue);
    expect(sara.health.eventsOn('p_milo', DateTime.now()).single.by, 'Ali');
    expect(server.actions.single['applied'], isTrue);

    // twice changes nothing
    expect(sara.health.applyAction('p_milo', 'care', (server.actions.single['data'] as Map).cast<String, dynamic>(), by: 'Ali'), isFalse);

    await ali.sharing.refresh();
    expect(ali.health.isCareDone('p_milo', task.id), isTrue);
    expect(ali.health.eventsOn('p_milo', DateTime.now()).length, 1);
  });

  test('a dose given by the carer is counted once', () async {
    final m = Medicine(id: 'm1', petId: 'p_milo', name: 'Apoquel', start: DateTime.now());
    sara.health.saveMedicine(m);
    await shareMilo();
    final shared = ali.health.medicinesFor('p_milo').single;
    ali.health.giveDose(shared);
    await ali.sharing.refresh();
    await sara.sharing.refresh();
    await sara.sharing.refresh();
    expect(sara.health.medicineById('m1')!.givenOn(DateTime.now()), 1);
    await ali.sharing.refresh();
    expect(ali.health.medicinesFor('p_milo').single.givenOn(DateTime.now()), 1);
  });

  test('changes by the owner reach the carer', () async {
    await shareMilo();
    sara.health.saveMedicine(Medicine(id: 'm2', petId: 'p_milo', name: 'Ear drops', start: DateTime.now()));
    sara.pets.byId('p_milo')!.allergies = 'Chicken';
    sara.pets.update(sara.pets.byId('p_milo')!);
    await sara.sharing.refresh();
    await ali.sharing.refresh();
    expect(ali.health.medicinesFor('p_milo').single.name, 'Ear drops');
    expect(ali.pets.byId('p_milo')!.allergies, 'Chicken');
  });

  test('all pets shares new pets too; removing the carer takes the pets away', () async {
    await sara.sharing.invite('ali@example.com', null);
    await ali.sharing.refresh();
    await ali.sharing.answer(ali.sharing.invites.single, true);
    await sara.sharing.refresh();
    await ali.sharing.refresh();
    expect(ali.pets.pets.where((p) => p.isShared).map((p) => p.name), ['Milo', 'Luna']);

    sara.pets.add(Pet(id: 'p_pip', name: 'Pip', species: 'hamster'));
    await sara.sharing.refresh();
    await ali.sharing.refresh();
    expect(ali.pets.byId('p_pip')?.isShared, isTrue);

    await sara.sharing.remove(sara.sharing.given.single);
    await ali.sharing.refresh();
    expect(ali.pets.pets.map((p) => p.name), ['Rex']);
    expect(ali.health.sharedIds, isEmpty);
    expect(server.pets, isEmpty);
  });

  test('a carer who stops helping loses the pet; the owner keeps everything', () async {
    await shareMilo();
    await ali.sharing.remove(ali.sharing.caring.single);
    expect(ali.pets.byId('p_milo'), isNull);
    expect(sara.pets.byId('p_milo'), isNotNull);
  });

  test('reminders for a shared pet can be turned off on this phone', () async {
    await shareMilo();
    expect(ali.sharing.alerts('p_milo'), isTrue);
    ali.sharing.setMuted('p_milo', true);
    expect(ali.sharing.alerts('p_milo'), isFalse);
    expect(ali.sharing.alerts('p_rex'), isTrue);
  });

  test('the owner’s own data never includes another account’s pets after a cloud copy', () async {
    await shareMilo();
    ali.health.takeCloudCopy(ali.health.toJson(), DateTime.now().millisecondsSinceEpoch);
    ali.pets.takeCloudCopy(ali.pets.toJson(), DateTime.now().millisecondsSinceEpoch);
    expect(ali.pets.byId('p_milo')?.isShared, isTrue); // still shown
    expect(ali.health.careTasks('p_milo'), isNotEmpty);
    expect((ali.pets.toJson()['pets'] as List).length, 1);
  });

  test('invite text', () {
    final t = SharingStore().inviteText('Sara', 'ali@example.com', ['Milo', 'Luna']);
    expect(t, contains('Milo and Luna'));
    expect(t, contains('ali@example.com'));
  });
}
