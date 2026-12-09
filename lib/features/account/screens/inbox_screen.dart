import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/repo.dart';
import '../account_local.dart';
import '../cross.dart';

class _Note {
  const _Note({required this.id, required this.title, required this.text, required this.when, required this.icon, required this.color, this.route, this.args});
  final String id;
  final String title;
  final String text;
  final DateTime when;
  final String icon;
  final Color color;
  final String? route;
  final Object? args;
}

/// Notifications inbox, built on the device from pets, reminders, family and Plus.
class InboxScreen extends StatelessWidget {
  const InboxScreen({super.key});

  static DateTime? _nextAnniversary(DateTime? d) {
    if (d == null) return null;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    var next = DateTime(now.year, d.month, d.day);
    if (next.isBefore(today)) next = DateTime(now.year + 1, d.month, d.day);
    return next;
  }

  static (String, Color) _remIcon(BuildContext context, String kind) {
    final c = context.pp;
    return switch (kind) {
      'nail' => (PPIcons.scissors, c.amber),
      'flea' => (PPIcons.shield, c.sage),
      'vaccine' => (PPIcons.syringe, c.sky),
      'heartworm' => (PPIcons.heart, c.clay),
      'worm' || 'med' => (PPIcons.pill, c.clay),
      'dental' => (PPIcons.brush, c.sky),
      'checkup' => (PPIcons.cal, c.moss),
      _ => (PPIcons.bell, c.amber),
    };
  }

  static String _lower(String t) => t.isEmpty ? t : t[0].toLowerCase() + t.substring(1);

  List<_Note> _build(BuildContext context, AppServices app, AccountLocal local) {
    final c = context.pp;
    final a = app.account;
    final now = DateTime.now();
    final out = <_Note>[];
    for (final p in app.pets.pets) {
      for (final r in app.health.upcoming(p.id, limit: 3)) {
        final days = Fmt.daysUntil(r.due);
        if (days > 14) continue;
        final (icon, color) = _remIcon(context, r.kind);
        out.add(
          _Note(
            id: 'rem:${r.id}:${isoDate(r.due)}',
            title: days < 0 ? "${p.name}'s ${_lower(r.title)} is overdue" : '${r.title} for ${p.name}',
            text: days < 0
                ? 'It was due ${days == -1 ? 'yesterday' : '${-days} days ago'}. Mark it done or move it.'
                : 'Due ${days == 0
                      ? 'today'
                      : days == 1
                      ? 'tomorrow'
                      : '${Fmt.weekday(r.due)}, ${Fmt.date(r.due)}'}',
            when: days <= 0 ? now.subtract(const Duration(minutes: 30)) : now.subtract(Duration(hours: 14 - days.clamp(0, 13))),
            icon: icon,
            color: color,
            route: Routes.reminder,
            args: r.id,
          ),
        );
      }
      final bday = _nextAnniversary(p.birthday);
      if (bday != null && Fmt.daysUntil(bday) <= 14) {
        final age = bday.year - p.birthday!.year;
        out.add(
          _Note(
            id: 'bday:${p.id}:${bday.year}',
            title: Fmt.daysUntil(bday) == 0 ? 'Happy birthday, ${p.name}!' : "${p.name}'s birthday is coming",
            text: '${p.name} turns $age on ${Fmt.date(bday)}',
            when: now.subtract(const Duration(hours: 3)),
            icon: PPIcons.gift,
            color: c.clay,
          ),
        );
      }
      final gotcha = _nextAnniversary(p.gotchaDay);
      if (gotcha != null && Fmt.daysUntil(gotcha) <= 21) {
        final years = gotcha.year - p.gotchaDay!.year;
        out.add(
          _Note(
            id: 'gotcha:${p.id}:${gotcha.year}',
            title: Fmt.daysUntil(gotcha) == 0 ? "Happy gotcha day, ${p.name}!" : "${p.name}'s gotcha day is coming",
            text: '$years ${years == 1 ? 'year' : 'years'} together on ${Fmt.date(gotcha)}',
            when: now.subtract(const Duration(hours: 20)),
            icon: PPIcons.gift,
            color: c.clay,
          ),
        );
      }
    }
    if (a.notifyDailyCheckIn && app.pets.active != null) {
      out.add(
        _Note(
          id: 'checkin:${todayIso()}',
          title: "Time for ${app.pets.active!.name}'s check-in",
          text: 'Thirty seconds: appetite, energy, water and poop.',
          when: now.subtract(const Duration(hours: 1)),
          icon: PPIcons.pulse,
          color: c.amber,
          route: Routes.healthLog,
        ),
      );
    }
    final unread = app.unreadMessageCount;
    if (unread > 0) {
      out.add(
        _Note(
          id: 'msg:$unread:${todayIso()}',
          title: unread == 1 ? 'You have a new message' : 'You have $unread new messages',
          text: 'Tap to read and reply.',
          when: now.subtract(const Duration(minutes: 45)),
          icon: PPIcons.chat,
          color: c.sky,
          route: Routes.messages,
        ),
      );
    }
    for (final m in local.family.where((m) => now.difference(m.since).inDays < 7)) {
      out.add(
        _Note(
          id: 'fam-join:${m.id}',
          title: '${m.name.split(' ').first} was added',
          text: 'They can pick their name when doing check-ins.',
          when: m.since,
          icon: PPIcons.users,
          color: c.sage,
          route: Routes.family,
        ),
      );
    }
    out.sort((x, y) => y.when.compareTo(x.when));
    return out;
  }

  /// "30 min ago", "1 h ago", "2 days ago" (design copy).
  static String _ago(DateTime d) {
    final m = DateTime.now().difference(d).inMinutes;
    if (m < 1) return 'Just now';
    if (m < 60) return '$m min ago';
    if (m < 60 * 24) return '${m ~/ 60} h ago';
    final days = m ~/ (60 * 24);
    return days == 1 ? 'Yesterday' : (days < 7 ? '$days days ago' : Fmt.date(d));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final local = AccountLocal.of(app);
    return ListenableBuilder(
      listenable: local,
      builder: (context, _) {
        final notes = _build(context, app, local);
        final unread = notes.where((n) => !local.readInbox.contains(n.id)).toList();
        final now = DateTime.now();
        bool today(_Note n) => n.when.year == now.year && n.when.month == now.month && n.when.day == now.day;
        final todays = notes.where(today).toList(), earlier = notes.where((n) => !today(n)).toList();

        Widget row(_Note n) {
          final read = local.readInbox.contains(n.id);
          return PPTap(
            onTap: () {
              local.markRead([n.id]);
              if (n.route != null) Navigator.pushNamed(context, n.route!, arguments: n.args);
            },
            semanticLabel: '${n.title}${read ? '' : ', unread'}',
            child: Container(
              constraints: const BoxConstraints(minHeight: 60),
              padding: const EdgeInsets.symmetric(vertical: 13),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: PPIconBox(n.icon, background: c.soft, color: n.color),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(n.title, style: PPText.text(15, weight: 600, color: c.ink).copyWith(letterSpacing: -.15)),
                          const SizedBox(height: 2),
                          Text(n.text, style: PPText.text(12.5, height: 16.9, color: c.muted)),
                          const SizedBox(height: 4),
                          Text(_ago(n.when), style: PPText.text(11.5, color: c.muted)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Align(
                      alignment: Alignment.topCenter,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Container(
                          width: 9,
                          height: 9,
                          decoration: BoxDecoration(color: read ? Colors.transparent : c.clay, shape: BoxShape.circle),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        Widget eyebrow(String t, double top) => Padding(
          padding: EdgeInsets.fromLTRB(2, top, 2, 10),
          child: Text(t, style: PPText.eyebrow.copyWith(color: c.muted)),
        );

        return PPSubPage(
          title: 'Notifications',
          subtitle: unread.isEmpty ? null : '${unread.length} new',
          gap: 0,
          trailing: unread.isEmpty
              ? null
              : PPIconButton(
                  PPIcons.check,
                  label: 'Mark all as read',
                  onTap: () {
                    local.markRead(notes.map((n) => n.id));
                    toastPP(context, 'All marked as read');
                  },
                ),
          children: [
            if (notes.isEmpty) PPCard(child: const PPEmpty("You're all caught up.")),
            if (todays.isNotEmpty) ...[
              eyebrow('TODAY', 6),
              PPEnter(child: PPGroup(children: [for (final n in todays) row(n)])),
            ],
            if (earlier.isNotEmpty) ...[
              eyebrow('EARLIER', todays.isEmpty ? 6 : 22),
              PPEnter(index: 1, child: PPGroup(children: [for (final n in earlier) row(n)])),
            ],
            const SizedBox(height: 16),
            PPEnter(
              index: 2,
              child: PPGroup(
                children: [
                  PPListRow(
                    leading: PPIconBox(PPIcons.sliders, background: c.soft, color: c.ink),
                    title: 'Notification settings',
                    chevron: true,
                    onTap: () => Navigator.pushNamed(context, Routes.notifications),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
