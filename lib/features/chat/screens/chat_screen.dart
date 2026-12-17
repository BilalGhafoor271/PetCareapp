import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../community/widgets/common.dart' show pickCommunityPhoto;
import '../../community/widgets/safety.dart';
import '../chat_hub.dart';
import '../chat_safety.dart';
import '../chat_widgets.dart';
import '../../admin/admin_widgets.dart';

/// A group, announcements or direct chat. Args: String chatId.
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  late final String _id;
  late final ChatHub _hub;
  final _text = TextEditingController();
  final _scroll = ScrollController();
  ChatMessage? _replyTo;
  File? _photo;
  bool _sending = false;
  bool _more = true; // older messages may exist
  bool _init = false;

  static const _names = [Color(0xFFC2493A), Color(0xFF3B78B8), Color(0xFF2F7D52), Color(0xFF9A5BB5), Color(0xFFB7791F), Color(0xFF0F7C86)];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    _id = (ModalRoute.of(context)!.settings.arguments as String?) ?? '';
    _hub = context.appRead.chats;
    _hub.open(_id);
    if (_hub.chat(_id) == null) _hub.refresh();
  }

  @override
  void dispose() {
    _hub.close(_id);
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _text.text.trim();
    final photo = _photo;
    if ((text.isEmpty && photo == null) || _sending) return;
    if (text.isNotEmpty && !await CommunitySafety.check(context, text)) return;
    if (!mounted) return;
    setState(() => _sending = true);
    final ok = await chatTry(context, () => _hub.send(_id, text: text, photo: photo, replyTo: _replyTo?.id));
    if (!mounted) return;
    setState(() {
      _sending = false;
      if (ok) {
        _text.clear();
        _photo = null;
        _replyTo = null;
      }
    });
    if (ok && _scroll.hasClients) _scroll.animateTo(0, duration: PPMotion.select, curve: Curves.easeOut);
  }

  Future<void> _pickPhoto() async {
    final p = await pickCommunityPhoto(context);
    if (p != null && mounted) setState(() => _photo = File(p));
  }

  Future<void> _actions(ChatMessage m, ChatSummary? chat) async {
    final mine = m.userId == _hub.myId;
    final admin = chat?.isAdmin ?? false;
    final name = _hub.profileOf(m.userId).name;
    final pick = await showPPSheet<String>(
      context,
      title: mine ? 'Your message' : name,
      builder: (ctx) {
        final c = ctx.pp;
        Widget row(String key, String title, String icon, {bool red = false}) =>
            PPListRow(leading: PPIconBox(icon, background: red ? c.clayT : c.soft, color: red ? c.clay : c.ink), title: title, onTap: () => Navigator.pop(ctx, key));
        return PPGroup(children: [
          if ((chat?.canSend ?? false)) row('reply', 'Reply', PPIcons.send),
          if (m.body.isNotEmpty) row('copy', 'Copy text', PPIcons.edit),
          if (!mine && chat != null && !chat.isDm && m.userId != null) row('dm', 'Message $name', PPIcons.chat),
          if (!mine) row('report', 'Report message', PPIcons.shield),
          if (!mine && chat != null && !chat.isDm && m.userId != null) row('reportUser', 'Report $name', PPIcons.shield),
          if (!mine && m.userId != null && !_hub.isBlocked(m.userId)) row('block', 'Block $name', PPIcons.close, red: true),
          if (mine || admin) row('delete', mine ? 'Delete' : 'Delete for everyone', PPIcons.trash, red: true),
        ]);
      },
    );
    if (!mounted) return;
    switch (pick) {
      case 'reply':
        setState(() => _replyTo = m);
      case 'copy':
        await Clipboard.setData(ClipboardData(text: m.body));
        if (mounted) toastPP(context, 'Copied');
      case 'dm':
        await openDirectChat(context, _hub, m.userId!);
      case 'report':
        await reportOnline(context, kind: 'message', ref: m.id, what: 'message', userId: m.userId, userName: name, snapshot: m.body);
      case 'reportUser':
        await reportOnline(context, kind: 'user', ref: m.userId!, what: name, userId: m.userId, userName: name, snapshot: m.body);
      case 'block':
        await blockPerson(context, m.userId!, name);
      case 'delete':
        if (await confirmPP(context, title: 'Delete this message?', message: 'Everyone in the chat will see "This message was deleted".', confirm: 'Delete', danger: true) && mounted) {
          await chatTry(context, () => _hub.deleteMessage(m.id));
        }
    }
  }

  Future<void> _groupMenu(ChatSummary chat) async {
    final pick = await showPPSheet<String>(
      context,
      title: chat.name,
      builder: (ctx) {
        final c = ctx.pp;
        Widget row(String key, String title, String icon, {bool red = false}) =>
            PPListRow(leading: PPIconBox(icon, background: red ? c.clayT : c.soft, color: red ? c.clay : c.ink), title: title, onTap: () => Navigator.pop(ctx, key));
        return PPGroup(children: [
          _muteRow(ctx, chat),
          row('community', 'Open ${chat.communityName}', PPIcons.users),
          if (chat.isAdmin && !chat.isAnnounce) row('edit', 'Group name and who can send', PPIcons.sliders),
          if (!chat.isAnnounce) row('leave', 'Leave group', PPIcons.close, red: true),
          if (!chat.isAnnounce) row('report', 'Report group', PPIcons.shield),
          if (chat.isAdmin && !chat.isAnnounce) row('delete', 'Delete group', PPIcons.trash, red: true),
        ]);
      },
    );
    if (!mounted) return;
    switch (pick) {
      case 'mute':
        await muteOrUnmute(context, _hub, [chat.id], chat.isAnnounce ? chat.communityName : chat.name);
      case 'community':
        Navigator.pushNamed(context, Routes.communityHome, arguments: chat.communityId);
      case 'report':
        await reportOnline(context, kind: 'group', ref: chat.id, what: 'group', snapshot: '${chat.name} in ${chat.communityName}');
      case 'edit':
        await editGroupSheet(context, _hub, chat.id, chat.name, chat.adminsOnly);
      case 'leave':
        if (await confirmPP(context, title: 'Leave ${chat.name}?', confirm: 'Leave', danger: true) && mounted) {
          if (await chatTry(context, () => _hub.leaveGroup(chat.id)) && mounted) Navigator.pop(context);
        }
      case 'delete':
        if (await confirmPP(context, title: 'Delete ${chat.name}?', message: 'All its messages are deleted for everyone.', confirm: 'Delete', danger: true) && mounted) {
          if (await chatTry(context, () => _hub.deleteGroup(chat.id)) && mounted) Navigator.pop(context);
        }
    }
  }

  /// "Mute notifications" (or "Unmute", with how long it is muted) at the top of the ⋯ menu.
  Widget _muteRow(BuildContext ctx, ChatSummary chat) {
    final c = ctx.pp;
    final muted = _hub.isMuted(chat.id);
    return PPListRow(
      leading: PPIconBox(muted ? PPIcons.bell : PPIcons.bellOff, background: c.soft, color: c.ink),
      title: muted ? 'Unmute notifications' : 'Mute notifications',
      subtitle: mutedLabel(_hub, [chat.id]),
      onTap: () => Navigator.pop(ctx, 'mute'),
    );
  }

  /// ⋯ in a direct chat: report or block the other person.
  Future<void> _personMenu(ChatSummary chat) async {
    final peer = chat.peerId;
    if (peer == null) return;
    final blocked = _hub.isBlocked(peer);
    final pick = await showPPSheet<String>(
      context,
      title: chat.name,
      builder: (ctx) {
        final c = ctx.pp;
        Widget row(String key, String title, String icon, {bool red = false}) =>
            PPListRow(leading: PPIconBox(icon, background: red ? c.clayT : c.soft, color: red ? c.clay : c.ink), title: title, onTap: () => Navigator.pop(ctx, key));
        return PPGroup(children: [
          _muteRow(ctx, chat),
          row('report', 'Report ${chat.name}', PPIcons.shield),
          blocked ? row('unblock', 'Unblock ${chat.name}', PPIcons.check) : row('block', 'Block ${chat.name}', PPIcons.close, red: true),
        ]);
      },
    );
    if (!mounted) return;
    switch (pick) {
      case 'mute':
        await muteOrUnmute(context, _hub, [chat.id], chat.name);
      case 'report':
        await reportOnline(context, kind: 'user', ref: peer, what: chat.name, userId: peer, userName: chat.name);
      case 'block':
        await blockPerson(context, peer, chat.name);
      case 'unblock':
        await unblockPerson(context, peer, chat.name);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return ListenableBuilder(
      listenable: Listenable.merge([_hub, _hub.photos]),
      builder: (context, _) {
        final chat = _hub.chat(_id);
        // hide messages from people the user blocked (in groups) and messages they reported
        final hidden = context.appRead.community.hidden;
        final list = _hub.messages(_id)?.where((m) => (chat?.isDm ?? false ? true : !_hub.isBlocked(m.userId)) && !hidden.contains('msg|${m.id}')).toList();
        if (chat?.isDm == true && chat!.peerId != null && _hub.profileOf(chat.peerId).name.isEmpty) _hub.ensureProfiles({chat.peerId!});
        final group = chat != null && !chat.isDm;
        final title = chat?.name ?? '';
        final handle = chat?.isDm == true ? _hub.profileOf(chat!.peerId).username : null;
        final sub = chat == null ? '' : (chat.isDm ? (handle != null ? '@$handle' : 'Direct message') : chat.communityName);
        return Scaffold(
          backgroundColor: c.ground,
          body: SafeArea(
            child: Column(children: [
              // header
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
                child: Row(children: [
                  PPIconButton(PPIcons.back, label: 'Back', onTap: () => Navigator.maybePop(context)),
                  const SizedBox(width: 10),
                  if (chat != null) ChatAvatar(avatarId: chat.isDm ? chat.avatarId : (chat.avatarId ?? chat.communityAvatar), name: title, size: 40, announce: chat.isAnnounce),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Flexible(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: PPText.text(16.5, weight: 700, color: c.ink))),
                        if (_hub.isMuted(_id)) ...[const SizedBox(width: 5), PPIcon(PPIcons.bellOff, size: 15, color: c.muted, semanticLabel: 'Muted')],
                      ]),
                      if (sub.isNotEmpty) Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: PPText.xs.copyWith(color: c.muted)),
                    ]),
                  ),
                  if (group) PPIconButton(PPIcons.more, label: 'Group options', background: Colors.transparent, onTap: () => _groupMenu(chat)),
                  if (chat != null && chat.isDm) PPIconButton(PPIcons.more, label: 'Options', background: Colors.transparent, onTap: () => _personMenu(chat)),
                ]),
              ),
              Expanded(
                child: list == null
                    ? (_hub.online
                        ? const Center(child: SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 3)))
                        : Center(child: Text('Sign in to an online account to chat.', style: PPText.sm.copyWith(color: c.muted))))
                    : list.isEmpty
                        ? Center(child: Padding(padding: const EdgeInsets.all(32), child: Text(chat?.isDm == true ? 'Say hello 👋' : 'No messages yet', style: PPText.sm.copyWith(color: c.muted))))
                        : ListView.builder(
                            controller: _scroll,
                            reverse: true,
                            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                            itemCount: list.length + 1,
                            itemBuilder: (context, i) {
                              if (i == list.length) {
                                return list.length >= 80 && _more
                                    ? Center(
                                        child: PPPillButton('Load earlier messages', onTap: () async {
                                          final more = await _hub.loadEarlier(_id);
                                          if (mounted && !more) setState(() => _more = false);
                                        }),
                                      )
                                    : const SizedBox(height: 4);
                              }
                              final m = list[list.length - 1 - i];
                              final prev = list.length - 2 - i >= 0 ? list[list.length - 2 - i] : null;
                              final newDay = prev == null || prev.at.day != m.at.day || prev.at.month != m.at.month || prev.at.year != m.at.year;
                              final sameSender = !newDay && !prev.system && prev.userId == m.userId;
                              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                if (newDay) _DayChip(m.at),
                                _bubble(context, m, chat, list, showName: group && !sameSender),
                              ]);
                            },
                          ),
              ),
              _composer(context, chat),
            ]),
          ),
        );
      },
    );
  }

  Widget _bubble(BuildContext context, ChatMessage m, ChatSummary? chat, List<ChatMessage> all, {required bool showName}) {
    final c = context.pp;
    if (m.system) {
      return Center(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 6),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(999)),
          child: Text(m.body, textAlign: TextAlign.center, style: PPText.xs.copyWith(color: c.muted)),
        ),
      );
    }
    final mine = m.userId == _hub.myId;
    final who = _hub.profileOf(m.userId);
    final nameColor = _names[(m.userId ?? '').hashCode.abs() % _names.length];
    final reply = m.replyTo == null ? null : all.where((x) => x.id == m.replyTo).firstOrNull;
    final photoKey = m.photo;
    final photo = photoKey == null ? null : _hub.photos.fileFor(photoKey);
    final bubble = Container(
      constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .76),
      margin: EdgeInsets.only(top: showName ? 8 : 3),
      padding: const EdgeInsets.fromLTRB(10, 7, 10, 6),
      decoration: BoxDecoration(
        color: mine ? const Color(0xFFFBEBB8) : c.surface,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(16),
          topRight: const Radius.circular(16),
          bottomLeft: Radius.circular(mine ? 16 : 4),
          bottomRight: Radius.circular(mine ? 4 : 16),
        ),
        border: mine ? null : Border.all(color: c.line),
      ),
      child: IntrinsicWidth(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        if (showName && !mine) Text(who.name.isEmpty ? '…' : who.name, style: PPText.text(12.5, weight: 700, color: nameColor)),
        if (reply != null)
          Container(
            margin: const EdgeInsets.only(top: 3, bottom: 4),
            padding: const EdgeInsets.fromLTRB(8, 5, 8, 5),
            decoration: BoxDecoration(color: c.ink.withValues(alpha: .06), borderRadius: BorderRadius.circular(8), border: Border(left: BorderSide(color: nameColor, width: 3))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(reply.userId == _hub.myId ? 'You' : _hub.profileOf(reply.userId).name, style: PPText.text(11.5, weight: 700, color: c.ink2)),
              Text(reply.deleted ? 'This message was deleted' : (reply.body.isEmpty ? 'Photo' : reply.body), maxLines: 2, overflow: TextOverflow.ellipsis, style: PPText.xs.copyWith(color: c.ink2)),
            ]),
          ),
        if (m.deleted)
          Text('This message was deleted', style: PPText.text(14, color: c.muted).copyWith(fontStyle: FontStyle.italic))
        else ...[
          if (photoKey != null)
            Padding(
              padding: const EdgeInsets.only(top: 3, bottom: 4),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: photo == null
                    ? Container(width: 200, height: 150, color: c.soft, child: const Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))))
                    : GestureDetector(
                        onTap: () => _viewPhoto(photo),
                        child: Image.file(photo, width: 220, fit: BoxFit.cover, cacheWidth: 660),
                      ),
              ),
            ),
          if (m.body.isNotEmpty) Text(m.body, style: PPText.text(15, color: c.ink, height: 20)),
        ],
        Align(alignment: Alignment.bottomRight, child: Text(Fmt.time(m.at), style: PPText.text(10.5, color: c.muted))),
      ])),
    );
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: SwipeToReply(
        enabled: !m.deleted && (chat?.canSend ?? false) && !_hub.suspended,
        onReply: () => setState(() => _replyTo = m),
        child: GestureDetector(onLongPress: m.deleted ? null : () => _actions(m, chat), child: Semantics(label: '${mine ? 'You' : who.name}: ${m.deleted ? 'deleted message' : m.body}', child: bubble)),
      ),
    );
  }

  void _viewPhoto(File f) => showDialog<void>(
        context: context,
        barrierColor: Colors.black87,
        builder: (ctx) => GestureDetector(onTap: () => Navigator.pop(ctx), child: InteractiveViewer(child: Center(child: Image.file(f)))),
      );

  Widget _composer(BuildContext context, ChatSummary? chat) {
    final c = context.pp;
    if (chat == null) return const SizedBox(height: 12);
    if (chat.isDm && _hub.isBlocked(chat.peerId)) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
        color: c.surface,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('You blocked ${chat.name}', textAlign: TextAlign.center, style: PPText.sm.copyWith(color: c.muted)),
          const SizedBox(height: 8),
          PPButton('Unblock', kind: PPButtonKind.outline, height: 40, expand: false, onTap: () => unblockPerson(context, chat.peerId!, chat.name)),
        ]),
      );
    }
    if (_hub.suspended) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
        color: c.surface,
        child: Text('Your account is suspended ${_hub.suspendedUntil == null ? '' : '${suspendedFor(_hub.suspendedUntil)} '}for breaking the community rules, so you can\'t send messages.', textAlign: TextAlign.center, style: PPText.sm.copyWith(color: c.muted)),
      );
    }
    if (!(chat.canSend)) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
        color: c.surface,
        child: Text('Only admins can send messages here', textAlign: TextAlign.center, style: PPText.sm.copyWith(color: c.muted)),
      );
    }
    final reply = _replyTo;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      decoration: BoxDecoration(color: c.ground, border: Border(top: BorderSide(color: c.line))),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (reply != null)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
            decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              Expanded(
                child: Text('Replying to ${reply.userId == _hub.myId ? 'yourself' : _hub.profileOf(reply.userId).name}: ${reply.body.isEmpty ? 'Photo' : reply.body}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: PPText.xs.copyWith(color: c.ink2)),
              ),
              PPIconButton(PPIcons.close, label: 'Cancel reply', size: 32, background: Colors.transparent, onTap: () => setState(() => _replyTo = null)),
            ]),
          ),
        if (_photo != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.file(_photo!, width: 64, height: 64, fit: BoxFit.cover)),
              const SizedBox(width: 8),
              Expanded(child: Text('Photo ready to send', style: PPText.xs.copyWith(color: c.ink2))),
              PPIconButton(PPIcons.close, label: 'Remove photo', size: 32, background: Colors.transparent, onTap: () => setState(() => _photo = null)),
            ]),
          ),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          PPIconButton(PPIcons.camera, label: 'Add a photo', onTap: _pickPhoto),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(22), border: Border.all(color: c.line)),
              child: TextField(
                controller: _text,
                minLines: 1,
                maxLines: 5,
                maxLength: 2000,
                textCapitalization: TextCapitalization.sentences,
                style: PPText.text(15, color: c.ink),
                decoration: InputDecoration(hintText: 'Message', counterText: '', border: InputBorder.none, hintStyle: PPText.text(15, color: c.muted)),
              ),
            ),
          ),
          const SizedBox(width: 8),
          PPTap(
            onTap: _sending ? null : _send,
            semanticLabel: 'Send',
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: c.btn, shape: BoxShape.circle),
              child: Center(
                child: _sending
                    ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: c.btnFg))
                    : PPIcon(PPIcons.send, size: 20, color: c.btnFg),
              ),
            ),
          ),
        ]),
      ]),
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip(this.at);
  final DateTime at;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final now = DateTime.now();
    final d = DateTime(at.year, at.month, at.day);
    final days = DateTime(now.year, now.month, now.day).difference(d).inDays;
    final label = days == 0 ? 'Today' : days == 1 ? 'Yesterday' : Fmt.date(at, withYear: at.year != now.year);
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 10),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(color: c.soft, borderRadius: BorderRadius.circular(999)),
        child: Text(label, style: PPText.text(11.5, weight: 600, color: c.ink2)),
      ),
    );
  }
}

/// Rename a group and choose whether only admins can send.
Future<void> editGroupSheet(BuildContext context, ChatHub hub, String chatId, String name, bool adminsOnly) async {
  final ctl = TextEditingController(text: name);
  var only = adminsOnly;
  final ok = await showPPSheet<bool>(
    context,
    title: 'Group',
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PPField(label: 'Name', controller: ctl),
        const SizedBox(height: 10),
        PPSwitchRow(label: 'Only admins can send messages', value: only, onChanged: (v) => set(() => only = v)),
        const SizedBox(height: 16),
        PPButton('Save', onTap: () => Navigator.pop(ctx, true)),
      ]),
    ),
  );
  final text = ctl.text.trim();
  disposeAfterSheet([ctl]);
  if (ok != true || !context.mounted) return;
  if (text.length < 2) return toastPP(context, 'Please add a name');
  await chatTry(context, () => hub.updateGroup(chatId, text, only), done: 'Saved');
}

/// Swipe a message to the left to reply to it (like long-press, Reply). A reply arrow fades in
/// beside the bubble; letting go past the mark starts the reply.
class SwipeToReply extends StatefulWidget {
  const SwipeToReply({super.key, required this.child, required this.onReply, this.enabled = true});
  final Widget child;
  final VoidCallback onReply;
  final bool enabled;
  @override
  State<SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<SwipeToReply> with SingleTickerProviderStateMixin {
  static const _mark = 56.0, _max = 84.0;
  late final _back = AnimationController(vsync: this, duration: const Duration(milliseconds: 180));
  double _dx = 0, _from = 0;
  bool _armed = false;

  @override
  void initState() {
    super.initState();
    _back.addListener(() => setState(() => _dx = _from * (1 - Curves.easeOut.transform(_back.value))));
  }

  @override
  void dispose() {
    _back.dispose();
    super.dispose();
  }

  void _move(DragUpdateDetails d) {
    _back.stop();
    setState(() => _dx = (_dx + d.delta.dx).clamp(-_max, 0));
    final armed = _dx <= -_mark;
    if (armed && !_armed) HapticFeedback.selectionClick();
    _armed = armed;
  }

  void _end([DragEndDetails? _]) {
    if (_armed) widget.onReply();
    _armed = false;
    _from = _dx;
    _back.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    final c = context.pp;
    final t = (-_dx / _mark).clamp(0.0, 1.0);
    return GestureDetector(
      onHorizontalDragUpdate: _move,
      onHorizontalDragEnd: _end,
      onHorizontalDragCancel: _end,
      child: Stack(clipBehavior: Clip.none, alignment: Alignment.centerRight, children: [
        Positioned(
          right: -6,
          child: Opacity(
            opacity: t,
            child: Transform.scale(
              scale: .6 + .4 * t,
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(color: _armed ? PPColors.yolk : c.surface, shape: BoxShape.circle, border: Border.all(color: c.line)),
                child: Center(child: Transform.flip(flipX: true, child: PPIcon(PPIcons.send, size: 16, color: c.ink))),
              ),
            ),
          ),
        ),
        Transform.translate(offset: Offset(_dx, 0), child: widget.child),
      ]),
    );
  }
}
