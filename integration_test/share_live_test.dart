// Pet sharing between two real accounts on two devices, against the live project.
// Start the owner and the carer at the same time, each on its own device:
//   flutter test integration_test/share_live_test.dart -d <phone 1> --dart-define=ROLE=owner --dart-define=EMAIL=… --dart-define=PASS=… --dart-define=OTHER=<carer email>
//   flutter test integration_test/share_live_test.dart -d <phone 2> --dart-define=ROLE=carer --dart-define=EMAIL=… --dart-define=PASS=… --dart-define=OTHER=<owner email>
// Use throwaway accounts only. Lines starting "[share] SHOT" are moments to take a screenshot.
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pawpilot/app.dart';
import 'package:pawpilot/core/routes.dart';
import 'package:pawpilot/data/app_services.dart';
import 'package:pawpilot/data/cloud.dart';
import 'package:pawpilot/data/content.dart';
import 'package:pawpilot/data/pets_store.dart';
import 'package:pawpilot/features/health/health_store.dart';
import 'package:pawpilot/services/reminder_alerts.dart';
import 'package:shared_preferences/shared_preferences.dart';

const role = String.fromEnvironment('ROLE');
const email = String.fromEnvironment('EMAIL');
const pass = String.fromEnvironment('PASS');
const other = String.fromEnvironment('OTHER');

// ignore: avoid_print
void say(String s) => print('[share] $role: $s');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('pet sharing: $role', (t) async {
    expect(email, contains('pawpilot.aitest.'), reason: 'throwaway accounts only');
    await AppContent.load();
    // its own storage: the phone's saved accounts and data are not touched
    SharedPreferences.setMockInitialValues({'pp:exactAlarmsAsked': true});
    final cloud = await Cloud.start();
    final app = AppServices(cloud: cloud);
    await app.init();
    expect(await app.logIn(email, pass), isNull);
    say('logged in');

    Future<void> wait(int seconds) async {
      for (var i = 0; i < seconds * 4; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        await t.pump();
      }
    }

    Future<bool> until(bool Function() ok, {int seconds = 240, String what = ''}) async {
      for (var i = 0; i < seconds ~/ 3; i++) {
        await app.sharing.refresh();
        await t.pump();
        if (ok()) return true;
        await wait(3);
      }
      say('timed out waiting for $what');
      return false;
    }

    Future<void> shot(String name) async {
      await wait(2);
      say('SHOT $name');
      await wait(6);
    }

    void open(String route, [Object? args]) => petleeNavigator.currentState!.pushNamed(route, arguments: args);
    void back() => petleeNavigator.currentState!.popUntil((r) => r.isFirst);

    // a name and a @username (asked once for online accounts)
    final first = role == 'owner' ? 'Sara' : 'Ali';
    app.account.set((a) => a.name = '$first Test');
    for (var i = 0; i < 20 && !app.chats.myUsernameLoaded; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    if (app.chats.myUsername == null) await app.chats.setUsername('aitest_${role}_${DateTime.now().millisecondsSinceEpoch % 100000}');
    await app.saveChatProfile();

    if (role == 'owner') {
      if (app.pets.own.isEmpty) {
        app.pets.add(Pet(id: 'p_milo_t', name: 'Milo', species: 'dog', breed: 'Beagle'));
        app.pets.add(Pet(id: 'p_luna_t', name: 'Luna', species: 'cat'), select: false);
        app.health.syncPets(app.pets);
        app.pets.select('p_milo_t');
      }
      await app.cloud!.flush();
      await t.pumpWidget(PetleeApp(services: app));
      await wait(3);

      final share = await app.sharing.invite(other, ['p_milo_t']);
      say('invited ${share.email} for Milo only');
      open(Routes.family);
      await shot('owner_invited');

      expect(await until(() => app.sharing.given.any((s) => s.accepted), what: 'accept'), isTrue);
      say('carer accepted: ${app.sharing.given.single.carerName}');
      await shot('owner_caring');
      back();

      // the carer ticks Breakfast: it arrives here, by their name
      final breakfast = app.health.careTasks('p_milo_t').firstWhere((x) => x.kind == 'food');
      expect(await until(() => app.health.isCareDone('p_milo_t', breakfast.id), what: 'breakfast from carer'), isTrue);
      final ev = app.health.eventsOn('p_milo_t', DateTime.now()).where((e) => e.taskId == breakfast.id).firstOrNull;
      say('breakfast done here, logged by ${ev?.by}');
      expect(ev?.by, 'Ali Test');
      open(Routes.careTasks);
      await shot('owner_breakfast_by_carer');
      back();

      // the owner adds a medicine: the carer sees it
      app.health.saveMedicine(Medicine(id: 'm_ear_t', petId: 'p_milo_t', name: 'Ear drops', start: DateTime.now(), times: ['20:00']));
      await app.sharing.refresh();
      say('added Ear drops');
      await wait(60); // the carer checks for it

      await app.sharing.remove(app.sharing.given.single);
      say('removed the carer');
      await wait(10);
      expect(app.sharing.given, isEmpty);
      expect(app.pets.byId('p_milo_t'), isNotNull, reason: 'the owner keeps the pet');
    } else {
      await t.pumpWidget(PetleeApp(services: app));
      await wait(3);
      expect(await until(() => app.sharing.invites.isNotEmpty, what: 'invite'), isTrue);
      say('invite from ${app.sharing.invites.single.ownerName}');
      await wait(2);
      await shot('carer_invite');

      final added = await app.sharing.answer(app.sharing.invites.single, true);
      // published when invited: there at once, and shown on Home straight away
      say('accepted; added at once: $added; Home shows: ${app.pets.active?.name}');
      expect(added, ['Milo']);
      expect(app.pets.active?.id, 'p_milo_t');
      await shot('carer_home_after_accept');
      final milo = app.pets.byId('p_milo_t')!;
      say('sees: ${app.pets.pets.map((p) => '${p.name}${p.isShared ? ' (shared by ${p.sharedBy})' : ''}').join(', ')}');
      expect(milo.isShared, isTrue);
      expect(app.pets.byId('p_luna_t'), isNull, reason: 'Luna was not shared');
      app.pets.select(milo.id);
      open(Routes.family);
      await shot('carer_family');
      back();
      open(Routes.settings);
      await shot('carer_settings_shared_pet');
      back();

      // can't change the set-up
      final n = app.health.careTasks(milo.id).length;
      app.health.saveCareTask(CareTask(id: 'x', petId: milo.id, label: 'Snack', kind: 'food'));
      expect(app.health.careTasks(milo.id).length, n);

      final breakfast = app.health.careTasks(milo.id).firstWhere((x) => x.kind == 'food');
      app.health.completeCareTask(milo.id, breakfast.id, by: 'Ali Test');
      say('ticked ${breakfast.label}');
      await wait(3);
      open(Routes.careTasks);
      await shot('carer_breakfast_done');
      back();

      expect(await until(() => app.health.medicinesFor(milo.id).any((m) => m.name == 'Ear drops'), what: 'medicine from owner'), isTrue);
      say('sees the owner’s new medicine: Ear drops');
      open(Routes.medicine, 'm_ear_t');
      await shot('carer_medicine_readonly');
      back();

      expect(await until(() => app.pets.byId('p_milo_t') == null, what: 'removal'), isTrue);
      say('Milo is gone after the owner removed the share; pets now: ${app.pets.pets.map((p) => p.name).toList()}');
      expect(app.health.sharedIds, isEmpty);
    }
    say('PASSED');
  }, timeout: const Timeout(Duration(minutes: 20)));
}
