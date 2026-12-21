// Runs on a real phone or simulator: do care notifications come on time, does a new one bring back
// none of the old ones, and (Android) does a notification leave by itself when its time is up?
//   flutter test integration_test/notify_times_test.dart -d <device>
// Uses its own demo data, not the phone's. Run it outside the quiet hours (10 PM to 7 AM).
import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pawpilot/data/app_services.dart';
import 'package:pawpilot/data/content.dart';
import 'package:pawpilot/services/reminder_alerts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

// ignore: avoid_print
void say(String s) => print('[notify] $s');

String hhmm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  ReminderAlerts.onDevice = true;

  testWidgets('care notifications on time, no old ones again, old ones leave by themselves', (t) async {
    await AppContent.load();
    SharedPreferences.setMockInitialValues({'pp:exactAlarmsAsked': true});
    final app = AppServices();
    await app.init();
    await app.startDemo();
    // only the care list, so the phone shows just what this test is about
    app.account.notifyReminders = false;
    app.account.notifyDailyCheckIn = false;
    final dog = app.pets.pets.firstWhere((p) => p.species == 'dog');
    final plugin = FlutterLocalNotificationsPlugin();
    await plugin.cancelAll();
    say('exact times allowed (Android): ${await ReminderAlerts.exactAllowed()}');

    var at = DateTime.now().add(const Duration(minutes: 1));
    if (at.second > 40) at = at.add(const Duration(minutes: 1));
    at = DateTime(at.year, at.month, at.day, at.hour, at.minute);
    final dinnerAt = at.add(const Duration(minutes: 2));
    for (final task in app.health.careTasks(dog.id)) {
      if (task.done) app.health.toggleCare(dog.id, task.id);
      // everything else well out of the way
      if (task.time != null) app.health.saveCareTask(task..time = '12:00');
    }
    final breakfast = app.health.careTasks(dog.id).firstWhere((x) => x.label == 'Breakfast');
    final dinner = app.health.careTasks(dog.id).firstWhere((x) => x.label == 'Dinner');
    app.health.saveCareTask(breakfast..time = hhmm(at));
    app.health.saveCareTask(dinner..time = hhmm(dinnerAt));
    ReminderAlerts(app).start();

    Future<(ActiveNotification?, Duration)> waitFor(String title, DateTime due) async {
      for (var i = 0; i < 120; i++) {
        final n = (await plugin.getActiveNotifications()).where((n) => n.title == title).firstOrNull;
        if (n != null) return (n, DateTime.now().difference(due));
        await Future<void>.delayed(const Duration(seconds: 2));
      }
      return (null, Duration.zero);
    }

    final (b, bLate) = await waitFor('Breakfast for ${dog.name}', at);
    say('breakfast due ${hhmm(at)}, shown ${bLate.inSeconds}s after');
    expect(b, isNotNull);
    expect(bLate.inSeconds, lessThan(60), reason: 'on time, not late');

    final (d, dLate) = await waitFor('Dinner for ${dog.name}', dinnerAt);
    say('dinner due ${hhmm(dinnerAt)}, shown ${dLate.inSeconds}s after');
    expect(d, isNotNull);
    expect(dLate.inSeconds, lessThan(60));
    final titles = [for (final n in await plugin.getActiveNotifications()) n.title];
    say('on the phone now: $titles');
    expect(titles.where((x) => x == 'Breakfast for ${dog.name}').length, lessThanOrEqualTo(1), reason: 'breakfast not shown again');
    expect(titles.toSet().length, titles.length, reason: 'no notification twice');

    if (Platform.isAndroid) {
      // a notification with an end time leaves by itself (the app uses this for follow-ups and end of day)
      final when = tz.TZDateTime.now(tz.local).add(const Duration(seconds: 5));
      await plugin.zonedSchedule(
        id: 777001,
        title: 'Leaves by itself',
        body: 'test',
        scheduledDate: when,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails('reminders', 'Reminders', icon: 'ic_stat_petlee', timeoutAfter: 15000, onlyAlertOnce: true),
        ),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      );
      var seen = false, gone = false;
      for (var i = 0; i < 30 && !gone; i++) {
        await Future<void>.delayed(const Duration(seconds: 2));
        final here = (await plugin.getActiveNotifications()).any((n) => n.id == 777001);
        if (here) seen = true;
        if (seen && !here) gone = true;
      }
      say('timed notification shown: $seen, left by itself: $gone');
      expect(seen && gone, isTrue);
    }
    await plugin.cancelAll();
    say('ALL_DONE');
  }, timeout: const Timeout(Duration(minutes: 8)));
}
