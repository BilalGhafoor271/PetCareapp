// Runs on a real phone or simulator: real notifications and the real walk check.
//   flutter test integration_test/reminders_test.dart -d <device>
// The walk part waits for the location to leave home and come back (the simulator's location
// is moved from outside with `xcrun simctl location`). Uses its own demo data, not the phone's.
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pawpilot/data/app_services.dart';
import 'package:pawpilot/data/content.dart';
import 'package:pawpilot/services/reminder_alerts.dart';
import 'package:pawpilot/services/walk_watch.dart';
import 'package:pawpilot/engine/symptom_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ignore: avoid_print
void say(String s) => print('[reminders] $s');

String hhmm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  ReminderAlerts.onDevice = true;

  testWidgets('care reminders and the walk check, on the device', (t) async {
    final content = await AppContent.load();
    await SymptomEngine.load(content.raw);
    SharedPreferences.setMockInitialValues({});
    final app = AppServices();
    await app.init();
    await app.startDemo();
    final dog = app.pets.pets.firstWhere((p) => p.species == 'dog');
    // a fresh day for the test: nothing logged yet
    for (final task in app.health.careTasks(dog.id)) {
      if (task.done) app.health.toggleCare(dog.id, task.id);
    }

    final plugin = FlutterLocalNotificationsPlugin();
    final ios = plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    final perms = await ios?.checkPermissions();
    say('notifications allowed: ${perms?.isEnabled}');

    // ---- 1. care time: Breakfast set to the next minute
    var at = DateTime.now().add(const Duration(minutes: 1));
    if (at.second > 45) at = at.add(const Duration(minutes: 1));
    final breakfast = app.health.careTasks(dog.id).firstWhere((x) => x.label == 'Breakfast');
    app.health.saveCareTask(breakfast..time = hhmm(at));
    final dinner = app.health.careTasks(dog.id).firstWhere((x) => x.label == 'Dinner');
    app.health.saveCareTask(dinner..time = hhmm(at.add(const Duration(minutes: 3))));
    ReminderAlerts(app).start();
    var pending = <PendingNotificationRequest>[];
    for (var i = 0; i < 30 && !pending.any((p) => p.title == 'Breakfast for ${dog.name}'); i++) {
      await Future<void>.delayed(const Duration(seconds: 1));
      pending = await plugin.pendingNotificationRequests();
    }
    say('scheduled ${pending.length}: ${pending.take(6).map((p) => p.title).join(' | ')}');
    say('pending has breakfast: ${pending.any((p) => p.title == 'Breakfast for ${dog.name}')}, follow-up: ${pending.any((p) => p.title == 'Breakfast isn’t logged yet')}');

    say('waiting for Breakfast at ${hhmm(at)}');
    ActiveNotification? shown;
    for (var i = 0; i < 100 && shown == null; i++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      shown = (await plugin.getActiveNotifications()).where((n) => n.title == 'Breakfast for ${dog.name}').firstOrNull;
    }
    say('shown: ${shown?.title} / ${shown?.body}');
    expect(shown, isNotNull, reason: 'the breakfast notification appeared on time');

    // tapping Done does this:
    say('Done → ${ReminderAlerts.answer(app, shown!.payload!, action: 'done')}');
    expect(app.health.isCareDone(dog.id, breakfast.id), isTrue);
    await Future<void>.delayed(const Duration(seconds: 3)); // reschedule after the change
    final after = await plugin.pendingNotificationRequests();
    say('follow-up still pending after Done: ${after.any((p) => p.title == 'Breakfast isn’t logged yet' && p.payload!.contains(isoDay(DateTime.now())))} (pending ${after.length})');
    say('follow-up removed after Done; dinner still waiting: ${after.any((p) => p.title == 'Dinner for ${dog.name}')}');

    // ---- 2. walk check (iPhone: needs location "Always", granted with simctl)
    final here = await WalkWatch.here();
    say('home: $here');
    expect(here, isNotNull);
    final r = await WalkWatch.enable(lat: here!.lat, lng: here.lng, petName: dog.name, minAway: 1);
    say('walk check: $r');
    expect(r, 'ok', reason: r);
    say('READY_FOR_WALK');
    ActiveNotification? walk;
    for (var i = 0; i < 150 && walk == null; i++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      walk = (await plugin.getActiveNotifications()).where((n) => n.title == 'Back from a walk?').firstOrNull;
    }
    say('walk notification: ${walk?.body} payload=${walk?.payload}');
    expect(walk, isNotNull, reason: 'coming home after a walk shows the notice');
    say('Log → ${ReminderAlerts.answer(app, walk!.payload!)}');
    expect(app.health.lastEvent(dog.id, 'walk'), isNotNull);
    await WalkWatch.disable();
    say('ALL_DONE');
  }, timeout: const Timeout(Duration(minutes: 12)));
}

String isoDay(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
