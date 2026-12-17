import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../chat/chat_widgets.dart';
import '../admin_api.dart';
import '../admin_widgets.dart';

/// Every community, even private ones: owner, size, groups and open reports.
class AdminCommunitiesScreen extends StatefulWidget {
  const AdminCommunitiesScreen({super.key});
  @override
  State<AdminCommunitiesScreen> createState() => _AdminCommunitiesScreenState();
}

class _AdminCommunitiesScreenState extends State<AdminCommunitiesScreen> {
  final _q = TextEditingController();
  List<AdminCommunity>? _list;
  String? _problem;
  Timer? _debounce;
  int _asked = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final ask = ++_asked;
    final api = adminApi(context);
    List<AdminCommunity>? found;
    final problem = await adminLoad(() async => found = await api.communities(_q.text));
    if (!mounted || ask != _asked) return;
    setState(() {
      _problem = problem;
      if (found != null) _list = found;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return PPSubPage(
      title: 'Communities',
      gap: 12,
      children: [
        PPField(
          icon: PPIcons.search,
          controller: _q,
          hint: 'Search communities',
          onChanged: (_) {
            _debounce?.cancel();
            _debounce = Timer(const Duration(milliseconds: 350), _load);
          },
        ),
        AdminLoad<AdminCommunity>(
          data: _list,
          problem: _problem,
          empty: 'No communities.',
          builder: (list) => PPCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(children: [
              for (final x in list)
                ChatRow(
                  avatar: ChatAvatar(name: x.name, square: true),
                  title: x.name,
                  subtitle: '${x.isPublic ? 'Public' : 'Private'} · ${x.members} member${x.members == 1 ? '' : 's'} · ${x.owner.isEmpty ? 'no owner' : x.owner}',
                  trailing: x.openReports > 0 ? PPBadge('${x.openReports}', background: c.clay, color: Colors.white) : PPIcon(PPIcons.chev, size: 18, color: c.muted),
                  onTap: () async {
                    await Navigator.pushNamed(context, Routes.adminCommunity, arguments: x);
                    _load();
                  },
                ),
              if (list.length >= 200) const AdminMoreNote('Showing the newest 200. Search to find others.'),
            ]),
          ),
        ),
      ],
    );
  }
}

/// One community: its groups with members and messages; delete a group or the whole community.
class AdminCommunityScreen extends StatefulWidget {
  const AdminCommunityScreen({super.key});
  @override
  State<AdminCommunityScreen> createState() => _AdminCommunityScreenState();
}

class _AdminCommunityScreenState extends State<AdminCommunityScreen> {
  AdminCommunity? _c;
  List<AdminGroup>? _groups;
  String? _problem;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    _c = ModalRoute.of(context)?.settings.arguments as AdminCommunity?;
    _load();
  }

  Future<void> _load() async {
    final x = _c;
    if (x == null) return;
    final api = adminApi(context);
    final problem = await adminLoad(() async {
      final g = await api.groups(x.id);
      if (mounted) setState(() => _groups = g);
    });
    if (mounted) setState(() => _problem = problem);
  }

  Future<void> _deleteGroup(AdminGroup g) async {
    if (!await confirmPP(context, title: 'Delete ${g.name}?', message: 'The group and all its ${g.messages} messages are deleted for everyone. This can\'t be undone.', confirm: 'Delete', danger: true)) return;
    if (!mounted) return;
    final api = adminApi(context);
    if (await chatTry(context, () => api.deleteGroup(g.id), done: 'Group deleted')) _load();
  }

  Future<void> _deleteCommunity(AdminCommunity x) async {
    if (!await confirmPP(context, title: 'Delete ${x.name}?', message: 'The community, its groups and all their messages are deleted for all ${x.members} members. This can\'t be undone.', confirm: 'Delete', danger: true)) return;
    if (!mounted) return;
    final api = adminApi(context);
    final nav = Navigator.of(context);
    if (await chatTry(context, () => api.deleteCommunity(x.id), done: '${x.name} deleted')) nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final x = _c;
    if (x == null) return const PPSubPage(title: 'Community', children: []);
    return PPSubPage(
      title: x.name,
      subtitle: '${x.owner.isEmpty ? 'No owner' : 'Owner: ${x.owner}'} · ${x.isPublic ? 'Public' : 'Private'}${x.created == null ? '' : ' · since ${Fmt.date(x.created!, withYear: true)}'}',
      gap: 12,
      children: [
        if (x.openReports > 0) PPNotice('${x.openReports} open report${x.openReports == 1 ? '' : 's'} about this community, its groups or messages. See Reports.', kind: PPNoticeKind.clay, icon: PPIcons.flag),
        AdminLoad<AdminGroup>(
          data: _groups,
          problem: _problem,
          empty: 'No groups.',
          builder: (list) => PPCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(children: [
              for (final g in list)
                ChatRow(
                  avatar: ChatAvatar(name: g.name, announce: g.isAnnounce),
                  title: g.isAnnounce ? 'Announcements' : g.name,
                  subtitle: '${g.members} member${g.members == 1 ? '' : 's'} · ${adminNumber(g.messages)} message${g.messages == 1 ? '' : 's'}',
                  trailing: g.isAnnounce ? const SizedBox.shrink() : PPIconButton(PPIcons.trash, label: 'Delete ${g.name}', background: c.clayT, color: c.clay, onTap: () => _deleteGroup(g)),
                ),
            ]),
          ),
        ),
        const SizedBox(height: 6),
        PPButton('Delete the community', kind: PPButtonKind.danger, icon: PPIcons.trash, onTap: () => _deleteCommunity(x)),
      ],
    );
  }
}
