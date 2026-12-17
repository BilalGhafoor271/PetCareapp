import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/avatar/avatar_catalog.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../chat_hub.dart';
import '../chat_safety.dart';
import '../chat_widgets.dart';
import 'chat_screen.dart' show editGroupSheet;

/// What [JoinCommunityScreen] opens: an invite link's token, or a community found in search.
class JoinArgs {
  const JoinArgs({this.token, this.id});
  final String? token;
  final String? id;
}

Widget _spinner() => const Padding(padding: EdgeInsets.all(28), child: Center(child: SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 3))));

Widget _row(BuildContext ctx, String key, String title, String icon, {bool red = false, String? subtitle}) {
  final c = ctx.pp;
  return PPListRow(
    leading: PPIconBox(icon, background: red ? c.clayT : c.soft, color: red ? c.clay : c.ink),
    title: title,
    subtitle: subtitle,
    titleStyle: red ? PPText.text(15.5, weight: 600, color: c.clay) : null,
    onTap: () => Navigator.pop(ctx, key),
  );
}

void shareInviteLink(Community c) {
  final t = c.linkToken;
  if (t == null) return;
  SharePlus.instance.share(ShareParams(text: 'Join "${c.name}" on Petlee: ${ChatHub.linkFor(t)}', subject: c.name));
}

/// Picks a community picture from the app's pet avatars. Returns '' for "no picture".
Future<String?> pickCommunityAvatar(BuildContext context, {String? current}) => showPPSheet<String>(
      context,
      title: 'Community picture',
      builder: (ctx) {
        final c = ctx.pp;
        final all = StickerLibrary.instance.all;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          GridView.count(
            crossAxisCount: 4,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            children: [
              for (final s in all)
                PPTap(
                  onTap: () => Navigator.pop(ctx, s.id),
                  semanticLabel: s.label,
                  child: Container(
                    decoration: BoxDecoration(
                      color: c.soft,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: s.id == current ? c.ink : Colors.transparent, width: 2),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: StickerImage(s.id, fit: BoxFit.cover, alignment: Alignment.topCenter, cacheWidth: 240),
                  ),
                ),
            ],
          ),
          if (current != null) ...[
            const SizedBox(height: 12),
            PPButton('No picture', kind: PPButtonKind.secondary, height: 46, onTap: () => Navigator.pop(ctx, '')),
          ],
        ]);
      },
    );

// =================================================================== community home

/// A community: its groups (join the ones you want), people, invite link and settings.
/// Args: String communityId.
class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key});
  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  late final String _id = (ModalRoute.of(context)!.settings.arguments as String?) ?? '';
  late final ChatHub _hub = context.appRead.chats;
  List<GroupInfo>? _groups;
  String? _problem;
  int _seen = -1; // the hub version the groups were loaded for

  Future<void> _load() async {
    try {
      final g = await _hub.groups(_id);
      if (mounted) setState(() { _groups = g; _problem = null; });
    } catch (e) {
      if (mounted) setState(() => _problem = '$e');
    }
  }

  Future<void> _menu(Community com) async {
    final pick = await showPPSheet<String>(
      context,
      title: com.name,
      builder: (ctx) => PPGroup(children: [
        _row(ctx, 'members', 'People', PPIcons.users),
        if (com.canInvite) _row(ctx, 'add', 'Add people and invite link', PPIcons.plus),
        if (com.isAdmin && com.linkToken != null) _row(ctx, 'share', 'Share invite link', PPIcons.share),
        if (com.isAdmin) _row(ctx, 'settings', 'Community settings', PPIcons.sliders),
        if (!com.isOwner) _row(ctx, 'report', 'Report community', PPIcons.shield),
        if (!com.isOwner) _row(ctx, 'leave', 'Leave community', PPIcons.close, red: true),
      ]),
    );
    if (!mounted) return;
    switch (pick) {
      case 'members':
        Navigator.pushNamed(context, Routes.communityMembers, arguments: _id);
      case 'add':
        Navigator.pushNamed(context, Routes.communityAdd, arguments: _id);
      case 'share':
        shareInviteLink(com);
      case 'settings':
        Navigator.pushNamed(context, Routes.communitySettings, arguments: _id);
      case 'report':
        await reportOnline(context, kind: 'community', ref: _id, what: 'community', snapshot: '${com.name}: ${com.description}');
      case 'leave':
        await leaveCommunity(context, _hub, com);
    }
  }

  Future<void> _newGroup() async {
    final ctl = TextEditingController();
    var only = false;
    final ok = await showPPSheet<bool>(
      context,
      title: 'New group',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PPField(label: 'Group name', hint: 'e.g. Morning walks', controller: ctl, autofocus: true),
          const SizedBox(height: 10),
          PPSwitchRow(label: 'Only admins can send messages', value: only, onChanged: (v) => set(() => only = v)),
          const SizedBox(height: 16),
          PPButton('Create group', onTap: () => Navigator.pop(ctx, true)),
        ]),
      ),
    );
    final name = ctl.text.trim();
    disposeAfterSheet([ctl]);
    if (ok != true || !mounted) return;
    if (name.length < 2) return toastPP(context, 'Please add a name');
    String? chat;
    if (await chatTry(context, () async => chat = await _hub.createGroup(_id, name, adminsOnly: only)) && mounted) {
      _load();
      Navigator.pushNamed(context, Routes.conversation, arguments: chat);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return ListenableBuilder(
      listenable: _hub,
      builder: (context, _) {
        final com = _hub.community(_id);
        // reload the group list whenever the hub changes (joins, new groups, new messages)
        final v = _hub.chatsOf(_id).length;
        if (com != null && _seen != v) {
          _seen = v;
          WidgetsBinding.instance.addPostFrameCallback((_) => _load());
        }
        if (com == null) {
          return PPSubPage(title: 'Community', children: [
            if (!_hub.loaded && _hub.online) _spinner() else const PPEmpty('You are not in this community any more.'),
          ]);
        }
        final groups = _groups;
        return PPSubPage(
          title: com.name,
          trailing: PPIconButton(PPIcons.more, label: 'Community options', onTap: () => _menu(com)),
          children: [
            Column(children: [
              ChatAvatar(avatarId: com.avatarId, name: com.name, size: 84, square: true),
              const SizedBox(height: 10),
              Text(com.name, textAlign: TextAlign.center, style: PPText.text(21, weight: 800, color: c.ink)),
              const SizedBox(height: 2),
              Text('Community · ${com.members} ${com.members == 1 ? 'member' : 'members'}${com.isAdmin ? ' · you are ${com.role}' : ''}',
                  textAlign: TextAlign.center, style: PPText.sm.copyWith(color: c.muted)),
              if (com.description.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(com.description, textAlign: TextAlign.center, style: PPText.sm.copyWith(color: c.ink2)),
              ],
            ]),
            Row(children: [
              if (com.canInvite) ...[
                Expanded(child: PPButton('Add people', icon: PPIcons.plus, height: 44, onTap: () => Navigator.pushNamed(context, Routes.communityAdd, arguments: _id))),
                const SizedBox(width: 10),
              ],
              Expanded(child: PPButton('People', kind: PPButtonKind.outline, icon: PPIcons.users, height: 44, onTap: () => Navigator.pushNamed(context, Routes.communityMembers, arguments: _id))),
            ]),
            if (com.isAdmin && com.requests > 0)
              PPTap(
                onTap: () => Navigator.pushNamed(context, Routes.communityAdd, arguments: _id),
                semanticLabel: 'See join requests',
                child: PPNotice('${com.requests} ${com.requests == 1 ? 'person wants' : 'people want'} to join. Tap to approve or decline.', icon: PPIcons.users),
              ),
            Row(children: [
              Expanded(child: PPGroupLabel('Groups')),
              if (com.canCreateGroups) PPPillButton('New group', icon: PPIcons.plus, onTap: _newGroup),
            ]),
            if (groups == null)
              _problem == null ? _spinner() : PPEmpty(_problem!)
            else
              PPGroup(
                inset: 68,
                children: [
                  for (final g in groups) _groupRow(context, g),
                ],
              ),
            Text(
              com.isAdmin
                  ? 'Everyone in the community gets Announcements. People join the other groups they want.'
                  : 'Only admins post in Announcements. Join the other groups you want.',
              style: PPText.xs.copyWith(color: c.muted),
            ),
          ],
        );
      },
    );
  }

  Widget _groupRow(BuildContext context, GroupInfo g) {
    final chat = _hub.chat(g.id);
    final open = g.joined && chat != null;
    return ChatRow(
      avatar: ChatAvatar(avatarId: g.avatarId, name: g.name, announce: g.isAnnounce, size: 44),
      title: g.name,
      subtitle: open ? chat.preview : '${g.members} ${g.members == 1 ? 'member' : 'members'}${g.adminsOnly ? ' · admins send' : ''}',
      time: open && chat.lastKind != null ? chat.lastAt : null,
      unread: chat?.unread ?? 0,
      muted: g.joined && _hub.isMuted(g.id),
      trailing: g.joined
          ? null
          : PPPillButton('Join', onTap: () async {
              if (await chatTry(context, () => _hub.joinGroup(g.id)) && context.mounted) {
                await _load();
                if (context.mounted) Navigator.pushNamed(context, Routes.conversation, arguments: g.id);
              }
            }),
      onTap: g.joined ? () => Navigator.pushNamed(context, Routes.conversation, arguments: g.id) : null,
      onLongPress: !g.joined
          ? null
          : () => chatListOptions(
                context,
                _hub,
                title: g.name,
                ids: [g.id],
                unread: chat?.unread ?? 0,
                extra: [if (!g.isAnnounce && (_hub.community(_id)?.isAdmin ?? false)) ('edit', 'Group name and who can send', PPIcons.sliders)],
                onExtra: (_) => editGroupSheet(context, _hub, g.id, g.name, g.adminsOnly),
              ),
    );
  }
}

/// Leave, after asking. The owner must hand the community to someone else first.
Future<void> leaveCommunity(BuildContext context, ChatHub hub, Community com) async {
  if (com.isOwner) {
    return toastPP(context, 'Make someone else the owner first (People → tap a person), or delete the community.');
  }
  if (!await confirmPP(context, title: 'Leave ${com.name}?', message: 'You leave all its groups too.', confirm: 'Leave', danger: true)) return;
  if (!context.mounted) return;
  if (await chatTry(context, () => hub.leave(com.id)) && context.mounted) {
    Navigator.popUntil(context, (r) => r.settings.name != Routes.communityHome && r.settings.name != Routes.communitySettings && r.settings.name != Routes.communityMembers);
  }
}

// =================================================================== members

/// Everyone in a community, with admin actions. Args: String communityId.
class MembersScreen extends StatefulWidget {
  const MembersScreen({super.key});
  @override
  State<MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends State<MembersScreen> {
  late final String _id = (ModalRoute.of(context)!.settings.arguments as String?) ?? '';
  late final ChatHub _hub = context.appRead.chats;
  List<Person>? _people;
  String? _problem;
  String _q = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_people == null && _problem == null) _load();
  }

  Future<void> _load() async {
    try {
      final p = await _hub.people(_id);
      if (mounted) setState(() { _people = p; _problem = null; });
    } catch (e) {
      if (mounted) setState(() => _problem = '$e');
    }
  }

  /// Whether I may mute or remove them: admins manage members, the owner manages admins too.
  bool _canManage(Community com, Person p) =>
      p.id != _hub.myId && p.role != 'owner' && (p.role == 'member' ? com.isAdmin : com.isOwner);

  Future<void> _actions(Community com, Person p) async {
    final me = p.id == _hub.myId;
    final manage = _canManage(com, p);
    final pick = await showPPSheet<String>(
      context,
      title: me ? 'You' : (p.handle.isEmpty ? p.name : '${p.name} · ${p.handle}'),
      builder: (ctx) => PPGroup(children: [
        if (!me) _row(ctx, 'dm', 'Message ${p.name}', PPIcons.chat),
        if (com.isOwner && !me && p.role == 'member') _row(ctx, 'admin', 'Make admin', PPIcons.shield, subtitle: 'Can add and remove people, and manage groups'),
        if (com.isOwner && !me && p.role == 'admin') _row(ctx, 'unadmin', 'Remove as admin', PPIcons.shield),
        if (com.isOwner && !me) _row(ctx, 'owner', 'Make owner', PPIcons.lock, subtitle: 'You stay an admin'),
        if (manage) _row(ctx, p.muted ? 'unmute' : 'mute', p.muted ? 'Let them send again' : 'Mute for 24 hours', PPIcons.bell, subtitle: p.muted ? null : 'They can read but not send'),
        if (manage) _row(ctx, 'remove', 'Remove from community', PPIcons.close, red: true),
        if (manage) _row(ctx, 'ban', 'Remove and block', PPIcons.trash, red: true, subtitle: 'They can\'t join again, even with the link'),
        if (!me) _row(ctx, 'report', 'Report ${p.name}', PPIcons.shield),
        if (!me) _hub.isBlocked(p.id) ? _row(ctx, 'unblockme', 'Unblock ${p.name}', PPIcons.check) : _row(ctx, 'blockme', 'Block ${p.name}', PPIcons.close, red: true, subtitle: 'For you only: they can\'t message you'),
        if (me && !com.isOwner) _row(ctx, 'leave', 'Leave community', PPIcons.close, red: true),
      ]),
    );
    if (!mounted || pick == null) return;
    Future<void> run(Future<void> Function() f, String done) async {
      if (await chatTry(context, f, done: done)) await _load();
    }

    switch (pick) {
      case 'dm':
        await openDirectChat(context, _hub, p.id);
      case 'admin':
        await run(() => _hub.setAdmin(_id, p.id, true), '${p.name} is now an admin');
      case 'unadmin':
        await run(() => _hub.setAdmin(_id, p.id, false), '${p.name} is no longer an admin');
      case 'owner':
        if (await confirmPP(context, title: 'Make ${p.name} the owner?', message: 'Only the owner can delete the community or change admins. You become an admin.', confirm: 'Make owner') && mounted) {
          await run(() => _hub.makeOwner(_id, p.id), '${p.name} is now the owner');
        }
      case 'mute':
        await run(() => _hub.mute(_id, p.id, 24), '${p.name} is muted for 24 hours');
      case 'unmute':
        await run(() => _hub.mute(_id, p.id, 0), '${p.name} can send again');
      case 'remove':
        if (await confirmPP(context, title: 'Remove ${p.name}?', message: 'They can join again later.', confirm: 'Remove', danger: true) && mounted) {
          await run(() => _hub.removeMember(_id, p.id), '${p.name} was removed');
        }
      case 'ban':
        if (await confirmPP(context, title: 'Remove and block ${p.name}?', message: 'Admins can unblock them later in Add people.', confirm: 'Remove and block', danger: true) && mounted) {
          await run(() => _hub.removeMember(_id, p.id, block: true), '${p.name} was removed and blocked');
        }
      case 'report':
        await reportOnline(context, kind: 'user', ref: p.id, what: p.name, userId: p.id, userName: p.name, snapshot: 'in ${com.name}');
      case 'blockme':
        await blockPerson(context, p.id, p.name);
      case 'unblockme':
        await unblockPerson(context, p.id, p.name);
      case 'leave':
        await leaveCommunity(context, _hub, com);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return ListenableBuilder(
      listenable: _hub,
      builder: (context, _) {
        final com = _hub.community(_id);
        final all = _people;
        final q = _q.trim().toLowerCase();
        final list = all?.where((p) => q.isEmpty || p.name.toLowerCase().contains(q)).toList();
        String roleText(Person p) => [
              if (p.handle.isNotEmpty) p.handle,
              if (p.muted) 'Muted',
              if (_hub.isBlocked(p.id)) 'Blocked by you',
            ].join(' · ');
        return PPSubPage(
          title: 'People',
          subtitle: com?.name,
          trailing: com != null && com.canInvite ? PPIconButton(PPIcons.plus, label: 'Add people', onTap: () => Navigator.pushNamed(context, Routes.communityAdd, arguments: _id).then((_) => _load())) : null,
          children: [
            if ((all?.length ?? 0) > 8) PPField(hint: 'Search people', icon: PPIcons.search, onChanged: (v) => setState(() => _q = v)),
            if (com == null || list == null)
              _problem == null ? _spinner() : PPEmpty(_problem!)
            else
              PPGroup(
                inset: 68,
                children: [
                  for (final p in list)
                    PPListRow(
                      leading: ChatAvatar(avatarId: p.avatarId, name: p.name, size: 42),
                      title: p.id == _hub.myId ? '${p.name} (you)' : p.name,
                      subtitle: roleText(p).isEmpty ? null : roleText(p),
                      trailing: p.isAdmin ? PPBadge(p.role == 'owner' ? 'Owner' : 'Admin', background: c.soft, color: c.ink2) : null,
                      onTap: () => _actions(com, p),
                    ),
                ],
              ),
            if (com != null && com.isAdmin) Text('Tap someone to make them admin, mute or remove them.', style: PPText.xs.copyWith(color: c.muted)),
          ],
        );
      },
    );
  }
}

// =================================================================== add people

/// Invite people by name or email, share the invite link, and (admins) answer join requests,
/// cancel invites and unblock. Args: String communityId.
class AddPeopleScreen extends StatefulWidget {
  const AddPeopleScreen({super.key});
  @override
  State<AddPeopleScreen> createState() => _AddPeopleScreenState();
}

class _AddPeopleScreenState extends State<AddPeopleScreen> {
  late final String _id = (ModalRoute.of(context)!.settings.arguments as String?) ?? '';
  late final ChatHub _hub = context.appRead.chats;
  final _search = TextEditingController();
  List<Person>? _found;
  List<Person>? _waiting;
  final _invited = <String>{};
  bool _searching = false;
  bool _init = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    if (_hub.community(_id)?.isAdmin ?? false) _loadWaiting();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadWaiting() async {
    try {
      final w = await _hub.waiting(_id);
      if (mounted) setState(() => _waiting = w);
    } catch (_) {
      if (mounted) setState(() => _waiting = const []);
    }
  }

  Future<void> _find() async {
    final q = _search.text.trim();
    if (q.length < 2) return toastPP(context, 'Type at least 2 letters of their name, or their email');
    setState(() => _searching = true);
    List<Person>? r;
    await chatTry(context, () async => r = await _hub.findPeople(q));
    if (mounted) setState(() { _found = r ?? const []; _searching = false; });
  }

  Future<void> _link(Community com, String what) async {
    switch (what) {
      case 'on':
        await chatTry(context, () => _hub.inviteLink(_id), done: 'Invite link is on');
      case 'new':
        if (await confirmPP(context, title: 'Make a new link?', message: 'The old link stops working.', confirm: 'New link') && mounted) {
          await chatTry(context, () => _hub.inviteLink(_id, fresh: true), done: 'New link made');
        }
      case 'off':
        await chatTry(context, () => _hub.inviteLink(_id, on: false), done: 'Invite link is off');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return ListenableBuilder(
      listenable: _hub,
      builder: (context, _) {
        final com = _hub.community(_id);
        if (com == null) return PPSubPage(title: 'Add people', children: [_spinner()]);
        final waiting = _waiting ?? const <Person>[];
        final requests = waiting.where((p) => p.what == 'request').toList();
        final sent = waiting.where((p) => p.what == 'invite').toList();
        final blocked = waiting.where((p) => p.what == 'banned').toList();
        final token = com.linkToken;
        return PPSubPage(
          title: 'Add people',
          subtitle: com.name,
          children: [
            // ---- join requests first: they are waiting
            if (requests.isNotEmpty) ...[
              PPGroupLabel('Asked to join (${requests.length})'),
              PPGroup(
                inset: 68,
                children: [
                  for (final p in requests)
                    PPListRow(
                      leading: ChatAvatar(avatarId: p.avatarId, name: p.name, size: 42),
                      title: p.name,
                      subtitle: p.note.isEmpty ? null : '"${p.note}"',
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        PPIconButton(PPIcons.close, label: 'Decline ${p.name}', size: 38, onTap: () async {
                          if (await chatTry(context, () => _hub.answerRequest(_id, p.id, false), done: 'Declined')) _loadWaiting();
                        }),
                        const SizedBox(width: 6),
                        PPIconButton(PPIcons.check, label: 'Approve ${p.name}', size: 38, background: c.btn, color: c.btnFg, onTap: () async {
                          if (await chatTry(context, () => _hub.answerRequest(_id, p.id, true), done: '${p.name} joined')) _loadWaiting();
                        }),
                      ]),
                    ),
                ],
              ),
            ],

            // ---- invite link (admins)
            if (com.isAdmin) ...[
              PPGroupLabel('Invite link'),
              PPCard(
                child: token == null
                    ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Text('The invite link is off.', style: PPText.sm.copyWith(color: c.ink2)),
                        const SizedBox(height: 10),
                        PPButton('Turn on invite link', kind: PPButtonKind.secondary, height: 44, onTap: () => _link(com, 'on')),
                      ])
                    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Row(children: [
                          PPIconBox(PPIcons.globe, background: c.soft, color: c.ink),
                          const SizedBox(width: 10),
                          Expanded(child: SelectableText(ChatHub.linkFor(token), maxLines: 2, style: PPText.text(13.5, weight: 600, color: c.ink))),
                        ]),
                        const SizedBox(height: 8),
                        Text(
                          com.needsApproval ? 'Anyone with the link can ask to join. You approve them here.' : 'Anyone with the link joins straight away.',
                          style: PPText.xs.copyWith(color: c.muted),
                        ),
                        const SizedBox(height: 12),
                        Row(children: [
                          Expanded(child: PPButton('Share link', icon: PPIcons.share, height: 42, onTap: () => shareInviteLink(com))),
                          const SizedBox(width: 8),
                          Expanded(
                            child: PPButton('Copy', kind: PPButtonKind.outline, height: 42, onTap: () async {
                              await Clipboard.setData(ClipboardData(text: ChatHub.linkFor(token)));
                              if (context.mounted) toastPP(context, 'Link copied');
                            }),
                          ),
                        ]),
                        const SizedBox(height: 6),
                        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          PPPillButton('New link', background: Colors.transparent, onTap: () => _link(com, 'new')),
                          PPPillButton('Turn off', background: Colors.transparent, color: c.clay, onTap: () => _link(com, 'off')),
                        ]),
                      ]),
              ),
            ],

            // ---- find people in Petlee
            PPGroupLabel('Find people on Petlee'),
            PPField(
              controller: _search,
              hint: 'Name, @username or exact email',
              icon: PPIcons.search,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _find(),
              trailing: _searching
                  ? const Padding(padding: EdgeInsets.all(12), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2)))
                  : PPIconButton(PPIcons.search, label: 'Search', size: 38, background: Colors.transparent, onTap: _find),
            ),
            if (_found != null)
              _found!.isEmpty
                  ? const PPEmpty('No one found. They need a Petlee account with that name or email.')
                  : PPGroup(
                      inset: 68,
                      children: [
                        for (final p in _found!)
                          PPListRow(
                            leading: ChatAvatar(avatarId: p.avatarId, name: p.name, size: 42),
                            title: p.name,
                            subtitle: p.handle.isEmpty ? null : p.handle,
                            trailing: _invited.contains(p.id)
                                ? PPBadge('Invited', background: c.mossT, color: c.moss)
                                : PPPillButton('Invite', icon: PPIcons.plus, onTap: () async {
                                    if (await chatTry(context, () => _hub.invite(_id, [p.id]), done: 'Invite sent to ${p.name}')) {
                                      setState(() => _invited.add(p.id));
                                      if (com.isAdmin) _loadWaiting();
                                    }
                                  }),
                          ),
                      ],
                    ),
            Text('They get the invite in their Chats and choose to join. Petlee never shows anyone\'s email.', style: PPText.xs.copyWith(color: c.muted)),

            // ---- sent invites and blocked (admins)
            if (sent.isNotEmpty) ...[
              PPGroupLabel('Invited, not joined yet'),
              PPGroup(
                inset: 68,
                children: [
                  for (final p in sent)
                    PPListRow(
                      leading: ChatAvatar(avatarId: p.avatarId, name: p.name, size: 42),
                      title: p.name,
                      trailing: PPPillButton('Cancel', onTap: () async {
                        if (await chatTry(context, () => _hub.cancelInvite(_id, p.id), done: 'Invite cancelled')) _loadWaiting();
                      }),
                    ),
                ],
              ),
            ],
            if (blocked.isNotEmpty) ...[
              PPGroupLabel('Blocked'),
              PPGroup(
                inset: 68,
                children: [
                  for (final p in blocked)
                    PPListRow(
                      leading: ChatAvatar(avatarId: p.avatarId, name: p.name, size: 42),
                      title: p.name,
                      trailing: PPPillButton('Unblock', onTap: () async {
                        if (await chatTry(context, () => _hub.unblock(_id, p.id), done: '${p.name} can join again')) _loadWaiting();
                      }),
                    ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}

// =================================================================== settings

/// Name, description, picture and who-can-do-what. Admins only. Args: String communityId.
class CommunitySettingsScreen extends StatefulWidget {
  const CommunitySettingsScreen({super.key});
  @override
  State<CommunitySettingsScreen> createState() => _CommunitySettingsScreenState();
}

class _CommunitySettingsScreenState extends State<CommunitySettingsScreen> {
  late final String _id = (ModalRoute.of(context)!.settings.arguments as String?) ?? '';
  late final ChatHub _hub = context.appRead.chats;
  final _name = TextEditingController();
  final _about = TextEditingController();
  String? _avatar;
  bool _public = false, _approval = true, _membersInvite = false, _membersGroups = false;
  bool _init = false, _saving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    final c = _hub.community(_id);
    if (c == null) return;
    _init = true;
    _name.text = c.name;
    _about.text = c.description;
    _avatar = c.avatarId;
    _public = c.isPublic;
    _approval = c.needsApproval;
    _membersInvite = c.membersInvite;
    _membersGroups = c.membersCreateGroups;
  }

  @override
  void dispose() {
    _name.dispose();
    _about.dispose();
    super.dispose();
  }

  Future<void> _save(Community com) async {
    final name = _name.text.trim();
    if (name.length < 2) return toastPP(context, 'Please add a name');
    setState(() => _saving = true);
    final ok = await chatTry(
      context,
      () => _hub.updateCommunity(com, name: name, description: _about.text.trim(), avatarId: _avatar ?? '', isPublic: _public, needsApproval: _approval, membersInvite: _membersInvite, membersCreateGroups: _membersGroups),
      done: 'Saved',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final com = _hub.community(_id);
    if (com == null) return PPSubPage(title: 'Settings', children: [_spinner()]);
    return PPSubPage(
      title: 'Community settings',
      bottom: PPButton(_saving ? 'Saving…' : 'Save', onTap: _saving ? null : () => _save(com)),
      children: [
        Center(
          child: PPTap(
            onTap: () async {
              final a = await pickCommunityAvatar(context, current: _avatar);
              if (a != null) setState(() => _avatar = a.isEmpty ? null : a);
            },
            semanticLabel: 'Change picture',
            child: Column(children: [
              ChatAvatar(avatarId: _avatar, name: _name.text, size: 84, square: true),
              const SizedBox(height: 6),
              Text('Change picture', style: PPText.text(13, weight: 600, color: c.ink2)),
            ]),
          ),
        ),
        PPField(label: 'Name', controller: _name, onChanged: (_) => setState(() {})),
        PPField(label: 'About', controller: _about, maxLines: 3, optional: 'Optional'),
        PPGroupLabel('Who can join'),
        PPSwitchRow(label: 'Show in Find', value: _public, onChanged: (v) => setState(() => _public = v)),
        PPSwitchRow(label: 'Admins approve new people', value: _approval, onChanged: (v) => setState(() => _approval = v)),
        Text(_approval ? 'People who find it or use the link ask to join; an admin approves them. People you invite join straight away.' : 'Anyone who finds it or has the link joins straight away.',
            style: PPText.xs.copyWith(color: c.muted)),
        PPGroupLabel('Members can'),
        PPSwitchRow(label: 'Invite people', value: _membersInvite, onChanged: (v) => setState(() => _membersInvite = v)),
        PPSwitchRow(label: 'Create groups', value: _membersGroups, onChanged: (v) => setState(() => _membersGroups = v)),
        const SizedBox(height: 6),
        if (com.isOwner)
          PPButton('Delete community', kind: PPButtonKind.danger, height: 48, onTap: () async {
            if (!await confirmPP(context, title: 'Delete ${com.name}?', message: 'All its groups and messages are deleted for everyone. This can\'t be undone.', confirm: 'Delete', danger: true)) return;
            if (!context.mounted) return;
            if (await chatTry(context, () => _hub.deleteCommunity(_id), done: 'Community deleted') && context.mounted) {
              Navigator.popUntil(context, (r) => r.settings.name != Routes.communityHome && r.settings.name != Routes.communitySettings);
            }
          })
        else
          PPButton('Leave community', kind: PPButtonKind.outline, height: 48, onTap: () => leaveCommunity(context, _hub, com)),
      ],
    );
  }
}

// =================================================================== new community

class NewCommunityScreen extends StatefulWidget {
  const NewCommunityScreen({super.key});
  @override
  State<NewCommunityScreen> createState() => _NewCommunityScreenState();
}

class _NewCommunityScreenState extends State<NewCommunityScreen> {
  final _name = TextEditingController();
  final _about = TextEditingController();
  String? _avatar;
  bool _public = false, _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _about.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final name = _name.text.trim();
    if (name.length < 2) return toastPP(context, 'Please give your community a name');
    final hub = context.appRead.chats;
    setState(() => _busy = true);
    String? id;
    final ok = await chatTry(context, () async => id = await hub.createCommunity(name: name, description: _about.text, avatarId: _avatar, isPublic: _public));
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pushReplacementNamed(context, Routes.communityHome, arguments: id);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return PPSubPage(
      title: 'New community',
      bottom: PPButton(_busy ? 'Creating…' : 'Create community', onTap: _busy ? null : _create),
      children: [
        Center(
          child: PPTap(
            onTap: () async {
              final a = await pickCommunityAvatar(context, current: _avatar);
              if (a != null) setState(() => _avatar = a.isEmpty ? null : a);
            },
            semanticLabel: 'Choose a picture',
            child: Column(children: [
              ChatAvatar(avatarId: _avatar, name: _name.text, size: 84, square: true),
              const SizedBox(height: 6),
              Text('Choose a picture', style: PPText.text(13, weight: 600, color: c.ink2)),
            ]),
          ),
        ),
        PPField(label: 'Name', hint: 'e.g. DHA Phase 5 dog walkers', controller: _name, autofocus: true, onChanged: (_) => setState(() {})),
        PPField(label: 'About', hint: 'What is it for?', controller: _about, maxLines: 3, optional: 'Optional'),
        PPSwitchRow(label: 'Let people find it in Find', value: _public, onChanged: (v) => setState(() => _public = v)),
        Text(
          'You are the owner. It starts with Announcements (only admins post) and a General group. You can add people, make admins and share an invite link next.',
          style: PPText.xs.copyWith(color: c.muted),
        ),
      ],
    );
  }
}

// =================================================================== find

class FindCommunitiesScreen extends StatefulWidget {
  const FindCommunitiesScreen({super.key});
  @override
  State<FindCommunitiesScreen> createState() => _FindCommunitiesScreenState();
}

class _FindCommunitiesScreenState extends State<FindCommunitiesScreen> {
  final _q = TextEditingController();
  final _link = TextEditingController();
  List<CommunityPreview>? _found;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _search());
  }

  @override
  void dispose() {
    _q.dispose();
    _link.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    setState(() => _busy = true);
    List<CommunityPreview>? r;
    await chatTry(context, () async => r = await context.appRead.chats.findCommunities(_q.text.trim()));
    if (mounted) setState(() { _found = r ?? const []; _busy = false; });
  }

  void _openLink() {
    final t = ChatHub.tokenIn(_link.text);
    if (t == null) return toastPP(context, 'That doesn\'t look like a Petlee invite link');
    Navigator.pushNamed(context, Routes.joinCommunity, arguments: JoinArgs(token: t));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final found = _found;
    return PPSubPage(
      title: 'Find a community',
      children: [
        PPField(
          controller: _q,
          hint: 'Search by name',
          icon: PPIcons.search,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _search(),
          trailing: PPIconButton(PPIcons.search, label: 'Search', size: 38, background: Colors.transparent, onTap: _search),
        ),
        if (_busy && found == null)
          _spinner()
        else if (found != null && found.isEmpty)
          const PPEmpty('No open communities found. Private ones join by invite link.')
        else if (found != null)
          PPGroup(
            inset: 68,
            children: [
              for (final p in found)
                PPListRow(
                  leading: ChatAvatar(avatarId: p.avatarId, name: p.name, size: 44, square: true),
                  title: p.name,
                  subtitle: '${p.members} ${p.members == 1 ? 'member' : 'members'}${p.description.isEmpty ? '' : ' · ${p.description}'}',
                  trailing: p.status == 'member' ? PPBadge('Joined', background: c.soft, color: c.ink2) : (p.status == 'requested' ? PPBadge('Asked', background: c.soft, color: c.ink2) : null),
                  chevron: p.status != 'member' && p.status != 'requested',
                  onTap: () => p.status == 'member'
                      ? Navigator.pushNamed(context, Routes.communityHome, arguments: p.id)
                      : Navigator.pushNamed(context, Routes.joinCommunity, arguments: JoinArgs(id: p.id)).then((_) => _search()),
                ),
            ],
          ),
        PPGroupLabel('Have an invite link?'),
        PPField(
          controller: _link,
          hint: 'Paste the link here',
          icon: PPIcons.globe,
          onSubmitted: (_) => _openLink(),
          trailing: PPIconButton(PPIcons.send, label: 'Open link', size: 38, background: Colors.transparent, onTap: _openLink),
        ),
        Text('Tapping a Petlee invite link on this phone opens it here too.', style: PPText.xs.copyWith(color: c.muted)),
      ],
    );
  }
}

// =================================================================== join (link or search)

/// "Join Lahore Goldens?" from an invite link or a search result. Args: [JoinArgs].
class JoinCommunityScreen extends StatefulWidget {
  const JoinCommunityScreen({super.key});
  @override
  State<JoinCommunityScreen> createState() => _JoinCommunityScreenState();
}

class _JoinCommunityScreenState extends State<JoinCommunityScreen> {
  late final JoinArgs _args = (ModalRoute.of(context)!.settings.arguments as JoinArgs?) ?? const JoinArgs();
  late final ChatHub _hub = context.appRead.chats;
  final _note = TextEditingController();
  CommunityPreview? _p;
  String? _problem;
  bool _loaded = false, _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      _load();
    }
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!_hub.online) return setState(() => _problem = 'Sign in to an online account to join communities.');
    try {
      final p = await _hub.preview(id: _args.id, token: _args.token);
      if (mounted) setState(() { _p = p; _problem = p == null ? 'This invite link doesn\'t work any more. Ask for a new one.' : null; });
    } catch (e) {
      if (mounted) setState(() => _problem = '$e');
    }
  }

  Future<void> _go(Future<void> Function() f) async {
    setState(() => _busy = true);
    await chatTry(context, f);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _join(CommunityPreview p) => _go(() async {
        final r = await _hub.join(id: p.id, token: _args.token, note: _note.text);
        if (!mounted) return;
        if (r == 'requested') {
          toastPP(context, 'Request sent. An admin will let you in.');
          await _load();
        } else {
          Navigator.pushReplacementNamed(context, Routes.communityHome, arguments: p.id);
        }
      });

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final p = _p;
    if (p == null) {
      return PPSubPage(title: 'Join a community', children: [if (_problem == null) _spinner() else PPEmpty(_problem!)]);
    }
    final Widget action;
    switch (p.status) {
      case 'member':
        action = PPButton('Open community', onTap: () => Navigator.pushReplacementNamed(context, Routes.communityHome, arguments: p.id));
      case 'banned':
        action = const PPEmpty('An admin removed you from this community, so you can\'t join it.');
      case 'invited':
        action = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PPButton('Accept invite and join', onTap: _busy
              ? null
              : () => _go(() async {
                    await _hub.answerInvite(p.id, true);
                    if (context.mounted) Navigator.pushReplacementNamed(context, Routes.communityHome, arguments: p.id);
                  })),
        ]);
      case 'requested':
        action = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const PPNotice('Request sent. An admin will let you in. You\'ll see it in your Chats.', kind: PPNoticeKind.moss, icon: PPIcons.check),
          const SizedBox(height: 12),
          PPButton('Cancel request', kind: PPButtonKind.outline, height: 46, onTap: _busy
              ? null
              : () => _go(() async {
                    await _hub.cancelRequest(p.id);
                    await _load();
                  })),
        ]);
      default:
        action = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (p.needsApproval) ...[
            PPField(label: 'Message to the admins', hint: 'e.g. I live on Street 4 and have a beagle', controller: _note, maxLines: 2, optional: 'Optional'),
            const SizedBox(height: 12),
          ],
          PPButton(p.needsApproval ? 'Ask to join' : 'Join community', onTap: _busy ? null : () => _join(p)),
          if (p.needsApproval) ...[
            const SizedBox(height: 8),
            Text('An admin approves new people here.', textAlign: TextAlign.center, style: PPText.xs.copyWith(color: c.muted)),
          ],
        ]);
    }
    return PPSubPage(
      title: 'Join a community',
      children: [
        const SizedBox(height: 8),
        Column(children: [
          ChatAvatar(avatarId: p.avatarId, name: p.name, size: 96, square: true),
          const SizedBox(height: 12),
          Text(p.name, textAlign: TextAlign.center, style: PPText.text(22, weight: 800, color: c.ink)),
          const SizedBox(height: 2),
          Text('Community · ${p.members} ${p.members == 1 ? 'member' : 'members'}', style: PPText.sm.copyWith(color: c.muted)),
          if (p.description.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(p.description, textAlign: TextAlign.center, style: PPText.sm.copyWith(color: c.ink2)),
          ],
        ]),
        const SizedBox(height: 4),
        action,
      ],
    );
  }
}
