import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../chat_hub.dart';
import '../chat_widgets.dart';
import '../../admin/admin_widgets.dart';

/// "Reports to review" (the Petlee team only): every report, who sent it and about whom, the
/// messages around it, and the decision: dismiss, remove the thing, or suspend the person.
class ReportsReviewScreen extends StatefulWidget {
  const ReportsReviewScreen({super.key});
  @override
  State<ReportsReviewScreen> createState() => _ReportsReviewScreenState();
}

class _ReportsReviewScreenState extends State<ReportsReviewScreen> {
  bool _open = true;
  List<AdminReport>? _list;
  String? _problem;

  ChatHub get _hub => context.appRead.chats;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _problem = null);
    try {
      final list = await _hub.adminReports(open: _open);
      if (mounted) setState(() => _list = list);
    } on ChatError catch (e) {
      if (mounted) setState(() => _problem = e.message);
    }
  }

  Future<void> _decide(AdminReport r, String action) async {
    final who = r.userName.isEmpty ? 'this person' : r.userName;
    var reason = r.reason;
    int? days;
    if (action == 'suspend') {
      // how long and why (1 day, 7 days, 30 days or permanently)
      final pick = await askSuspension(context, name: who, reason: r.reason);
      if (pick == null) return;
      (days, reason) = pick;
    } else {
      final ask = switch (action) {
        'remove' => ('Remove this ${_what(r.kind).toLowerCase()}?', 'It is taken down for everyone.', 'Remove'),
        'unsuspend' => ('Lift the suspension?', '$who can send and post again.', 'Lift it'),
        _ => null,
      };
      if (ask != null && !await confirmPP(context, title: ask.$1, message: ask.$2, confirm: ask.$3, danger: action != 'unsuspend')) return;
    }
    if (!mounted) return;
    final ok = await chatTry(context, () => _hub.adminDecide(r.id, action, reason: reason, days: days));
    if (!mounted || !ok) return;
    toastPP(context, switch (action) { 'dismiss' => 'Dismissed', 'remove' => 'Removed', 'suspend' => '$who is suspended', _ => 'Suspension lifted' });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final list = _list;
    return PPSubPage(
      title: 'Reports to review',
      subtitle: 'Only the Petlee team sees this',
      gap: 12,
      children: [
        PPSegmented<bool>(
          options: const [(true, 'Open'), (false, 'Decided')],
          value: _open,
          onChanged: (v) {
            setState(() {
              _open = v;
              _list = null;
            });
            _load();
          },
        ),
        if (_problem != null)
          PPNotice(_problem!, kind: PPNoticeKind.sky)
        else if (list == null)
          const Padding(padding: EdgeInsets.all(28), child: Center(child: SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 3))))
        else if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 40),
            child: Text(_open ? 'Nothing to review. All clear.' : 'No decisions yet.', textAlign: TextAlign.center, style: PPText.sm.copyWith(color: c.muted)),
          )
        else
          for (final r in list) _ReportCard(r, onDecide: (a) => _decide(r, a)),
      ],
    );
  }
}

String _what(String kind) => switch (kind) {
      'user' => 'Person',
      'message' => 'Message',
      'group' => 'Group',
      'community' => 'Community',
      'breed' => 'Breeding listing',
      'lost' => 'Lost and found post',
      'adopt' => 'Adoption post',
      _ => 'Other',
    };

class _ReportCard extends StatefulWidget {
  const _ReportCard(this.r, {required this.onDecide});
  final AdminReport r;
  final ValueChanged<String> onDecide;
  @override
  State<_ReportCard> createState() => _ReportCardState();
}

class _ReportCardState extends State<_ReportCard> {
  List<ReportContextLine>? _lines;
  bool _loading = false;

  Future<void> _showChat() async {
    setState(() => _loading = true);
    final hub = context.appRead.chats;
    try {
      final lines = await hub.reportContext(widget.r.id);
      if (mounted) setState(() => _lines = lines);
    } on ChatError catch (e) {
      if (mounted) toastPP(context, e.message);
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final r = widget.r;
    String person(String name, String? username) => [if (name.isNotEmpty) name, if (username != null) '@$username'].join(' ');
    final reported = person(r.userName, r.userUsername);
    final by = person(r.reporterName, r.reporterUsername);
    final status = switch (r.status) { 'dismissed' => 'Dismissed', 'removed' => 'Removed', 'suspended' => 'Suspended', _ => '' };
    return PPCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          PPBadge(_what(r.kind), background: c.soft, color: c.ink),
          if (status.isNotEmpty) ...[const SizedBox(width: 6), PPBadge(status, background: c.mossT, color: c.moss)],
          const Spacer(),
          Text(Fmt.ago(r.at), style: PPText.xs.copyWith(color: c.muted)),
        ]),
        const SizedBox(height: 10),
        Text(r.reason, style: PPText.text(15.5, weight: 700, color: c.ink)),
        if (r.note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 3), child: Text('"${r.note}"', style: PPText.sm.copyWith(color: c.ink2))),
        const SizedBox(height: 8),
        if (reported.isNotEmpty)
          Text.rich(
            TextSpan(children: [
              const TextSpan(text: 'About '),
              TextSpan(text: reported, style: PPText.text(13.5, weight: 700, color: c.ink)),
              if (r.userReports > 1) TextSpan(text: '  ·  reported ${r.userReports} times', style: TextStyle(color: c.clay, fontWeight: FontWeight.w600)),
              if (r.userSuspended) TextSpan(text: '  ·  suspended', style: TextStyle(color: c.clay, fontWeight: FontWeight.w600)),
            ]),
            style: PPText.text(13.5, color: c.ink2),
          ),
        Text('By ${by.isEmpty ? 'someone' : by}', style: PPText.text(13, color: c.muted)),
        if (r.snapshot.isNotEmpty)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            decoration: BoxDecoration(color: c.soft, borderRadius: BorderRadius.circular(10), border: Border(left: BorderSide(color: c.clay, width: 3))),
            child: Text(r.snapshot, style: PPText.text(14, color: c.ink)),
          ),
        if (_lines != null) _Context(_lines!, reportedUser: r.userId),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (_lines == null && const {'message', 'group', 'user'}.contains(r.kind))
            PPPillButton(_loading ? 'Loading…' : 'See the chat', icon: PPIcons.chat, onTap: _loading ? null : _showChat),
          if (r.open) PPPillButton('Dismiss', icon: PPIcons.check, onTap: () => widget.onDecide('dismiss')),
          if (r.open && r.removable) PPPillButton('Remove it', icon: PPIcons.trash, background: c.clayT, color: c.clay, onTap: () => widget.onDecide('remove')),
          if (r.userId != null && !r.userSuspended) PPPillButton('Suspend', icon: PPIcons.close, background: c.clayT, color: c.clay, onTap: () => widget.onDecide('suspend')),
          if (r.userId != null && r.userSuspended) PPPillButton('Lift suspension', icon: PPIcons.check, onTap: () => widget.onDecide('unsuspend')),
        ]),
      ]),
    );
  }
}

/// The messages around a report; the reported one (or the reported person's) marked in red.
class _Context extends StatelessWidget {
  const _Context(this.lines, {this.reportedUser});
  final List<ReportContextLine> lines;
  final String? reportedUser;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    if (lines.isEmpty) {
      return Padding(padding: const EdgeInsets.only(top: 10), child: Text('No messages to show. They may have been deleted.', style: PPText.xs.copyWith(color: c.muted)));
    }
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(color: c.ground, borderRadius: BorderRadius.circular(12), border: Border.all(color: c.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final l in lines)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: '${Fmt.time(l.at)}  ', style: TextStyle(color: c.muted, fontSize: 11)),
                TextSpan(text: '${l.name}: ', style: TextStyle(fontWeight: FontWeight.w700, color: l.reported ? c.clay : c.ink)),
                TextSpan(
                  text: l.deleted ? 'deleted' : [if (l.photo) '[photo]', if (l.body.isNotEmpty) l.body].join(' '),
                  style: TextStyle(color: l.reported ? c.clay : c.ink2, fontStyle: l.deleted ? FontStyle.italic : null),
                ),
              ]),
              style: PPText.text(13, color: c.ink2),
            ),
          ),
      ]),
    );
  }
}
