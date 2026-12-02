import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/repo.dart';
import '../account_local.dart';
import '../cross.dart';
import '../widgets/account_widgets.dart';

class _Note {
  const _Note({required this.id, required this.title, required this.text, required this.when, required this.icon, required this.kind, this.route, this.args});
  final String id;
  final String title;
  final String text;
  final DateTime when;
  final String icon;
  final String kind; // health | pet | money | family | community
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

  List<_Note> _build(AppServices app, AccountLocal local) {
    final a = app.account;
    final now = DateTime.now();
    final out = <_Note>[];
    for (final p in app.pets.pets) {
      for (final r in app.upcomingFor(p.id, limit: 3)) {
        final days = Fmt.daysUntil(r.due);
        if (days > 14) continue;
        out.add(
          _Note(
            id: 'rem:${r.id}:${isoDate(r.due)}',
            title: days < 0 ? '${p.name}: ${r.title} is overdue' : '${p.name}: ${r.title}',
            text: days < 0 ? 'It was due ${Fmt.dayLabel(r.due)}. Tap to mark it done or move it.' : 'Due ${Fmt.dayLabel(r.due).toLowerCase() == 'today' ? 'today' : Fmt.dayLabel(r.due)}.',
            when: days <= 0 ? now.subtract(const Duration(minutes: 30)) : now.subtract(Duration(hours: 14 - days.clamp(0, 13))),
            icon: r.icon,
            kind: 'health',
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
            title: Fmt.daysUntil(bday) == 0 ? 'Happy birthday, ${p.name}!' : "${p.name}'s birthday is coming up",
            text: '${p.name} turns $age on ${Fmt.date(bday)}.',
            when: now.subtract(const Duration(hours: 3)),
            icon: PPIcons.cake,
            kind: 'pet',
          ),
        );
      }
      final gotcha = _nextAnniversary(p.gotchaDay);
      if (gotcha != null && Fmt.daysUntil(gotcha) <= 21) {
        final years = gotcha.year - p.gotchaDay!.year;
        out.add(
          _Note(
            id: 'gotcha:${p.id}:${gotcha.year}',
            title: "${p.name}'s gotcha day",
            text: '$years ${years == 1 ? 'year' : 'years'} together on ${Fmt.date(gotcha)}.',
            when: now.subtract(const Duration(hours: 20)),
            icon: PPIcons.heart,
            kind: 'pet',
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
          kind: 'health',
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
          icon: PPIcons.msg,
          kind: 'community',
          route: Routes.messages,
        ),
      );
    }
    for (final m in local.family) {
      if (m.status == 'pending') {
        out.add(
          _Note(
            id: 'fam-wait:${m.id}',
            title: 'Invite sent to ${m.name.split(' ').first}',
            text: 'Waiting for them to join.',
            when: m.since,
            icon: PPIcons.users,
            kind: 'family',
            route: Routes.family,
          ),
        );
      } else if (now.difference(m.since).inDays < 7) {
        out.add(
          _Note(
            id: 'fam-join:${m.id}',
            title: '${m.name.split(' ').first} joined your family',
            text: 'They can now see your pets and reminders.',
            when: m.since,
            icon: PPIcons.users,
            kind: 'family',
            route: Routes.family,
          ),
        );
      }
    }
    if (a.plusUntil != null) {
      final days = Fmt.daysUntil(a.plusUntil!);
      if (a.plusStatus == 'active' && days <= 7 && days >= 0) {
        out.add(
          _Note(
            id: 'plus-renew:${isoDate(a.plusUntil!)}',
            title: 'Plus renews ${Fmt.dayLabel(a.plusUntil!)}',
            text: 'Nothing to do. Cancel any time in Settings.',
            when: now.subtract(const Duration(hours: 5)),
            icon: PPIcons.star,
            kind: 'money',
            route: Routes.plus,
          ),
        );
      } else if (a.plusStatus == 'cancelled' && days >= 0) {
        out.add(
          _Note(
            id: 'plus-end:${isoDate(a.plusUntil!)}',
            title: 'Plus ends ${Fmt.date(a.plusUntil!)}',
            text: 'Turn renewal back on to keep family sharing for 5.',
            when: now.subtract(const Duration(hours: 6)),
            icon: PPIcons.star,
            kind: 'money',
            route: Routes.plus,
          ),
        );
      }
    }
    out.sort((x, y) => y.when.compareTo(x.when));
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final local = AccountLocal.of(app);
    return ListenableBuilder(
      listenable: local,
      builder: (context, _) {
        final notes = _build(app, local);
        final unread = notes.where((n) => !local.readInbox.contains(n.id)).toList();
        (Color, Color) tone(String kind) => switch (kind) {
          'health' => (c.tanSoft, c.tanText),
          'pet' => (c.leafSoft, c.leaf),
          'family' => (c.leafSoft, c.leaf),
          'money' => (c.amberSoft, c.amberText),
          _ => (c.soft, c.ink2),
        };
        return PPSubPage(
          title: 'Notifications',
          subtitle: unread.isEmpty ? null : '${unread.length} new',
          trailing: unread.isEmpty
              ? null
              : PPTap(
                  onTap: () => local.markRead(notes.map((n) => n.id)),
                  semanticLabel: 'Mark all read',
                  child: SizedBox(
                    width: 44,
                    child: Center(child: PPIcon(PPIcons.check, size: 20, color: c.ink)),
                  ),
                ),
          children: [
            if (notes.isEmpty)
              PPEnter(child: PPCard(child: const PPEmpty("You're all caught up.")))
            else
              PPEnter(
                child: RowsCard(
                  children: [
                    for (final (i, n) in notes.indexed)
                      PPListRow(
                        divider: i > 0,
                        leading: PPIconBox(n.icon, background: tone(n.kind).$1, color: tone(n.kind).$2, size: 40),
                        title: n.title,
                        titleStyle: PPText.text(16, weight: local.readInbox.contains(n.id) ? 600 : 800, height: 21, color: c.ink),
                        subtitle: '${n.text}  ·  ${Fmt.ago(n.when)}',
                        trailing: local.readInbox.contains(n.id)
                            ? null
                            : Semantics(
                                label: 'Unread',
                                child: Container(
                                  width: 9,
                                  height: 9,
                                  decoration: BoxDecoration(color: c.tan, shape: BoxShape.circle),
                                ),
                              ),
                        onTap: () {
                          local.markRead([n.id]);
                          if (n.route != null) Navigator.pushNamed(context, n.route!, arguments: n.args);
                        },
                      ),
                  ],
                ),
              ),
            if (unread.isNotEmpty)
              PPEnter(
                index: 1,
                child: PPButton('Mark all read', kind: PPButtonKind.secondary, height: 48, onTap: () => local.markRead(notes.map((n) => n.id))),
              ),
            PPEnter(
              index: 2,
              child: PPListRow(
                divider: false,
                leading: PPIconBox(PPIcons.gear, background: c.surface, color: c.ink2, size: 36, radius: 11, iconSize: 18),
                title: 'Notification settings',
                chevron: true,
                onTap: () => Navigator.pushNamed(context, Routes.notifications),
              ),
            ),
          ],
        );
      },
    );
  }
}
