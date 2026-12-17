import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../admin_api.dart';
import '../admin_widgets.dart';

/// Settings → Admin portal: today's numbers, and the way into each section.
class AdminHomeScreen extends StatefulWidget {
  const AdminHomeScreen({super.key});
  @override
  State<AdminHomeScreen> createState() => _AdminHomeScreenState();
}

class _AdminHomeScreenState extends State<AdminHomeScreen> {
  AdminStats? _stats;
  String? _problem;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = adminApi(context);
    final problem = await adminLoad(() async {
      final s = await api.stats();
      if (mounted) setState(() => _stats = s);
    });
    if (mounted) setState(() => _problem = problem);
  }

  Future<void> _open(String route, {Object? arguments}) async {
    await Navigator.pushNamed(context, route, arguments: arguments);
    if (mounted) _load(); // numbers may have changed
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final hub = context.app.chats;
    final s = _stats;
    final now = DateTime.now();
    Widget row(String icon, String title, String route, {String? subtitle, int badge = 0, Object? arguments}) => PPListRow(
          leading: PPIconBox(icon, background: c.soft, color: c.ink),
          title: title,
          subtitle: subtitle,
          chevron: badge == 0,
          trailing: badge == 0 ? null : PPBadge('$badge', background: c.clay, color: Colors.white),
          onTap: () => _open(route, arguments: arguments),
        );
    return PPSubPage(
      title: 'Admin portal',
      subtitle: 'Petlee today, ${Fmt.weekday(now)} ${now.day} ${Fmt.monthName(now.month)}',
      trailing: PPBadge(hub.isOwner ? 'Owner' : 'Admin', background: c.mossT, color: c.moss),
      gap: 12,
      children: [
        if (_problem != null) PPNotice(_problem!, kind: PPNoticeKind.sky),
        if (s == null && _problem == null)
          const AdminSpinner()
        else if (s != null) ...[
          Row(children: [
            Expanded(child: AdminStatTile(value: s.openReports, label: 'Open reports', alert: s.openReports > 0, onTap: () => _open(Routes.reviewReports))),
            const SizedBox(width: 10),
            Expanded(child: AdminStatTile(value: s.suspended, label: 'Suspended', alert: s.suspended > 0, onTap: () => _open(Routes.adminPeople, arguments: 'suspended'))),
          ]),
          Row(children: [
            Expanded(child: AdminStatTile(value: s.people, label: 'People', note: '+${s.peopleWeek} this week', onTap: () => _open(Routes.adminPeople))),
            const SizedBox(width: 10),
            Expanded(child: AdminStatTile(value: s.messagesToday, label: 'Messages today', note: '${adminNumber(s.messagesWeek)} this week')),
          ]),
          Row(children: [
            Expanded(child: AdminStatTile(value: s.communities, label: 'Communities', note: '${s.groups} groups', onTap: () => _open(Routes.adminCommunities))),
            const SizedBox(width: 10),
            Expanded(child: AdminStatTile(value: s.lost + s.breed, label: 'Posts', note: '${s.lost} lost · ${s.breed} breeding', onTap: () => _open(Routes.adminPosts))),
          ]),
        ],
        const SizedBox(height: 4),
        PPGroup(children: [
          row(PPIcons.flag, 'Reports', Routes.reviewReports, badge: s?.openReports ?? hub.openReports),
          row(PPIcons.users, 'People', Routes.adminPeople),
          row(PPIcons.chat, 'Communities', Routes.adminCommunities),
          row(PPIcons.paw, 'Posts', Routes.adminPosts, subtitle: 'Lost and found, breeding'),
        ]),
        PPGroup(children: [
          row(PPIcons.shield, 'Admins', Routes.adminTeam, subtitle: s == null ? null : '${s.admins} on the team'),
          row(PPIcons.history, 'Activity', Routes.adminActivity, subtitle: 'Everything admins did'),
        ]),
      ],
    );
  }
}
