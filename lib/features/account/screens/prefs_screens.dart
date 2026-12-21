import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../../core/avatar/avatar_catalog.dart';
import '../../community/widgets/safety.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/format.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/account_store.dart';
import '../../../data/app_services.dart';
import '../../../services/reminder_alerts.dart';
import '../../../services/walk_watch.dart';
import '../account_local.dart';
import '../cross.dart';
import 'settings_screen.dart';

// ---------------------------------------------------------------- shared bits

/// Card row with a title, a small line and a control on the right (design `.card.row`).
class _CardRow extends StatelessWidget {
  const _CardRow({required this.title, required this.subtitle, required this.trailing, this.onTap});
  final String title, subtitle;
  final Widget trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return PPCard(
      onTap: onTap,
      semanticLabel: title,
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: PPText.h4.copyWith(color: c.ink)),
            const SizedBox(height: 4),
            Text(subtitle, style: PPText.xs.copyWith(color: c.muted)),
          ]),
        ),
        const SizedBox(width: 12),
        trailing,
      ]),
    );
  }
}

/// Group row with a switch (design `li({t, s, end: tg()})`).
PPListRow _switchRow(String title, String subtitle, bool value, ValueChanged<bool> onChanged) => PPListRow(
      title: title,
      subtitle: subtitle,
      trailing: PPSwitch(value: value, onChanged: onChanged),
      onTap: () => onChanged(!value),
    );

Widget _foot(BuildContext context, String text, {double top = 16}) =>
    Padding(padding: EdgeInsets.only(top: top), child: Text(text, style: PPText.xs.copyWith(color: context.pp.muted), textAlign: TextAlign.center));

// ---------------------------------------------------------------- notifications (design 58)
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  /// Preferences AccountStore has no fields for yet, kept on this phone per account.
  String get _key => 'pp:${context.appRead.currentAccount.isEmpty ? 'guest' : context.appRead.currentAccount}:notifExtra';

  Map<String, dynamic> _extra(AppServices app) {
    final raw = app.prefs.getString(_key);
    if (raw == null) return {};
    try {
      return (jsonDecode(raw) as Map).cast<String, dynamic>();
    } catch (_) {
      return {};
    }
  }

  void _setExtra(String k, bool v) {
    final app = context.appRead;
    final m = _extra(app)..[k] = v;
    app.prefs.setString(_key, jsonEncode(m));
    setState(() {});
  }

  /// Android: whether reminders may come at their exact time (null elsewhere or not known yet).
  bool? _exact;

  @override
  void initState() {
    super.initState();
    _checkExact();
  }

  Future<void> _checkExact() async {
    final v = await ReminderAlerts.exactAllowed();
    if (mounted && v != _exact) setState(() => _exact = v);
  }

  Future<void> _pickTime(BuildContext context, String current, String help, void Function(String hhmm) save) async {
    final p = current.split(':');
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: int.tryParse(p.first) ?? 9, minute: p.length > 1 ? int.tryParse(p[1]) ?? 0 : 0),
      helpText: help,
    );
    if (t != null) save('${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
  }

  /// Whether [hhmm] falls in the quiet hours (when they are on).
  static bool _inQuiet(AccountStore a, String hhmm) {
    int m(String x) {
      final p = x.split(':');
      return (int.tryParse(p[0]) ?? 0) * 60 + (p.length > 1 ? int.tryParse(p[1]) ?? 0 : 0);
    }

    if (!a.quietHours) return false;
    final t = m(hhmm), f = m(a.quietFrom), to = m(a.quietTo);
    if (f == to) return false;
    return f < to ? t >= f && t < to : t >= f || t < to;
  }

  Widget _timePill(BuildContext context, String hhmm, {String? label}) {
    final c = context.pp;
    return Container(
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 15),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(999), border: Border.all(color: c.line)),
      child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
        PPIcon(PPIcons.clock, size: 16, color: c.ink),
        const SizedBox(width: 6),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label == null ? time12(hhmm) : '$label ${time12(hhmm)}', style: PPText.text(13.5, weight: 600, color: c.ink)),
          ),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final a = app.account;
    final extra = _extra(app);
    bool x(String k, bool d) => extra[k] as bool? ?? d;
    final miles = app.region.distanceUnit == 'mi';
    return PPSubPage(
      title: 'Reminders and notifications',
      gap: 0,
      children: [
        Text('Choose what Petlee reminds you about.', style: PPText.p.copyWith(color: c.ink2)),
        const SizedBox(height: 16),
        PPEnter(
          child: PPGroup(inset: 14, children: [
            _switchRow('Medicines and vaccines', 'On the day they are due', a.notifyReminders, (v) => a.set((s) => s.notifyReminders = v)),
            _switchRow('Daily check-in', 'A 30-second health check every day', a.notifyDailyCheckIn, (v) => a.set((s) => s.notifyDailyCheckIn = v)),
            _switchRow('Meals, walks and water', 'At the times on the daily care list, with a Done button', a.notifyCare, (v) => a.set((s) => s.notifyCare = v)),
            _switchRow('Lost pets near you', 'Within ${miles ? '2 miles' : '3 km'}', a.notifyCommunity, (v) => a.set((s) => s.notifyCommunity = v)),
            _switchRow('Messages', 'Replies and new messages', x('messages', true), (v) => _setExtra('messages', v)),
          ]),
        ),
        const SizedBox(height: 10),
        PPEnter(
          index: 1,
          child: _CardRow(
            title: 'Check-in time',
            subtitle: _inQuiet(a, a.checkInTime) ? 'This is in your quiet hours, so it won’t come. Pick another time.' : 'We nudge you at this time',
            onTap: () => _pickTime(context, a.checkInTime, 'Daily check-in time', (v) => a.set((s) => s.checkInTime = v)),
            trailing: _timePill(context, a.checkInTime),
          ),
        ),
        const SizedBox(height: 10),
        PPEnter(
          index: 1,
          child: _CardRow(
            title: 'Reminder time',
            subtitle: 'For reminders and vaccines on their day, and medicines without a set time',
            onTap: () => _pickTime(context, a.reminderTime, 'Reminder time', (v) => a.set((s) => s.reminderTime = v)),
            trailing: _timePill(context, a.reminderTime),
          ),
        ),
        const SizedBox(height: 10),
        PPEnter(
          index: 2,
          child: _CardRow(
            title: 'Quiet hours',
            subtitle: a.quietHours
                ? '${time12(a.quietFrom)} – ${time12(a.quietTo)}. No notifications then, except medicine doses at their set time'
                : 'Off. Notifications can come at any time',
            onTap: () => a.set((s) => s.quietHours = !s.quietHours),
            trailing: PPSwitch(value: a.quietHours, onChanged: (v) => a.set((s) => s.quietHours = v)),
          ),
        ),
        if (a.quietHours) ...[
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: GestureDetector(
                onTap: () => _pickTime(context, a.quietFrom, 'Quiet hours start', (v) => a.set((s) => s.quietFrom = v)),
                child: _timePill(context, a.quietFrom, label: 'From'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: GestureDetector(
                onTap: () => _pickTime(context, a.quietTo, 'Quiet hours end', (v) => a.set((s) => s.quietTo = v)),
                child: _timePill(context, a.quietTo, label: 'To'),
              ),
            ),
          ]),
        ],
        if (_exact == false) ...[
          const SizedBox(height: 10),
          _CardRow(
            title: 'On-time reminders',
            subtitle: 'Android may send reminders late or several at once. Tap to allow exact times for Petlee.',
            onTap: () async {
              await ReminderAlerts.allowExact();
              await _checkExact();
            },
            trailing: PPIcon(PPIcons.chev, size: 16, color: c.muted),
          ),
        ],
        const SizedBox(height: 10),
        PPEnter(
          index: 3,
          child: _CardRow(
            title: 'Walk check',
            subtitle: a.walkCheck ? 'On. When you come home from a walk, we ask if ${_dogName(app)} came too' : 'When you come home from a walk, ask if ${_dogName(app)} came too',
            onTap: () => _setWalkCheck(context, !a.walkCheck),
            trailing: PPSwitch(value: a.walkCheck, onChanged: (v) => _setWalkCheck(context, v)),
          ),
        ),
        if (a.walkCheck) ...[
          const SizedBox(height: 10),
          _CardRow(
            title: 'Home',
            subtitle: 'Saved. Tap to use where you are now',
            onTap: () => _setHome(context),
            trailing: PPIcon(PPIcons.chev, size: 16, color: c.muted),
          ),
        ],
      ],
    );
  }

  String _dogName(AppServices app) {
    final dogs = app.pets.pets.where((p) => app.health.careTasks(p.id).any((t) => t.kind == 'walk')).map((p) => p.name).toList();
    return dogs.isEmpty ? 'your dog' : dogs.length == 1 ? dogs.first : 'your dogs';
  }

  /// Walk check on: explain, save this spot as home, ask for location (all the time) and motion.
  Future<void> _setWalkCheck(BuildContext context, bool on) async {
    final app = context.appRead;
    if (!on) {
      app.account.set((s) => s.walkCheck = false);
      await ReminderAlerts.syncWalkCheck(app);
      return;
    }
    final ok = await confirmPP(
      context,
      title: 'Turn on walk check?',
      message: 'Petlee saves where you are now as home. When you leave and come back, it checks if you walked and asks if ${_dogName(app)} came too, so walks get logged.\n\nYour phone will ask to use your location all the time and your motion.',
      confirm: 'I’m at home, turn it on',
    );
    if (!ok || !context.mounted) return;
    await _setHome(context, turnOn: true);
  }

  Future<void> _setHome(BuildContext context, {bool turnOn = false}) async {
    final app = context.appRead;
    final here = await WalkWatch.here();
    if (!context.mounted) return;
    if (here == null) {
      toastPP(context, 'Allow location for Petlee in your phone’s Settings, then try again');
      return;
    }
    app.account.set((s) {
      s.homeLat = here.lat;
      s.homeLng = here.lng;
      if (turnOn) s.walkCheck = true;
    });
    final r = await ReminderAlerts.syncWalkCheck(app);
    if (!context.mounted) return;
    if (r == 'ok') {
      toastPP(context, turnOn ? 'Walk check is on' : 'Home updated');
    } else {
      app.account.set((s) => s.walkCheck = false);
      await ReminderAlerts.syncWalkCheck(app);
      if (!context.mounted) return;
      toastPP(context, r == 'denied' ? 'Set Petlee’s location to “Always” in your phone’s Settings to use walk check' : 'Walk check isn’t available on this phone');
    }
  }
}

// ---------------------------------------------------------------- AI (on-device only, design 59)
class AiSettingsScreen extends StatelessWidget {
  const AiSettingsScreen({super.key});

  Future<void> _clear(BuildContext context) async {
    final ok = await confirmPP(context, title: 'Clear AI history?', message: 'Past symptom checks and what the AI remembered are removed from this phone.', confirm: 'Clear history', danger: true);
    if (!ok || !context.mounted) return;
    await context.appRead.clearAiHistory();
    if (context.mounted) toastPP(context, 'AI history cleared');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final a = app.account;
    final facts = [for (final p in app.pets.pets) for (final f in app.ai.memory(p.id)) (p.id, p.name, f)];
    String title(String pet, String fact) => fact.toLowerCase().startsWith(pet.toLowerCase()) ? fact : '$pet: ${fact.isEmpty ? fact : fact[0].toLowerCase() + fact.substring(1)}';
    return PPSubPage(
      title: 'Petlee AI',
      gap: 0,
      children: [
        PPEnter(
          index: 1,
          child: _CardRow(
            title: 'AI memory',
            subtitle: 'Remember facts from chats, like allergies',
            onTap: () => a.set((x) => x.aiMemory = !x.aiMemory),
            trailing: PPSwitch(value: a.aiMemory, onChanged: (v) => a.set((x) => x.aiMemory = v)),
          ),
        ),
        const SizedBox(height: 26),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Expanded(child: Text('What it remembers', style: PPText.h3.copyWith(color: c.ink))),
            Text('${facts.length} ${facts.length == 1 ? 'fact' : 'facts'}', style: PPText.xs.copyWith(color: c.muted)),
          ]),
        ),
        const SizedBox(height: 12),
        PPEnter(
          index: 2,
          child: facts.isEmpty
              ? PPCard(child: const PPEmpty('Nothing yet. Facts you mention in chats show up here.'))
              : PPGroup(inset: 14, children: [
                  for (final f in facts)
                    PPListRow(
                      title: title(f.$2, f.$3),
                      subtitle: 'From a chat about ${f.$2}',
                      trailing: PPIconButton(PPIcons.x, label: 'Forget "${f.$3}"', background: Colors.transparent, color: c.ink2, iconSize: 18, size: 36, onTap: () => app.ai.forget(f.$1, f.$3)),
                    ),
                ]),
        ),
        const SizedBox(height: 16),
        PPButton('Clear AI history', kind: PPButtonKind.danger, icon: PPIcons.trash, height: 44, onTap: () => _clear(context)),
      ],
    );
  }
}

// ---------------------------------------------------------------- region and units (design 60)
class RegionScreen extends StatelessWidget {
  const RegionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final a = app.account;
    final regions = app.content.regions;
    return PPSubPage(
      title: 'Units and region',
      gap: 0,
      children: [
        Padding(padding: const EdgeInsets.fromLTRB(2, 0, 2, 8), child: Text('Weight unit', style: PPText.label.copyWith(color: c.ink2))),
        PPSegmented<String>(options: const [('kg', 'Kilograms (kg)'), ('lb', 'Pounds (lb)')], value: a.weightUnit, onChanged: (v) => a.set((x) => x.weightUnit = v)),
        const SizedBox(height: 16),
        Text('Region sets your currency, prices and the poison helplines in SOS.', style: PPText.sm.copyWith(color: c.ink2)),
        const SizedBox(height: 12),
        PPEnter(
          child: PPGroup(children: [
            for (final r in regions)
              PPListRow(
                leading: Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: c.soft, borderRadius: BorderRadius.circular(12)),
                  child: Text(r.code == 'UK' ? 'GB' : r.code, style: PPText.text(12.5, weight: 800, color: c.ink).copyWith(letterSpacing: .25)),
                ),
                title: r.name,
                subtitle: '${r.currency} · ${Fmt.currencySymbol(r.currency).trim()} · ${r.distanceUnit == 'mi' ? 'miles' : r.distanceUnit}',
                trailing: a.region == r.code
                    ? Container(width: 26, height: 26, decoration: BoxDecoration(color: c.btn, shape: BoxShape.circle), child: Center(child: PPIcon(PPIcons.check, size: 14, color: c.btnFg)))
                    : Container(width: 26, height: 26, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: c.line2, width: 2))),
                onTap: () => a.set((x) => x.region = r.code),
              ),
          ]),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- privacy and data (design 61)
class PrivacyScreen extends StatefulWidget {
  const PrivacyScreen({super.key});
  @override
  State<PrivacyScreen> createState() => _PrivacyScreenState();
}

class _PrivacyScreenState extends State<PrivacyScreen> {
  bool _exporting = false;

  Future<void> _export() async {
    setState(() => _exporting = true);
    final app = context.appRead;
    final data = <String, dynamic>{
      'app': 'Petlee',
      'exported': DateTime.now().toIso8601String(),
      'account': app.currentAccount,
      for (final s in app.stores) s.storeKey: s.toJson(),
      'accountExtras': AccountLocal.of(app).toJson(),
    };
    final json = const JsonEncoder.withIndent('  ').convert(data);
    try {
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/petlee-export.json');
      await f.writeAsString(json);
      await SharePlus.instance.share(ShareParams(files: [XFile(f.path, mimeType: 'application/json')], subject: 'My Petlee data', title: 'My Petlee data'));
    } catch (_) {
      await SharePlus.instance.share(ShareParams(text: json, subject: 'My Petlee data'));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  static String _plural(int n, String one, [String? many]) => '$n ${n == 1 ? one : (many ?? '${one}s')}';

  /// Counts of what is stored on this phone, for the summary list.
  List<(String, String)> _summary(AppServices app) {
    final pets = app.pets.pets;
    var logs = 0, files = 0, bytes = 0;
    final now = DateTime.now();
    void file(String? path) {
      if (path == null || isAppPicture(path)) return;
      final f = File(path);
      if (!f.existsSync()) return;
      files++;
      bytes += f.lengthSync();
    }

    for (final p in pets) {
      logs += app.health.logs(p.id).length + app.health.weights(p.id).length;
      for (var d = 0; d < 90; d++) {
        logs += app.health.eventsOn(p.id, now.subtract(Duration(days: d))).length;
      }
      file(p.photoPath);
      for (final doc in app.health.documentsFor(p.id)) {
        if (doc.path == null) {
          files++;
        } else {
          file(doc.path);
        }
      }
    }
    final mb = bytes / (1024 * 1024);
    return [
      ('Pets and profiles', _plural(pets.length, 'pet')),
      ('Health logs', _plural(logs, 'entry', 'entries')),
      ('Money', _plural(app.money.expenses.length, 'expense')),
      ('Photos and documents', '${_plural(files, 'file')}${bytes > 0 ? ' · ${mb < 1 ? '<1' : mb.round()} MB' : ''}'),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    return PPSubPage(
      title: 'Privacy and data',
      gap: 0,
      children: [
        PPEnter(
          child: PPCard(
            color: c.mossT,
            radius: 26,
            padding: const EdgeInsets.all(20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              PPIconBox(PPIcons.lock, background: c.surface, color: c.moss),
              const SizedBox(height: 12),
              Text('Your data is safe with you.', style: PPText.d3.copyWith(color: c.ink)),
              const SizedBox(height: 8),
              Text('It is saved to your account, only you can see it, and Petlee never sells or shares it.', style: PPText.sm.copyWith(color: c.ink2)),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        PPEnter(
          index: 1,
          child: PPGroup(inset: 14, children: [
            for (final (t, s) in _summary(app)) PPListRow(title: t, titleStyle: PPText.text(15, weight: 500, color: c.ink), trailing: Text(s)),
          ]),
        ),
        const SizedBox(height: 12),
        PPGroup(inset: 14, children: [
          PPListRow(title: 'Community rules', titleStyle: PPText.text(15, weight: 500, color: c.ink), chevron: true, onTap: () => CommunitySafety.showRules(context)),
          PPListRow(
            title: 'Blocked people',
            titleStyle: PPText.text(15, weight: 500, color: c.ink),
            trailing: Text('${app.community.blocked.length}'),
            chevron: true,
            onTap: () => CommunitySafety.showBlocked(context),
          ),
        ]),
        const SizedBox(height: 12),
        PPButton(
          _exporting ? 'Preparing…' : 'Export my data',
          kind: PPButtonKind.outline,
          icon: PPIcons.download,
          onTap: _exporting ? null : _export,
        ),
        _foot(context, 'A JSON file with your pets, logs, bills and settings.', top: 8),
        const SizedBox(height: 20),
        PPButton('Delete account and all data', kind: PPButtonKind.danger, icon: PPIcons.trash, onTap: () => deleteAccountFlow(context)),
      ],
    );
  }
}
