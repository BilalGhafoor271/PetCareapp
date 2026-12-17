import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../chat/chat_widgets.dart';
import '../admin_api.dart';
import '../admin_widgets.dart';

/// Find anyone by name, @username or email; filter to reported, suspended or admins.
class AdminPeopleScreen extends StatefulWidget {
  const AdminPeopleScreen({super.key});
  @override
  State<AdminPeopleScreen> createState() => _AdminPeopleScreenState();
}

class _AdminPeopleScreenState extends State<AdminPeopleScreen> {
  final _q = TextEditingController();
  String _filter = 'all';
  List<AdminPerson>? _list;
  String? _problem;
  Timer? _debounce;
  int _asked = 0;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final arg = ModalRoute.of(context)?.settings.arguments;
    if (arg is String) _filter = arg;
    _load();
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
    List<AdminPerson>? found;
    final problem = await adminLoad(() async => found = await api.people(_q.text, filter: _filter));
    if (!mounted || ask != _asked) return; // only the newest search
    setState(() {
      _problem = problem;
      if (found != null) _list = found;
    });
  }

  @override
  Widget build(BuildContext context) {
    return PPSubPage(
      title: 'People',
      gap: 12,
      children: [
        PPField(
          icon: PPIcons.search,
          controller: _q,
          hint: 'Name, @username or email',
          keyboardType: TextInputType.emailAddress,
          onChanged: (_) {
            _debounce?.cancel();
            _debounce = Timer(const Duration(milliseconds: 350), _load);
          },
        ),
        PPSegmented<String>(
          options: const [('all', 'Everyone'), ('reported', 'Reported'), ('suspended', 'Suspended'), ('admins', 'Admins')],
          value: _filter,
          fontSize: 12.5,
          onChanged: (v) {
            setState(() {
              _filter = v;
              _list = null;
            });
            _load();
          },
        ),
        AdminLoad<AdminPerson>(
          data: _list,
          problem: _problem,
          empty: _q.text.trim().isEmpty ? 'Nobody here.' : 'Nobody matches "${_q.text.trim()}".',
          builder: (list) => PPCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(children: [
              for (final p in list) _PersonRow(p, onBack: _load),
              if (list.length >= 100) const AdminMoreNote('Showing the newest 100. Search by name, @username or email to find anyone else.'),
            ]),
          ),
        ),
      ],
    );
  }
}

class _PersonRow extends StatelessWidget {
  const _PersonRow(this.p, {required this.onBack});
  final AdminPerson p;
  final VoidCallback onBack;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final line = [if (p.username != null) '@${p.username}', if (p.email != null) maskEmail(p.email)].join(' · ');
    return ChatRow(
      avatar: ChatAvatar(name: p.display),
      title: p.display,
      subtitle: line.isEmpty ? 'Joined ${p.joined == null ? '' : Fmt.date(p.joined!, withYear: true)}' : line,
      trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
        if (p.role != null) PPBadge(p.role == 'owner' ? 'Owner' : 'Admin', background: c.mossT, color: c.moss),
        if (p.suspended) PPBadge('Suspended', background: c.clayT, color: c.clay),
        if (!p.suspended && p.reports > 0) PPBadge('${p.reports} report${p.reports == 1 ? '' : 's'}', background: c.clayT, color: c.clay),
      ]),
      onTap: () async {
        await Navigator.pushNamed(context, Routes.adminPerson, arguments: p.id);
        onBack();
      },
    );
  }
}

/// One person: account facts, reports about them, communities, recent messages (opening them is
/// logged), and Suspend / Lift suspension / Make admin.
class AdminPersonScreen extends StatefulWidget {
  const AdminPersonScreen({super.key});
  @override
  State<AdminPersonScreen> createState() => _AdminPersonScreenState();
}

class _AdminPersonScreenState extends State<AdminPersonScreen> {
  String? _id;
  AdminPersonDetail? _p;
  String? _problem;
  List<AdminMessage>? _messages;
  bool _loadingMessages = false;
  bool _moreMessages = false; // older ones may exist
  final _open = <String>{}; // long messages shown in full
  bool _allCommunities = false, _allReports = false;
  static const _page = 20;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_id != null) return;
    _id = ModalRoute.of(context)?.settings.arguments as String?;
    _load();
  }

  Future<void> _load() async {
    final id = _id;
    if (id == null) return;
    final api = adminApi(context);
    final problem = await adminLoad(() async {
      final p = await api.person(id);
      if (mounted) setState(() => _p = p);
    });
    if (mounted) setState(() => _problem = problem);
  }

  /// The newest messages, or ([older]) the page before the ones shown.
  Future<void> _showMessages({bool older = false}) async {
    setState(() => _loadingMessages = true);
    final api = adminApi(context);
    final before = older && (_messages?.isNotEmpty ?? false) ? _messages!.last.at : null;
    final problem = await adminLoad(() async {
      final m = await api.messagesOf(_id!, before: before, limit: _page);
      if (mounted) {
        setState(() {
          _messages = [if (before != null) ...?_messages, ...m];
          _moreMessages = m.length == _page;
        });
      }
    });
    if (!mounted) return;
    setState(() => _loadingMessages = false);
    if (problem != null) toastPP(context, problem);
  }

  Future<void> _suspend(AdminPersonDetail p) async {
    final pick = await askSuspension(context, name: p.display);
    if (pick == null || !mounted) return;
    final api = adminApi(context);
    if (await chatTry(context, () => api.suspend(p.id, reason: pick.$2, days: pick.$1), done: '${p.display} is suspended')) _load();
  }

  Future<void> _lift(AdminPersonDetail p) async {
    if (!await confirmPP(context, title: 'Lift the suspension?', message: '${p.display} can send and post again.', confirm: 'Lift it')) return;
    if (!mounted) return;
    final api = adminApi(context);
    if (await chatTry(context, () => api.unsuspend(p.id), done: 'Suspension lifted')) _load();
  }

  Future<void> _makeAdmin(AdminPersonDetail p) async {
    if (!await confirmPP(context, title: 'Make ${p.display} an admin?', message: 'They will see the Admin portal and can review reports, suspend people and add other admins.', confirm: 'Make admin')) return;
    if (!mounted) return;
    final api = adminApi(context);
    final who = p.email ?? (p.username == null ? '' : '@${p.username}');
    if (await chatTry(context, () => api.addAdmin(who), done: '${p.display} is now an admin')) _load();
  }

  Future<void> _removeAdmin(AdminPersonDetail p) async {
    if (!await confirmPP(context, title: 'Remove ${p.display} as admin?', message: 'They lose the Admin portal. Nothing they did is undone.', confirm: 'Remove', danger: true)) return;
    if (!mounted) return;
    final api = adminApi(context);
    if (await chatTry(context, () => api.removeAdmin(p.id), done: '${p.display} is no longer an admin')) _load();
  }

  /// One message: which chat and when on a small line, then the text (long ones cut to three
  /// lines; tap to read it all).
  Widget _message(PPColors c, AdminMessage m, {required bool first}) {
    final text = m.deleted ? 'Deleted' : [if (m.photo) '📷 Photo', if (m.body.isNotEmpty) m.body].join('  ');
    final open = _open.contains(m.id);
    final long = text.length > 140 || '\n'.allMatches(text).length > 2;
    return PPTap(
      onTap: long ? () => setState(() => open ? _open.remove(m.id) : _open.add(m.id)) : null,
      semanticLabel: '${m.chat}, ${chatTime(m.at)}: $text',
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(border: first ? null : Border(top: BorderSide(color: c.line))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(m.chat, maxLines: 1, overflow: TextOverflow.ellipsis, style: PPText.text(12, weight: 700, color: c.ink2))),
            const SizedBox(width: 8),
            Text('${chatTime(m.at)}${chatTime(m.at).contains(':') ? '' : ', ${Fmt.time(m.at)}'}', style: PPText.xs.copyWith(color: c.muted)),
          ]),
          const SizedBox(height: 2),
          Text(text, maxLines: open ? null : 3, overflow: open ? null : TextOverflow.ellipsis, style: PPText.text(14, color: m.deleted ? c.muted : c.ink).copyWith(fontStyle: m.deleted ? FontStyle.italic : null)),
          if (long) Text(open ? 'Show less' : 'Show all', style: PPText.text(12, weight: 700, color: c.moss)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final p = _p;
    final hub = context.app.chats;
    if (p == null) {
      return PPSubPage(title: 'Person', children: [if (_problem != null) PPNotice(_problem!, kind: PPNoticeKind.sky) else const AdminSpinner()]);
    }
    final me = hub.myId == p.id;
    Widget stat(int n, String label, {bool alert = false}) => Expanded(
          child: Column(children: [
            Text('$n', style: PPText.text(20, weight: 800, color: alert && n > 0 ? c.clay : c.ink)),
            Text(label, textAlign: TextAlign.center, style: PPText.xs.copyWith(color: c.muted)),
          ]),
        );
    Widget fact(String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            Expanded(child: Text(label, style: PPText.sm.copyWith(color: c.muted))),
            Flexible(child: Text(value, textAlign: TextAlign.right, style: PPText.text(14, weight: 600, color: c.ink))),
          ]),
        );
    String when(DateTime? d) => d == null ? 'Never' : '${Fmt.dayLabel(d)}, ${Fmt.time(d)}';
    return PPSubPage(
      title: p.display,
      subtitle: [if (p.username != null) '@${p.username}', if (p.email != null) maskEmail(p.email)].join(' · '),
      gap: 12,
      children: [
        if (p.role != null) PPNotice(p.role == 'owner' ? 'The owner of the admin portal.' : 'An admin on the Petlee team.', kind: PPNoticeKind.moss, icon: PPIcons.shield),
        if (p.suspended)
          PPNotice(
            'Suspended ${suspendedFor(p.suspendedUntil)}',
            kind: PPNoticeKind.clay,
            icon: PPIcons.shield,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Suspended ${suspendedFor(p.suspendedUntil)}', style: PPText.text(14.5, weight: 700, color: c.clay)),
              Text([if (p.suspendedReason.isNotEmpty) p.suspendedReason, if (p.suspendedBy != null && p.suspendedBy!.isNotEmpty) 'by ${p.suspendedBy}'].join(' · '),
                  style: PPText.sm.copyWith(color: c.ink2)),
            ]),
          ),
        PPCard(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          child: Row(children: [
            stat(p.reported, 'Reported', alert: true),
            stat(p.reportsSent, 'Reports sent'),
            stat(p.blockedBy, 'Blocked by', alert: true),
            stat(p.communities.length, 'Communities'),
          ]),
        ),
        if (!me) ...[
          // actions near the top: a long history below shouldn't hide them
          if (p.suspended)
            PPButton('Lift suspension', kind: PPButtonKind.secondary, icon: PPIcons.check, onTap: () => _lift(p))
          else if (p.role == null)
            PPButton('Suspend', kind: PPButtonKind.danger, icon: PPIcons.shield, onTap: () => _suspend(p)),
          if (p.role == null && !p.suspended) PPButton('Make admin', kind: PPButtonKind.outline, icon: PPIcons.user, onTap: () => _makeAdmin(p)),
          if (p.role == 'admin' && hub.isOwner) PPButton('Remove as admin', kind: PPButtonKind.outline, icon: PPIcons.close, onTap: () => _removeAdmin(p)),
        ],
        PPCard(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Column(children: [
            fact('Joined', p.joined == null ? '' : Fmt.date(p.joined!, withYear: true)),
            fact('Last logged in', when(p.lastSeen)),
            if (p.communities.isNotEmpty)
              PPTap(
                onTap: p.communities.length > 3 ? () => setState(() => _allCommunities = !_allCommunities) : null,
                semanticLabel: 'Communities',
                child: fact(
                  'In',
                  [
                    for (final x in (_allCommunities ? p.communities : p.communities.take(3))) x.$2 == 'member' ? x.$1 : '${x.$1} (${x.$2})',
                    if (!_allCommunities && p.communities.length > 3) '+${p.communities.length - 3} more',
                  ].join(', '),
                ),
              ),
          ]),
        ),
        if (p.reportList.isNotEmpty) ...[
          const PPGroupLabel('Reports about them'),
          PPCard(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final r in (_allReports ? p.reportList : p.reportList.take(3)))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text(r.reason, style: PPText.text(14, weight: 700, color: c.ink))),
                      Text(Fmt.ago(r.at), style: PPText.xs.copyWith(color: c.muted)),
                    ]),
                    if (r.note.isNotEmpty) Text('"${r.note}"', maxLines: 3, overflow: TextOverflow.ellipsis, style: PPText.sm.copyWith(color: c.ink2)),
                    Text('By ${r.by.isEmpty ? 'someone' : r.by} · ${r.status == 'open' ? 'open' : r.status}', style: PPText.xs.copyWith(color: c.muted)),
                  ]),
                ),
              if (!_allReports && p.reportList.length > 3)
                Align(
                  alignment: Alignment.centerLeft,
                  child: PPPillButton('Show all ${p.reportList.length}${p.reported > p.reportList.length ? ' latest' : ''}', onTap: () => setState(() => _allReports = true)),
                ),
            ]),
          ),
        ],
        PPGroupLabel(_messages == null || _messages!.isEmpty ? 'Recent messages' : 'Recent messages · ${_messages!.length}${_moreMessages ? '+' : ''}'),
        if (_messages == null)
          PPCard(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Their messages in every chat, newest first. Looking is written to the activity log.', style: PPText.sm.copyWith(color: c.ink2)),
              const SizedBox(height: 10),
              PPPillButton(_loadingMessages ? 'Loading…' : 'Show messages', icon: PPIcons.chat, onTap: _loadingMessages ? null : _showMessages),
            ]),
          )
        else if (_messages!.isEmpty)
          Text('No messages.', style: PPText.sm.copyWith(color: c.muted))
        else ...[
          PPCard(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (i, m) in _messages!.indexed) _message(c, m, first: i == 0),
            ]),
          ),
          if (_moreMessages)
            Center(child: PPPillButton(_loadingMessages ? 'Loading…' : 'Show older messages', icon: PPIcons.down, onTap: _loadingMessages ? null : () => _showMessages(older: true))),
        ],
      ],
    );
  }
}
