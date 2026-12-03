import 'package:flutter_test/flutter_test.dart';
import 'package:pawpilot/data/app_services.dart';
import 'package:pawpilot/data/content.dart';
import 'package:pawpilot/data/reminder_alerts.dart';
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
    expect(ReminderAlerts.plan(app, now), isEmpty);
  });
}
