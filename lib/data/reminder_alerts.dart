import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'app_services.dart';

/// One phone notification to show at [at].
class Alert {
  const Alert(this.at, this.title, this.body);
  final DateTime at;
  final String title, body;
  @override
  String toString() => '$at $title: $body';
}

/// Phone notifications for medicines, reminders and the daily check-in.
/// They are scheduled on the phone itself (no internet, no server) and rebuilt whenever
/// the pets, health records or notification settings change.
class ReminderAlerts {
  ReminderAlerts(this.app);
  final AppServices app;

  /// The next alerts to schedule, soonest first (phones allow about 64 pending, so we keep 60).
  static List<Alert> plan(AppServices app, DateTime now, {int days = 7}) {
    if (!app.signedIn || !app.pets.hasPets) return const [];
    final a = app.account;
    final out = <Alert>[];
    String petName(String id) => app.pets.byId(id)?.name ?? 'your pet';
    DateTime at(DateTime day, String hhmm) {
      final p = hhmm.split(':');
      return DateTime(day.year, day.month, day.day, int.tryParse(p[0]) ?? 8, int.tryParse(p.length > 1 ? p[1] : '0') ?? 0);
    }

    final today = DateTime(now.year, now.month, now.day);
    if (a.notifyReminders) {
      // medicines: every dose in the next week that isn't ticked off yet
      for (final m in app.health.medicines) {
        if (app.pets.byId(m.petId) == null || !m.active) continue;
        for (var d = 0; d < days; d++) {
          final day = today.add(Duration(days: d));
          final n = m.dosesOn(day);
          if (n == 0) continue;
          final given = m.givenOn(day);
          for (var i = given; i < n; i++) {
            final t = at(day, m.times.isEmpty ? '08:00' : m.times[i.clamp(0, m.times.length - 1)]);
            if (t.isAfter(now)) out.add(Alert(t, 'Medicine for ${petName(m.petId)}', 'Time to give ${m.name}.'));
          }
        }
      }
      // reminders and vaccines: 9 AM on the due day (next 60 days)
      for (final r in app.health.reminders) {
        if (r.archived || app.pets.byId(r.petId) == null) continue;
        final t = DateTime(r.due.year, r.due.month, r.due.day, 9);
        if (t.isAfter(now) && t.isBefore(now.add(const Duration(days: 60)))) {
          out.add(Alert(t, '${petName(r.petId)}: ${r.title}', 'Due today. Open PawPilot to mark it done.'));
        }
      }
    }
    if (a.notifyDailyCheckIn) {
      final names = app.pets.pets.map((p) => p.name).toList();
      final who = names.length == 1 ? names.first : 'your pets';
      for (var d = 0; d < days; d++) {
        final t = at(today.add(Duration(days: d)), a.checkInTime);
        if (t.isAfter(now)) out.add(Alert(t, 'How is $who today?', 'A quick 20-second check-in.'));
      }
    }
    out.sort((x, y) => x.at.compareTo(y.at));
    return out.take(60).toList();
  }

  // ---------------------------------------------------------------- scheduling on the phone

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false, _asked = false;
  Timer? _debounce;

  /// Off in widget tests and on platforms without notifications.
  static bool get supported => !kIsWeb && (Platform.isIOS || Platform.isAndroid) && !Platform.environment.containsKey('FLUTTER_TEST');

  /// Start listening; alerts are rebuilt a moment after any change.
  void start() {
    if (!supported) return;
    for (final s in [app.account, app.pets, app.health]) {
      s.addListener(_changed);
    }
    _changed();
  }

  void _changed() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 1), () => unawaited(_reschedule()));
  }

  Future<void> _init() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    try {
      final name = (await FlutterTimezone.getLocalTimezone()).identifier;
      tz.setLocalLocation(tz.getLocation(name));
    } catch (_) {
      // keep UTC if the zone is unknown
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
      ),
    );
    _ready = true;
  }

  Future<void> _askOnce() async {
    if (_asked) return;
    _asked = true;
    await _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()?.requestPermissions(alert: true, sound: true, badge: true);
    await _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
  }

  Future<void> _reschedule() async {
    try {
      await _init();
      await _plugin.cancelAll();
      final alerts = plan(app, DateTime.now());
      if (alerts.isEmpty) return;
      await _askOnce();
      const details = NotificationDetails(
        android: AndroidNotificationDetails('reminders', 'Reminders', channelDescription: 'Medicines, care reminders and the daily check-in', importance: Importance.high, priority: Priority.high),
        iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
      );
      for (final (i, a) in alerts.indexed) {
        await _plugin.zonedSchedule(
          id: i,
          scheduledDate: tz.TZDateTime.from(a.at, tz.local),
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: a.title,
          body: a.body,
        );
      }
    } catch (e) {
      debugPrint('Could not schedule reminders: $e');
    }
  }
}
