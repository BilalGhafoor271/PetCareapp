import 'package:flutter_test/flutter_test.dart';
import 'package:pawpilot/data/app_services.dart';
import 'package:pawpilot/data/content.dart';
import 'package:pawpilot/services/reminder_alerts.dart';
import 'package:pawpilot/engine/symptom_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Phone notifications: medicine doses, due reminders and the daily check-in, respecting the switches.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final content = await AppContent.load();
    await SymptomEngine.load(content.raw);
  });

  test('plan has medicines, reminders and check-ins; switches turn them off', () async {
    SharedPreferences.setMockInitialValues({});
    final app = AppServices();
    await app.init();
    expect(ReminderAlerts.plan(app, DateTime.now()), isEmpty, reason: 'signed out: nothing');
    await app.startDemo();
    final now = DateTime.now();
    final all = ReminderAlerts.plan(app, now);
    expect(all, isNotEmpty);
    expect(all.length, lessThanOrEqualTo(60));
    expect(all.every((a) => a.at.isAfter(now)), isTrue);
    expect(all.any((a) => a.title.startsWith('How is')), isTrue);
    expect(all.any((a) => a.title.startsWith('Medicine for')), isTrue);
    for (var i = 1; i < all.length; i++) {
      expect(all[i].at.isBefore(all[i - 1].at), isFalse);
    }
    app.account.notifyDailyCheckIn = false;
    expect(ReminderAlerts.plan(app, now).any((a) => a.title.startsWith('How is')), isFalse);
    app.account.notifyReminders = false;
    app.account.notifyCare = false;
    expect(ReminderAlerts.plan(app, now), isEmpty);
  });

  test('care times ask at the time and once more an hour later; logging it removes them', () async {
    SharedPreferences.setMockInitialValues({});
    final app = AppServices();
    await app.init();
    await app.startDemo();
    app.account.notifyReminders = false;
    app.account.notifyDailyCheckIn = false;
    final pet = app.pets.pets.firstWhere((p) => p.species == 'dog');
    final task = app.health.careTasks(pet.id).firstWhere((t) => t.label == 'Dinner');
    app.health.saveCareTask(task..time = '18:00');
    if (app.health.isCareDone(pet.id, task.id)) app.health.toggleCare(pet.id, task.id);
    final morning = DateTime.now().copyWith(hour: 9, minute: 0);
    final plan = ReminderAlerts.plan(app, morning);
    final dinner = plan.where((a) => a.payload?.startsWith('care|${pet.id}|${task.id}|') == true && a.at.day == morning.day).toList();
    expect(dinner.map((a) => a.at.hour), containsAll([18, 19]), reason: 'at 6 PM, then the follow-up at 7 PM');
    expect(dinner.first.title, 'Dinner for ${pet.name}');
    expect(dinner.first.category, 'care');

    // tapping Done logs it once, ticks the task and drops today's reminders
    final msg = ReminderAlerts.answer(app, dinner.first.payload!, action: 'done');
    expect(msg, 'Dinner logged for ${pet.name}');
    expect(app.health.isCareDone(pet.id, task.id), isTrue);
    expect(app.health.lastEvent(pet.id, 'food')?.taskId, task.id);
    expect(ReminderAlerts.answer(app, dinner.first.payload!), contains('already logged'));
    expect(ReminderAlerts.plan(app, morning).where((a) => a.payload?.startsWith('care|${pet.id}|${task.id}|') == true && a.at.day == morning.day), isEmpty);
  });

  test('walk notice logs one walk for the dog, and only once', () async {
    SharedPreferences.setMockInitialValues({});
    final app = AppServices();
    await app.init();
    await app.startDemo();
    final dog = app.pets.pets.firstWhere((p) => p.species == 'dog');
    final start = DateTime.now().add(const Duration(minutes: 1));
    final payload = 'walk|24|${start.millisecondsSinceEpoch}';
    expect(ReminderAlerts.answer(app, payload), contains('24 min walk logged for ${dog.name}'));
    expect(app.health.lastEvent(dog.id, 'walk')?.at, DateTime.fromMillisecondsSinceEpoch(start.millisecondsSinceEpoch));
    expect(ReminderAlerts.answer(app, payload), 'This walk is already logged');
  });

  test('care reminders are planned days ahead, so they come while Petlee is closed', () async {
    SharedPreferences.setMockInitialValues({});
    final app = AppServices();
    await app.init();
    await app.startDemo();
    final now = DateTime.now();
    final plan = ReminderAlerts.plan(app, now);
    final care = plan.where((a) => a.category == 'care').toList();
    expect(care.map((a) => DateTime(a.at.year, a.at.month, a.at.day)).toSet().length, greaterThanOrEqualTo(3), reason: 'more than today and tomorrow');
    expect(plan.length, lessThanOrEqualTo(ReminderAlerts.limit));
    if (plan.length == ReminderAlerts.limit) expect(plan.last.payload, 'refresh', reason: 'last one asks to open Petlee');
  });
}
