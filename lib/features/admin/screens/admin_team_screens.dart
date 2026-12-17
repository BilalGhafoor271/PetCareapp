import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../chat/chat_widgets.dart';
import '../admin_api.dart';
import '../admin_widgets.dart';

/// The admins: any admin adds one by email or @username; only the owner removes them, and the
/// owner can't be removed.
class AdminTeamScreen extends StatefulWidget {
  const AdminTeamScreen({super.key});
  @override
  State<AdminTeamScreen> createState() => _AdminTeamScreenState();
}

class _AdminTeamScreenState extends State<AdminTeamScreen> {
  final _who = TextEditingController();
  List<AdminEntry>? _list;
  String? _problem;
  String? _addError;
  bool _adding = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _who.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final api = adminApi(context);
    final problem = await adminLoad(() async {
      final l = await api.admins();
      if (mounted) setState(() => _list = l);
    });
    if (mounted) setState(() => _problem = problem);
  }

  Future<void> _add() async {
    final who = _who.text.trim();
    if (who.isEmpty) return setState(() => _addError = 'Type their email or @username.');
    setState(() {
      _adding = true;
      _addError = null;
    });
    final api = adminApi(context);
    final problem = await adminLoad(() => api.addAdmin(who));
    if (!mounted) return;
    setState(() {
      _adding = false;
      _addError = problem;
    });
    if (problem == null) {
      _who.clear();
      toastPP(context, 'Added. They\'ll see the Admin portal next time they open the app.');
      _load();
    }
  }

  Future<void> _remove(AdminEntry a) async {
    final name = a.name.isEmpty ? 'this admin' : a.name;
    if (!await confirmPP(context, title: 'Remove $name as admin?', message: 'They lose the Admin portal. Nothing they did is undone.', confirm: 'Remove', danger: true)) return;
    if (!mounted) return;
    final api = adminApi(context);
    if (await chatTry(context, () => api.removeAdmin(a.id), done: '$name is no longer an admin')) _load();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final owner = context.app.chats.isOwner;
    return PPSubPage(
      title: 'Admins',
      subtitle: owner ? 'You are the owner' : 'Only the owner can remove admins',
      gap: 12,
      children: [
        AdminLoad<AdminEntry>(
          data: _list,
          problem: _problem,
          empty: 'No admins.',
          builder: (list) => PPCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(children: [
              for (final a in list)
                ChatRow(
                  avatar: ChatAvatar(name: a.name.isEmpty ? '?' : a.name),
                  title: a.name.isEmpty ? (a.username == null ? 'No name' : '@${a.username}') : a.name,
                  subtitle: [maskEmail(a.email), if (a.addedBy != null && a.addedBy!.isNotEmpty) 'added by ${a.addedBy}'].where((x) => x.isNotEmpty).join(' · '),
                  trailing: a.isOwner
                      ? PPBadge('Owner', background: c.mossT, color: c.moss)
                      : owner
                          ? PPPillButton('Remove', background: c.clayT, color: c.clay, onTap: () => _remove(a))
                          : PPBadge('Admin', background: c.soft, color: c.ink2),
                  onTap: () => Navigator.pushNamed(context, Routes.adminPerson, arguments: a.id),
                ),
            ]),
          ),
        ),
        const PPGroupLabel('Add an admin'),
        PPField(
          icon: PPIcons.mail,
          controller: _who,
          hint: 'Their email or @username',
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _add(),
          onChanged: (_) {
            if (_addError != null) setState(() => _addError = null);
          },
          helper: _addError ?? 'They need a Petlee account first. Admins can review reports, suspend people and add other admins.',
          error: _addError != null,
        ),
        PPButton(_adding ? 'Adding…' : 'Make admin', icon: PPIcons.shield, onTap: _adding ? null : _add),
      ],
    );
  }
}

/// Everything admins did: suspensions, removals, new admins, and who looked at whose messages.
class AdminActivityScreen extends StatefulWidget {
  const AdminActivityScreen({super.key});
  @override
  State<AdminActivityScreen> createState() => _AdminActivityScreenState();
}

class _AdminActivityScreenState extends State<AdminActivityScreen> {
  List<LogEntry>? _list;
  String? _problem;
  int _limit = 100;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final api = adminApi(context);
    final problem = await adminLoad(() async {
      final l = await api.log(limit: _limit);
      if (mounted) setState(() => _list = l);
    });
    if (mounted) setState(() => _problem = problem);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return PPSubPage(
      title: 'Activity',
      subtitle: 'Every admin sees this',
      gap: 12,
      children: [
        AdminLoad<LogEntry>(
          data: _list,
          problem: _problem,
          empty: 'Nothing yet.',
          builder: (list) => PPCard(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (i, e) in list.indexed)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: c.line))),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text.rich(
                      TextSpan(children: [
                        TextSpan(text: e.admin.isEmpty ? 'An admin' : e.admin, style: TextStyle(fontWeight: FontWeight.w700, color: c.ink)),
                        TextSpan(text: ' ${e.verb} '),
                        TextSpan(text: e.target, style: TextStyle(fontWeight: FontWeight.w700, color: e.action == 'suspended' ? c.clay : c.ink)),
                        if (e.detail.isNotEmpty) TextSpan(text: ' ${e.detail}'),
                      ]),
                      style: PPText.text(14, color: c.ink2),
                    ),
                    const SizedBox(height: 2),
                    Text('${Fmt.dayLabel(e.at)}, ${Fmt.time(e.at)}', style: PPText.xs.copyWith(color: c.muted)),
                  ]),
                ),
              if (list.length >= _limit && _limit < 500)
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 4),
                  child: Center(
                    child: PPPillButton(_loading ? 'Loading…' : 'Show more', icon: PPIcons.down, onTap: _loading
                        ? null
                        : () async {
                            setState(() {
                              _loading = true;
                              _limit += 100;
                            });
                            await _load();
                            if (mounted) setState(() => _loading = false);
                          }),
                  ),
                ),
            ]),
          ),
        ),
      ],
    );
  }
}
