import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/widgets/widgets.dart';
import '../../data/app_services.dart';
import '../chat/chat_hub.dart';
import 'admin_api.dart';

/// The admin API for this screen (the signed-in admin's Supabase session).
AdminApi adminApi(BuildContext context) => AdminApi(context.appRead.chats);

/// A list that loads from the server: spinner, problem, empty text, or the rows.
class AdminLoad<T> extends StatelessWidget {
  const AdminLoad({super.key, required this.data, required this.problem, required this.empty, required this.builder});
  final List<T>? data;
  final String? problem;
  final String empty;
  final Widget Function(List<T> rows) builder;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    if (problem != null) return PPNotice(problem!, kind: PPNoticeKind.sky);
    final d = data;
    if (d == null) return const AdminSpinner();
    if (d.isEmpty) {
      return Padding(padding: const EdgeInsets.symmetric(vertical: 36), child: Text(empty, textAlign: TextAlign.center, style: PPText.sm.copyWith(color: c.muted)));
    }
    return builder(d);
  }
}

/// A small grey line under a list that stops at the server's limit.
class AdminMoreNote extends StatelessWidget {
  const AdminMoreNote(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.fromLTRB(4, 10, 4, 10), child: Text(text, textAlign: TextAlign.center, style: PPText.xs.copyWith(color: context.pp.muted)));
}

class AdminSpinner extends StatelessWidget {
  const AdminSpinner({super.key});
  @override
  Widget build(BuildContext context) =>
      const Padding(padding: EdgeInsets.all(28), child: Center(child: SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 3))));
}

/// Runs a load and reports a [ChatError]'s message (or a general one).
Future<String?> adminLoad(Future<void> Function() run) async {
  try {
    await run();
    return null;
  } on ChatError catch (e) {
    return e.message;
  } catch (_) {
    return 'Could not load this. Check your internet connection.';
  }
}

/// A number on the admin home, red when something needs action.
class AdminStatTile extends StatelessWidget {
  const AdminStatTile({super.key, required this.value, required this.label, this.note, this.alert = false, this.onTap});
  final int value;
  final String label;
  final String? note;
  final bool alert;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return PPCard(
      onTap: onTap,
      semanticLabel: '$label: $value${note == null ? '' : ', $note'}',
      color: alert ? c.clayT : null,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      radius: 18,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(adminNumber(value), style: PPText.text(24, weight: 800, color: alert ? c.clay : c.ink)),
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: PPText.text(13, weight: 600, color: alert ? c.clay : c.ink2)),
        if (note != null) Text(note!, maxLines: 1, overflow: TextOverflow.ellipsis, style: PPText.xs.copyWith(color: c.muted)),
      ]),
    );
  }
}

/// 1980 → "1,980"
String adminNumber(int n) => n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

/// "until Tue 23 Dec", or "permanently"
String suspendedFor(DateTime? until) => until == null ? 'permanently' : 'until ${Fmt.weekday(until).substring(0, 3)} ${until.day} ${Fmt.monthName(until.month).substring(0, 3)}';

/// How long and why: 1 day, 7 days, 30 days or permanently. Returns (days or null, reason), or
/// null when cancelled.
Future<(int?, String)?> askSuspension(BuildContext context, {required String name, String reason = ''}) {
  return showPPSheet<(int?, String)>(context, title: 'Suspend $name?', builder: (ctx) => _SuspendForm(name: name, reason: reason));
}

class _SuspendForm extends StatefulWidget {
  const _SuspendForm({required this.name, required this.reason});
  final String name, reason;
  @override
  State<_SuspendForm> createState() => _SuspendFormState();
}

class _SuspendFormState extends State<_SuspendForm> {
  int? _days = 7; // 0: permanently
  late final _reason = TextEditingController(text: widget.reason);

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    Widget option(int days, String label) {
      final on = _days == days;
      final until = days == 0 ? null : DateTime.now().add(Duration(days: days));
      return PPListRow(
        leading: PPIconBox(on ? PPIcons.check : PPIcons.clock, background: on ? c.clayT : c.soft, color: on ? c.clay : c.ink2),
        title: label,
        subtitle: days == 0 ? 'Until an admin lifts it' : suspendedFor(until),
        onTap: () => setState(() => _days = days),
      );
    }

    final label = switch (_days) { 1 => '1 day', 7 => '7 days', 30 => '30 days', _ => 'good' };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('They can still read, but can\'t send messages, start chats, make communities or post. Their open reports close too.', style: PPText.sm.copyWith(color: c.ink2)),
      const SizedBox(height: 12),
      PPGroup(children: [option(1, '1 day'), option(7, '7 days'), option(30, '30 days'), option(0, 'Permanently')]),
      const SizedBox(height: 12),
      PPField(label: 'Why', controller: _reason, hint: 'e.g. Insulting people in groups', helper: 'Kept in the activity log.'),
      const SizedBox(height: 16),
      PPButton(
        _days == 0 ? 'Suspend permanently' : 'Suspend for $label',
        kind: PPButtonKind.danger,
        onTap: () => Navigator.pop(context, (_days == 0 ? null : _days, _reason.text.trim())),
      ),
    ]);
  }
}
