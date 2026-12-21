import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:material_ui/material_ui.dart' show Color, GlobalKey, NavigatorState, ScaffoldMessengerState;

import '../core/routes.dart';
import '../core/widgets/widgets.dart' show snackPP;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../data/app_services.dart';
import '../data/repo.dart';
import '../features/chat/chat_hub.dart';
import 'walk_watch.dart';

/// Lets notification answers show a short message in the app ("Breakfast logged for Milo").
final petleeMessenger = GlobalKey<ScaffoldMessengerState>();

/// The app's navigator, so a tapped notification can open a screen (a chat).
final petleeNavigator = GlobalKey<NavigatorState>();

/// Petlee's notification icon: the app's face in one colour (Android draws small icons as a
/// silhouette, so the full-colour app icon would show as a blank blob), on Petlee yellow.
const _icon = 'ic_stat_petlee';
const _yolk = Color(0xFFF5C443);

/// One phone notification to show at [at]. [payload] says what a tap or button does;
/// [category] picks the buttons ('care': Done).
class Alert {
  const Alert(this.at, this.title, this.body, {this.payload, this.category, this.until});
  final DateTime at;
  final String title, body;
  final String? payload, category;

  /// When it has had its say and leaves the phone by itself (Android), so old ones don't pile up
  /// and show again with every new one: when its follow-up comes, or at the end of its day.
  final DateTime? until;

  /// Stable id, so the same reminder keeps its id when the list is rebuilt.
  int get id => (payload ?? '$at$title').hashCode & 0x3fffffff;
  @override
  String toString() => '$at $title: $body';
}

/// Phone notifications for medicines, reminders, the daily check-in and the daily care list
/// (meals, walks, water at the times the family set), plus the walk check.
/// They are scheduled on the phone itself (no internet, no server) and rebuilt whenever
/// the pets, health records or notification settings change, so anything already logged
/// never gets a reminder.
class ReminderAlerts {
  ReminderAlerts(this.app);
  final AppServices app;

  /// Follow-up gap: if a care task is still not logged this long after its time, ask once more.
  static const followUp = Duration(minutes: 60);

  /// The next alerts to schedule, soonest first (phones allow about 64 pending, so we keep 60).
  static List<Alert> plan(AppServices app, DateTime now, {int days = 7}) {
    if (!app.signedIn || !app.pets.hasPets) return const [];
    final a = app.account;
    final out = <Alert>[];
    String petName(String id) => app.pets.byId(id)?.name ?? 'your pet';
    // shared pets give reminders too, unless turned off on this phone
    final pets = app.pets.pets.where((p) => app.sharing.alerts(p.id)).toList();
    bool alerted(String id) => pets.any((p) => p.id == id);
    DateTime at(DateTime day, String hhmm) {
      final p = hhmm.split(':');
      return DateTime(day.year, day.month, day.day, int.tryParse(p[0]) ?? 8, int.tryParse(p.length > 1 ? p[1] : '0') ?? 0);
    }

    final today = DateTime(now.year, now.month, now.day);
    DateTime endOfDay(DateTime t) => DateTime(t.year, t.month, t.day + 1);
    // quiet hours (night by default): nothing then except medicine doses
    int mins(String hhmm) {
      final p = hhmm.split(':');
      return (int.tryParse(p[0]) ?? 0) * 60 + (p.length > 1 ? int.tryParse(p[1]) ?? 0 : 0);
    }

    final qFrom = mins(a.quietFrom), qTo = mins(a.quietTo);
    bool quiet(DateTime t) {
      if (!a.quietHours || qFrom == qTo) return false;
      final m = t.hour * 60 + t.minute;
      return qFrom < qTo ? m >= qFrom && m < qTo : m >= qFrom || m < qTo;
    }

    // the end of the quiet hours [t] falls in (later today, or tomorrow morning)
    DateTime afterQuiet(DateTime t) {
      final end = at(t, a.quietTo);
      return end.isAfter(t) ? end : at(t.add(const Duration(days: 1)), a.quietTo);
    }

    // daily care list: at each task's time ask if it's done (every day of the window), and once more
    // an hour later if it still isn't logged (today and tomorrow). Everything is scheduled on the
    // phone, so it comes even when Petlee is closed; it is rebuilt each time something is logged.
    if (a.notifyCare) {
      for (final pet in pets) {
        final tasks = app.health.careTasks(pet.id);
        for (var d = 0; d < days; d++) {
          final day = today.add(Duration(days: d));
          final asks = [for (final t in tasks) if (t.time != null && !(d == 0 && t.done) && !quiet(at(day, t.time!))) at(day, t.time!)];
          for (final t in tasks) {
            if (t.time == null || (d == 0 && t.done)) continue;
            final first = at(day, t.time!);
            if (quiet(first)) continue; // a task in the quiet hours gets no notification
            final payload = 'care|${pet.id}|${t.id}|${isoDate(day)}';
            final again = first.add(followUp);
            // no "not logged yet" when another task for this pet is asked about around then:
            // two notifications at once (09:00 water + breakfast again) is noise; none in the quiet hours either
            final crowded = asks.any((x) => x != first && x.difference(again).abs() < const Duration(minutes: 30));
            final askAgain = d < 2 && again.isAfter(now) && !crowded && !quiet(again);
            if (first.isAfter(now)) {
              // the follow-up takes its place; otherwise it goes at the end of the day
              final until = askAgain ? again : endOfDay(first);
              out.add(Alert(first, '${t.label} for ${pet.name}', _careAsk(t.kind, pet.name), payload: payload, category: 'care', until: until));
            }
            if (askAgain) {
              out.add(Alert(again, '${t.label} isn’t logged yet', _careAgain(t.kind, pet.name), payload: '$payload|again', category: 'care', until: endOfDay(again)));
            }
          }
        }
      }
    }
    if (a.notifyReminders) {
      // medicines: every dose in the next week that isn't ticked off yet
      for (final m in app.health.medicines) {
        if (!alerted(m.petId) || !m.active) continue;
        for (var d = 0; d < days; d++) {
          final day = today.add(Duration(days: d));
          final n = m.dosesOn(day);
          if (n == 0) continue;
          final given = m.givenOn(day);
          for (var i = given; i < n; i++) {
            // at its own time even in the quiet hours (a dose matters); without a set time, at the reminder time
            final t = at(day, m.times.isEmpty ? a.reminderTime : m.times[i.clamp(0, m.times.length - 1)]);
            if (t.isAfter(now)) {
              out.add(Alert(t, 'Medicine for ${petName(m.petId)}', 'Time to give ${m.name}.', payload: 'med|${m.id}|${isoDate(day)}|$i', until: endOfDay(t)));
            }
          }
        }
      }
      // reminders and vaccines: at the reminder time on the due day (next 60 days), after the quiet hours
      for (final r in app.health.reminders) {
        if (r.archived || !alerted(r.petId)) continue;
        var t = at(r.due, a.reminderTime);
        if (quiet(t)) t = afterQuiet(t);
        if (t.isAfter(now) && t.isBefore(now.add(const Duration(days: 60)))) {
          out.add(Alert(t, '${petName(r.petId)}: ${r.title}', 'Due today. Open Petlee to mark it done.', payload: 'rem|${r.id}|${isoDate(r.due)}', until: endOfDay(t)));
        }
      }
    }
    if (a.notifyDailyCheckIn) {
      final names = app.pets.pets.map((p) => p.name).toList();
      final who = names.length == 1 ? names.first : 'your pets';
      for (var d = 0; d < days; d++) {
        final t = at(today.add(Duration(days: d)), a.checkInTime);
        if (t.isAfter(now) && !quiet(t)) out.add(Alert(t, 'How is $who today?', 'A quick 20-second check-in.', payload: 'checkin|${isoDate(t)}', until: endOfDay(t)));
      }
    }
    out.sort((x, y) => x.at.compareTo(y.at));
    if (out.length <= limit) return out;
    // phones hold about 64 waiting notifications: keep the soonest, and if Petlee isn't opened
    // before they run out, the last one asks to open it so reminders keep coming
    final kept = out.take(limit - 1).toList();
    var last = kept.last.at.add(const Duration(minutes: 5));
    if (quiet(last)) last = afterQuiet(last);
    kept.add(Alert(last, 'Keep Petlee reminders coming', 'Open Petlee once so we can plan the next days of reminders.', payload: 'refresh'));
    return kept;
  }

  /// Most notifications we leave waiting on the phone (iPhone allows 64).
  static const limit = 60;

  static String _careAsk(String kind, String name) => switch (kind) {
    'food' => 'Has $name eaten? Tap Done to log it.',
    'walk' => 'Time for $name’s walk. Tap Done when you’re back.',
    'water' => 'Give $name fresh water, then tap Done.',
    'play' => 'Time to play with $name. Tap Done after.',
    'litter' => 'Time to clean the litter box. Tap Done after.',
    'groom' => 'Time to brush $name. Tap Done after.',
    _ => 'Tap Done when it’s finished.',
  };

  static String _careAgain(String kind, String name) => switch (kind) {
    'food' => 'Did $name eat? Tap Done so the log stays right.',
    'walk' => 'Did $name get a walk? Tap Done so the log stays right.',
    'water' => 'Did $name get fresh water? Tap Done so the log stays right.',
    _ => 'Is it done? Tap Done so the log stays right.',
  };

  // ---------------------------------------------------------------- answering a notification

  /// What a tap or a button on a notification does. Returns the message to show in the app.
  /// `care|pet|task|day[|again]`: tick the task off and log it. `walk|minutes|start`: log a walk
  /// for every pet with walks on its care list.
  static String? answer(AppServices app, String payload, {String? action}) {
    if (payload.startsWith('care|')) {
      final p = payload.split('|');
      if (p.length < 4) return null;
      final pet = app.pets.byId(p[1]);
      if (pet == null) return null;
      final task = app.health.careTasks(pet.id).where((t) => t.id == p[2]).firstOrNull;
      if (task == null) return null;
      if (p[3] != todayIso()) return 'That reminder was for another day';
      if (task.done) return '${task.label} is already logged for ${pet.name}';
      app.health.completeCareTask(pet.id, task.id, by: app.account.logger);
      return '${task.label} logged for ${pet.name}';
    }
    final w = parseWalkPayload(payload);
    if (w != null) {
      final walkers = app.pets.pets.where((p) => app.health.careTasks(p.id).any((t) => t.kind == 'walk')).toList();
      final pets = walkers.isNotEmpty ? walkers : app.pets.pets.where((p) => p.species == 'dog').toList();
      if (pets.isEmpty) return null;
      final logged = <String>[];
      for (final pet in pets) {
        // don't log the same walk twice (tapped twice, or logged by hand already)
        final last = app.health.lastEvent(pet.id, 'walk');
        if (last != null && last.at.isAfter(w.start.subtract(const Duration(minutes: 30)))) continue;
        app.health.logEvent(pet.id, 'walk', by: app.account.logger, at: w.start);
        logged.add(pet.name);
      }
      if (logged.isEmpty) return 'This walk is already logged';
      return '${w.minutes} min walk logged for ${logged.join(' and ')}';
    }
    return null;
  }

  void _handle(String? payload, {String? action}) {
    if (payload == null || payload.isEmpty) return;
    if (payload.startsWith('chat|')) {
      // the app may still be starting when it was opened from the notification
      final id = payload.substring(5);
      Future.delayed(const Duration(milliseconds: 700), () => petleeNavigator.currentState?.pushNamed(Routes.conversation, arguments: id));
      return;
    }
    final msg = answer(app, payload, action: action);
    if (msg != null) {
      // the app may still be starting when it was opened from the notification
      Future.delayed(const Duration(milliseconds: 600), () {
        snackPP(null, msg, messenger: petleeMessenger.currentState, aboveTabs: true);
      });
    }
  }

  // ---------------------------------------------------------------- scheduling on the phone

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false, _asked = false;
  Timer? _debounce, _chatsDebounce;
  // ignore: unused_field
  AppLifecycleListener? _lifecycle;

  /// Off in widget tests and on platforms without notifications.
  static bool get supported => !kIsWeb && (Platform.isIOS || Platform.isAndroid) && (onDevice || !Platform.environment.containsKey('FLUTTER_TEST'));

  /// Set by the on-device tests (integration_test), which run with FLUTTER_TEST set but have real notifications.
  @visibleForTesting
  static bool onDevice = false;

  /// Start listening; alerts are rebuilt a moment after any change.
  void start() {
    if (!supported) return;
    for (final s in <Listenable>[app.account, app.pets, app.health, app.sharing]) {
      s.addListener(_changed);
    }
    WalkWatch.onAction = (p) => _handle(p);
    app.chats.onIncoming = _incoming;
    // opening Petlee clears what it already shows; a chat read here clears its notification
    _lifecycle = AppLifecycleListener(
      onResume: () {
        unawaited(tidyShown(opened: true));
        _changed(); // e.g. exact times just allowed in Android settings
      },
    );
    app.chats.addListener(_chatsChanged);
    WalkWatch.listen();
    unawaited(_startup());
    _changed();
  }

  /// Answers that opened the app, and the walk check turned back on (Android forgets it on restart).
  Future<void> _startup() async {
    try {
      await _init();
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch != null && launch.didNotificationLaunchApp) {
        final r = launch.notificationResponse;
        _handle(r?.payload, action: r?.actionId);
      }
      final walk = await WalkWatch.launchAction();
      if (walk != null) _handle(walk);
      await syncWalkCheck(app);
    } catch (e) {
      debugPrint('Notification start-up: $e');
    }
  }

  /// Turn the phone's walk check on or off to match the setting.
  static Future<String> syncWalkCheck(AppServices app) async {
    final a = app.account;
    if (!a.walkCheck || a.homeLat == null || a.homeLng == null || !app.signedIn) {
      await WalkWatch.disable();
      return 'off';
    }
    final dogs = app.pets.pets.where((p) => app.health.careTasks(p.id).any((t) => t.kind == 'walk')).map((p) => p.name).toList();
    final name = dogs.isEmpty
        ? 'your dog'
        : dogs.length == 1
        ? dogs.first
        : 'your dogs';
    return WalkWatch.enable(lat: a.homeLat!, lng: a.homeLng!, petName: name);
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
      settings: InitializationSettings(
        android: const AndroidInitializationSettings('@drawable/$_icon'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
          notificationCategories: [
            DarwinNotificationCategory(
              'care',
              actions: [
                DarwinNotificationAction.plain('done', 'Done', options: {DarwinNotificationActionOption.foreground}),
              ],
            ),
            DarwinNotificationCategory(
              'walk',
              actions: [
                DarwinNotificationAction.plain('done', 'Yes, log the walk', options: {DarwinNotificationActionOption.foreground}),
              ],
            ),
          ],
        ),
      ),
      onDidReceiveNotificationResponse: (r) => _handle(r.payload, action: r.actionId),
    );
    _ready = true;
  }

  Future<void> _askOnce() async {
    if (_asked) return;
    _asked = true;
    await _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()?.requestPermissions(alert: true, sound: true, badge: true);
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestNotificationsPermission();
    // meal and walk times should arrive on time, not up to an hour late. The system page opens once;
    // after that the Reminders screen has a row for it.
    const asked = 'pp:exactAlarmsAsked';
    if (android != null && !(app.prefs.getBool(asked) ?? false) && !(await android.canScheduleExactNotifications() ?? true)) {
      await app.prefs.setBool(asked, true);
      await android.requestExactAlarmsPermission();
    }
  }

  /// Android only: whether reminders may come at their exact time (null on other phones).
  static Future<bool?> exactAllowed() async {
    if (!supported || !Platform.isAndroid) return null;
    return FlutterLocalNotificationsPlugin().resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.canScheduleExactNotifications();
  }

  /// Opens Android's "Alarms and reminders" page for Petlee.
  static Future<void> allowExact() async {
    await FlutterLocalNotificationsPlugin().resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestExactAlarmsPermission();
  }

  static NotificationDetails _details(Alert a) => NotificationDetails(
    android: AndroidNotificationDetails(
      a.category == 'care' ? 'care' : 'reminders',
      a.category == 'care' ? 'Daily care' : 'Reminders',
      channelDescription: a.category == 'care' ? 'Meals, walks and water at the times you set' : 'Medicines, care reminders and the daily check-in',
      importance: Importance.high,
      priority: Priority.high,
      icon: _icon,
      color: _yolk,
      actions: a.category == 'care' ? const [AndroidNotificationAction('done', 'Done', showsUserInterface: true, cancelNotification: true)] : null,
      groupKey: 'petlee.${a.category ?? 'reminders'}',
      // leaves by itself once it has had its say, so it doesn't show again with the next one
      timeoutAfter: a.until?.difference(a.at).inMilliseconds,
      onlyAlertOnce: true,
    ),
    iOS: DarwinNotificationDetails(presentAlert: true, presentBanner: true, presentList: true, presentSound: true, categoryIdentifier: a.category, threadIdentifier: a.category ?? 'reminders'),
  );

  // ---------------------------------------------------------------- chat messages

  /// Whether "Messages" is on in Settings, Reminders and notifications (on unless turned off).
  bool get _messagesOn {
    final raw = app.prefs.getString('pp:${app.currentAccount.isEmpty ? 'guest' : app.currentAccount}:notifExtra');
    if (raw == null) return true;
    try {
      return (jsonDecode(raw) as Map)['messages'] as bool? ?? true;
    } catch (_) {
      return true;
    }
  }

  final _waiting = <String, List<ChatMessage>>{}; // chat id -> messages not shown yet
  Timer? _burst;
  DateTime? _lastSound;

  /// Messages that arrive together (Petlee waking up delivers everything sent while it slept)
  /// become one notification per chat, and only the first one makes a sound.
  void _incoming(ChatMessage m) {
    if (!_messagesOn) return;
    // sent long ago and only delivered now: the chat list shows it as unread, no notification
    if (DateTime.now().difference(m.at) > const Duration(minutes: 10)) return;
    (_waiting[m.chatId] ??= []).add(m);
    _burst?.cancel();
    _burst = Timer(const Duration(milliseconds: 1500), () {
      final all = Map.of(_waiting);
      _waiting.clear();
      for (final e in all.entries) {
        unawaited(_message(e.value));
      }
    });
  }

  /// "Sara Khan" / "General · DHA Dog Walkers", with the newest text ("+2 more" when there are more).
  /// One notification per chat (the newest replaces the last, quietly). Tapping opens the chat.
  Future<void> _message(List<ChatMessage> ms) async {
    final m = ms.last;
    try {
      await _init();
      await _askOnce();
      final hub = app.chats;
      if (hub.chat(m.chatId) == null) await hub.refresh();
      final uid = m.userId;
      if (uid != null) await hub.ensureProfiles({uid});
      final chat = hub.chat(m.chatId);
      final who = hub.profileOf(uid).name.isEmpty ? 'Someone' : hub.profileOf(uid).name;
      final more = ms.length > 1 ? '  (+${ms.length - 1} more)' : '';
      final text = (m.body.isNotEmpty ? m.body : (m.photo != null ? '📷 Photo' : 'New message')) + more;
      final String title, body;
      if (chat == null || chat.isDm) {
        title = who;
        body = text;
      } else {
        title = chat.isAnnounce ? '${chat.communityName} · Announcements' : '${chat.name} · ${chat.communityName}';
        body = '$who: $text';
      }
      final now = DateTime.now();
      final sound = _lastSound == null || now.difference(_lastSound!) > const Duration(seconds: 20);
      if (sound) _lastSound = now;
      await _plugin.show(
        id: m.chatId.hashCode & 0x3fffffff,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            'messages',
            'Messages',
            channelDescription: 'New messages in your chats',
            importance: Importance.high,
            priority: Priority.high,
            icon: _icon,
            color: _yolk,
            category: AndroidNotificationCategory.message,
            groupKey: 'petlee.messages',
            onlyAlertOnce: !sound,
            silent: !sound,
          ),
          iOS: DarwinNotificationDetails(presentAlert: true, presentBanner: true, presentList: true, presentSound: sound, threadIdentifier: 'chat-${m.chatId}'),
        ),
        payload: 'chat|${m.chatId}',
      );
    } catch (e) {
      debugPrint('Message notification: $e');
    }
  }

  void _chatsChanged() {
    _chatsDebounce?.cancel();
    _chatsDebounce = Timer(const Duration(seconds: 2), () => unawaited(tidyShown()));
  }

  Future<void> _reschedule() async {
    try {
      await _init();
      // only the waiting ones: a walk notice or a care question already on screen stays
      await _plugin.cancelAllPendingNotifications();
      await tidyShown();
      final alerts = plan(app, DateTime.now());
      if (alerts.isEmpty) return;
      await _askOnce();
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      final exact = android == null || (await android.canScheduleExactNotifications() ?? false);
      for (final a in alerts) {
        await _plugin.zonedSchedule(
          id: a.id,
          scheduledDate: tz.TZDateTime.from(a.at, tz.local),
          notificationDetails: _details(a),
          // on time even in battery saving when the phone allows exact alarms
          androidScheduleMode: exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
          title: a.title,
          body: a.body,
          payload: a.payload,
        );
      }
    } catch (e) {
      debugPrint('Could not schedule reminders: $e');
    }
  }

  /// Whether a notification already on the phone has had its say: [opened] means Petlee is open
  /// now (reminders that only ask to open it are done). [shown] are the payloads on screen.
  static bool stale(AppServices app, String payload, {required bool opened, Set<String> shown = const {}}) {
    final p = payload.split('|');
    final today = todayIso();
    switch (p[0]) {
      case 'care':
        if (p.length < 4) return false;
        // logged, another day, or followed by its "not logged yet" (the newer one stays)
        return p[3] != today || app.health.isCareDone(p[1], p[2]) || (p.length == 4 && shown.contains('$payload|again'));
      case 'med':
        if (p.length < 4) return false;
        final m = app.health.medicines.where((x) => x.id == p[1]).firstOrNull;
        return m == null || !m.active || p[2] != today || m.givenOn(DateTime.now()) > (int.tryParse(p[3]) ?? 0);
      case 'rem':
        final r = app.health.reminders.where((x) => x.id == p[1]).firstOrNull;
        return r == null || r.archived || p.length < 3 || p[2] != today || opened;
      case 'checkin':
        return p.length < 2 || p[1] != today || opened;
      case 'refresh':
        return opened;
      case 'chat':
        final chat = app.chats.chat(payload.substring(5));
        return chat != null && chat.unread == 0;
    }
    return false;
  }

  /// Takes notifications off the phone once they've had their say: a care task logged, a dose
  /// given, a chat read, anything from an earlier day. Otherwise they pile up, and the whole
  /// pile shows again with every new one.
  Future<void> tidyShown({bool opened = false}) async {
    if (!_ready) return;
    try {
      final active = await _plugin.getActiveNotifications();
      final shown = {for (final n in active) ?n.payload};
      for (final n in active) {
        final p = n.payload;
        if (p == null || n.id == null) continue;
        if (stale(app, p, opened: opened, shown: shown)) await _plugin.cancel(id: n.id!);
      }
    } catch (_) {
      // older phones can't list shown notifications
    }
  }
}
