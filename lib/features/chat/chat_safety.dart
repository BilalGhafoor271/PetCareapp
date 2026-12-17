import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/widgets/widgets.dart';
import '../../data/app_services.dart';
import '../community/community_store.dart';
import 'chat_hub.dart';
import 'chat_widgets.dart';

/// Report something to the Petlee team: a reason and optional details, and (for a person or
/// their message) blocking them too. Reported messages are hidden for the reporter.
/// [kind]: user, message, group, community.
Future<void> reportOnline(BuildContext context, {required String kind, required String ref, required String what, String? userId, String? userName, String snapshot = ''}) async {
  final hub = context.appRead.chats;
  final store = context.appRead.community;
  String? why;
  var alsoBlock = false;
  final note = TextEditingController();
  final canBlock = userId != null && userId != hub.myId && !hub.isBlocked(userId);
  final first = (userName ?? '').split(' ').first;
  final sent = await showPPSheet<bool>(
    context,
    title: 'Report $what',
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('The Petlee team will look at it. ${userName == null ? 'Nobody' : first} isn\'t told who reported it.', style: PPText.p.copyWith(color: ctx.pp.ink2)),
        const SizedBox(height: 14),
        for (final r in CommunityStore.reportReasons) ...[
          PPChip(r, selected: why == r, showCheck: true, onTap: () => set(() => why = r)),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 6),
        PPField(label: 'Details', optional: 'Optional', controller: note, maxLines: 3, hint: 'Anything that helps'),
        if (canBlock) ...[
          const SizedBox(height: 8),
          PPSwitchRow(label: 'Also block $first', subtitle: 'They can\'t message you, and you won\'t see their messages', value: alsoBlock, onChanged: (v) => set(() => alsoBlock = v)),
        ],
        const SizedBox(height: 16),
        PPButton('Send report', onTap: why == null ? null : () => Navigator.pop(ctx, true)),
      ]),
    ),
  );
  final details = note.text;
  disposeAfterSheet([note]);
  if (sent != true || why == null || !context.mounted) return;
  final ok = await chatTry(context, () async {
    await hub.report(kind: kind, ref: ref, reason: why!, note: details, userId: userId, snapshot: snapshot);
    if (alsoBlock && userId != null) await hub.blockUser(userId);
  });
  if (!ok || !context.mounted) return;
  if (kind == 'message') store.hide('msg|$ref');
  toastPP(context, alsoBlock ? 'Reported and blocked $first' : 'Thanks. The Petlee team will look at it');
}

/// Ask, then block someone: they can't message the user, and their messages are hidden.
Future<bool> blockPerson(BuildContext context, String userId, String name) async {
  final first = name.split(' ').first;
  final ok = await confirmPP(context,
      title: 'Block $first?',
      message: '$first can\'t message you, and you won\'t see $first\'s messages in groups. $first isn\'t told. You can unblock in Settings, Privacy and data.',
      confirm: 'Block',
      danger: true);
  if (!ok || !context.mounted) return false;
  return chatTry(context, () => context.appRead.chats.blockUser(userId), done: '$first is blocked');
}

Future<bool> unblockPerson(BuildContext context, String userId, String name) =>
    chatTry(context, () => context.appRead.chats.unblockUser(userId), done: '${name.split(' ').first} is unblocked');

/// Choose (or change) the user's unique @username, checked as they type.
/// Choose a username, for accounts made before usernames existed. It is set once and can't be
/// changed later (the server refuses a second one too).
Future<void> usernameSheet(BuildContext context) async {
  final hub = context.appRead.chats;
  if (hub.myUsername != null) return;
  final ctl = TextEditingController();
  final saved = await showPPSheet<bool>(
    context,
    title: 'Choose your username',
    builder: (ctx) => _UsernameForm(controller: ctl),
  );
  disposeAfterSheet([ctl]);
  if (saved == true && context.mounted) toastPP(context, 'Your username is @${hub.myUsername}');
}

class _UsernameForm extends StatefulWidget {
  const _UsernameForm({required this.controller});
  final TextEditingController controller;
  @override
  State<_UsernameForm> createState() => _UsernameFormState();
}

class _UsernameFormState extends State<_UsernameForm> {
  Timer? _wait;
  String? _note; // problem or "available"
  bool _free = false, _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.controller.text.isNotEmpty) _check(widget.controller.text);
  }

  @override
  void dispose() {
    _wait?.cancel();
    super.dispose();
  }

  void _check(String v) {
    _wait?.cancel();
    final u = v.trim().toLowerCase();
    final bad = ChatHub.usernameProblem(u);
    setState(() {
      _free = false;
      _note = bad;
    });
    if (bad != null) return;
    _wait = Timer(const Duration(milliseconds: 400), () async {
      final db = context.appRead.cloud?.client;
      if (db == null) return;
      final free = await ChatHub.usernameFree(db, u);
      if (!mounted || widget.controller.text.trim().toLowerCase() != u) return;
      setState(() {
        _free = free == true;
        _note = free == null ? 'Could not check. Check your internet' : (free ? '@$u is available' : '@$u is taken');
      });
    });
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    final ok = await chatTry(context, () => context.appRead.chats.setUsername(widget.controller.text));
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('People find you by it. Choose carefully: it can\'t be changed later.', style: PPText.p.copyWith(color: c.ink2)),
      const SizedBox(height: 12),
      PPField(label: 'Username', hint: 'e.g. bilal.and.milo', controller: widget.controller, autofocus: true, icon: PPIcons.users, onChanged: _check, helper: _note, error: _note != null && !_free),
      UsernameSuggestions(
        name: context.appRead.account.name,
        email: context.appRead.account.email,
        pet: context.appRead.pets.active?.name ?? '',
        chosen: widget.controller.text,
        onPick: (u) {
          widget.controller.text = u;
          _check(u);
        },
      ),
      const SizedBox(height: 16),
      PPButton(_busy ? 'Saving…' : 'Save', onTap: _free && !_busy ? _save : null),
    ]);
  }
}

/// "Free to use: @sara.khan @sara.and.milo @sarakhan": usernames nobody has yet, made from
/// the person's name, email and pet. Tapping one fills it in. [onReady] gets the list once.
class UsernameSuggestions extends StatefulWidget {
  const UsernameSuggestions({super.key, required this.onPick, this.name = '', this.email = '', this.pet = '', this.onReady, this.chosen, this.label = true});
  final bool label; // "Free to use, tap one:" above the chips
  final ValueChanged<String> onPick;
  final ValueChanged<List<String>>? onReady;
  final String name, email, pet;
  final String? chosen; // the username in the field (its chip shows as picked)
  @override
  State<UsernameSuggestions> createState() => _UsernameSuggestionsState();
}

class _UsernameSuggestionsState extends State<UsernameSuggestions> {
  List<String>? _list;
  Timer? _wait;
  int _asked = 0; // only the newest answer counts

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(UsernameSuggestions old) {
    super.didUpdateWidget(old);
    // new ideas once the name or email has stopped changing for a moment
    if (old.name.trim() != widget.name.trim() || old.email.trim() != widget.email.trim()) {
      _wait?.cancel();
      _wait = Timer(const Duration(milliseconds: 700), _load);
    }
  }

  @override
  void dispose() {
    _wait?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final db = context.appRead.cloud?.client;
    if (db == null) return;
    final ask = ++_asked;
    if (widget.name.trim().isEmpty && widget.email.trim().isEmpty && widget.pet.trim().isEmpty) {
      return setState(() => _list = null); // nothing to make ideas from yet
    }
    final list = await ChatHub.suggestUsernames(db, name: widget.name, email: widget.email, pet: widget.pet);
    if (!mounted || ask != _asked) return;
    setState(() => _list = list);
    widget.onReady?.call(list);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final all = _list;
    if (all == null || all.isEmpty) return const SizedBox.shrink();
    final list = all.take(MediaQuery.sizeOf(context).width < 380 ? 2 : 3).toList(); // narrow phones: two fit
    return Padding(
      padding: EdgeInsets.only(top: widget.label ? 10 : 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (widget.label) Padding(padding: const EdgeInsets.only(left: 2, bottom: 6), child: Text('Free to use, tap one:', style: PPText.xs.copyWith(color: c.muted))),
        // one row: slides sideways on a narrow phone instead of wrapping onto a second line
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(children: [
            for (final (i, u) in list.indexed) ...[
              if (i > 0) const SizedBox(width: 6),
              PPChip('@$u', height: 32, expand: false, selected: widget.chosen?.trim().toLowerCase() == u, onTap: () => widget.onPick(u)),
            ],
          ]),
        ),
      ]),
    );
  }
}

/// "Pick a username" card in Chats, until the user has one.
class UsernameNudge extends StatelessWidget {
  const UsernameNudge({super.key});
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return PPTap(
      onTap: () => usernameSheet(context),
      semanticLabel: 'Choose your username',
      child: PPNotice('Choose your @username so people can find you. Tap here.', kind: PPNoticeKind.sky, icon: PPIcons.users, child: Row(children: [
        Expanded(child: Text('Choose your @username so people can find and invite you.', style: PPText.sm.copyWith(color: c.ink))),
        const SizedBox(width: 8),
        PPIcon(PPIcons.chev, size: 18, color: c.ink),
      ])),
    );
  }
}

/// Blocked people (online), with Unblock. Shown in Settings, Privacy and data.
class BlockedPeopleList extends StatefulWidget {
  const BlockedPeopleList({super.key, this.emptyText});

  /// Shown when nobody is blocked (null: nothing).
  final String? emptyText;
  @override
  State<BlockedPeopleList> createState() => _BlockedPeopleListState();
}

class _BlockedPeopleListState extends State<BlockedPeopleList> {
  List<Person>? _people;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await context.appRead.chats.blockedPeople();
      if (mounted) setState(() => _people = p);
    } catch (_) {
      if (mounted) setState(() => _people = const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _people;
    if (p == null) return const Padding(padding: EdgeInsets.all(16), child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))));
    if (p.isEmpty) return widget.emptyText == null ? const SizedBox.shrink() : PPEmpty(widget.emptyText!);
    return PPGroup(inset: 68, children: [
      for (final x in p)
        PPListRow(
          leading: ChatAvatar(avatarId: x.avatarId, name: x.name, size: 42),
          title: x.name,
          subtitle: x.handle.isEmpty ? null : x.handle,
          trailing: PPButton('Unblock', kind: PPButtonKind.outline, height: 36, expand: false, onTap: () async {
            if (await unblockPerson(context, x.id, x.name)) _load();
          }),
        ),
    ]);
  }
}
