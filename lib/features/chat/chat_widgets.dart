import 'package:material_ui/material_ui.dart';

import '../../core/avatar/avatar_catalog.dart';
import '../../core/format.dart';
import '../../core/routes.dart';
import '../../core/widgets/widgets.dart';
import '../../data/app_services.dart';
import 'chat_hub.dart';

/// A community, group or person picture: their avatar on a soft circle (or rounded square for a
/// community), the first letter of the name when there is none, a megaphone for announcements.
class ChatAvatar extends StatelessWidget {
  const ChatAvatar({super.key, this.avatarId, required this.name, this.size = 48, this.square = false, this.announce = false});
  final String? avatarId;
  final String name;
  final double size;
  final bool square;
  final bool announce;

  static const _tints = ['#F8E7B9', '#DCE8F5', '#D9EDDF', '#F7DCD4', '#EADFF3', '#F3E6D3'];

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final tint = hexColor(_tints[name.isEmpty ? 0 : name.codeUnitAt(0) % _tints.length]);
    final id = avatarId;
    final Widget inner;
    if (announce) {
      inner = Center(child: PPIcon(PPIcons.bell, size: size * .46, color: const Color(0xFF1F1B16)));
    } else if (id != null && stickerById(id) != null) {
      inner = Padding(padding: EdgeInsets.only(top: size * .08), child: StickerImage(id, fit: BoxFit.cover, alignment: Alignment.topCenter, cacheWidth: (size * 3).round()));
    } else {
      final letter = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
      inner = Center(child: Text(letter, style: PPText.text(size * .42, weight: 700, color: c.ink)));
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: announce ? const Color(0xFFF5C443) : tint,
        borderRadius: BorderRadius.circular(square ? size * .28 : size / 2),
      ),
      clipBehavior: Clip.antiAlias,
      child: inner,
    );
  }
}

/// "9:41 AM" today, "Yesterday", "Mon" this week, else "Dec 3".
String chatTime(DateTime d) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  final days = today.difference(day).inDays;
  if (days == 0) return Fmt.time(d);
  if (days == 1) return 'Yesterday';
  if (days < 7) return const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][d.weekday - 1];
  return Fmt.date(d);
}

/// Runs a chat action and shows why when it isn't possible. True when it worked.
Future<bool> chatTry(BuildContext context, Future<void> Function() run, {String? done}) async {
  try {
    await run();
    if (done != null && context.mounted) toastPP(context, done);
    return true;
  } on ChatError catch (e) {
    if (context.mounted) toastPP(context, e.message);
  } catch (e) {
    if (context.mounted) toastPP(context, 'Something went wrong. Try again.');
  }
  return false;
}

/// A row in a chat list: picture, name, last message, time and unread count.
class ChatRow extends StatelessWidget {
  const ChatRow({super.key, required this.avatar, required this.title, required this.subtitle, this.time, this.unread = 0, this.onTap, this.onLongPress, this.trailing, this.muted = false});
  final Widget avatar;
  final String title, subtitle;
  final DateTime? time;
  final int unread;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Widget? trailing;
  final bool muted; // a bell with a line through it, and a grey unread count

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final badge = muted ? c.muted : c.moss;
    return PPTap(
      onTap: onTap,
      onLongPress: onLongPress,
      semanticLabel: [title, subtitle, if (unread > 0) '$unread unread', if (muted) 'muted'].join(', '),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(children: [
          avatar,
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: PPText.text(15.5, weight: 700, color: c.ink)),
              const SizedBox(height: 2),
              Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: PPText.text(13.5, color: unread > 0 ? c.ink2 : c.muted, weight: unread > 0 ? 600 : 400)),
            ]),
          ),
          const SizedBox(width: 8),
          trailing ??
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                if (time != null) Text(chatTime(time!), style: PPText.text(12, color: unread > 0 ? badge : c.muted, weight: unread > 0 ? 700 : 400)),
                const SizedBox(height: 4),
                if (unread > 0 || muted)
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    if (muted) PPIcon(PPIcons.bellOff, size: 16, color: c.muted),
                    if (muted && unread > 0) const SizedBox(width: 4),
                    if (unread > 0)
                  Container(
                    constraints: const BoxConstraints(minWidth: 22),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: badge, borderRadius: BorderRadius.circular(999)),
                    child: Text(unread > 99 ? '99+' : '$unread', textAlign: TextAlign.center, style: PPText.text(11.5, weight: 700, color: Colors.white)),
                  ),
                  ])
                else
                  const SizedBox(height: 18),
              ]),
        ]),
      ),
    );
  }
}

/// A direct chat in the list.
class DirectRow extends StatelessWidget {
  const DirectRow(this.chat, {super.key});
  final ChatSummary chat;
  @override
  Widget build(BuildContext context) => ChatRow(
        avatar: ChatAvatar(avatarId: chat.avatarId, name: chat.name),
        title: chat.name,
        subtitle: chat.preview,
        time: chat.lastKind == null ? null : chat.lastAt,
        unread: chat.unread,
        muted: context.app.chats.isMuted(chat.id),
        onTap: () => Navigator.pushNamed(context, Routes.conversation, arguments: chat.id),
        onLongPress: () => chatListOptions(context, context.appRead.chats, title: chat.name, ids: [chat.id], unread: chat.unread),
      );
}

/// "Muted until 6:30 pm", "Muted until Tue", "Muted" (until turned back on), or null when not muted.
String? mutedLabel(ChatHub hub, Iterable<String> ids) {
  if (ids.isEmpty || !ids.every(hub.isMuted)) return null;
  DateTime? last;
  for (final id in ids) {
    final u = hub.mutedUntil(id);
    if (u == null) return 'Muted';
    if (last == null || u.isAfter(last)) last = u;
  }
  return 'Muted until ${_when(last!)}';
}

/// 2:41 AM (today), tomorrow 2:41 AM, Thu 2:41 AM (this week), or the date.
String _when(DateTime d) {
  final now = DateTime.now();
  final days = DateTime(d.year, d.month, d.day).difference(DateTime(now.year, now.month, now.day)).inDays;
  if (days <= 0) return Fmt.time(d);
  if (days == 1) return 'tomorrow ${Fmt.time(d)}';
  if (days < 7) return '${const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][d.weekday - 1]} ${Fmt.time(d)}';
  return Fmt.date(d);
}

/// Mute (8 hours, 1 week, always — like WhatsApp) or unmute the chats. [name] is what the toast calls them.
Future<void> muteOrUnmute(BuildContext context, ChatHub hub, List<String> ids, String name) async {
  if (ids.isEmpty) return;
  if (ids.every(hub.isMuted)) {
    await chatTry(context, () => hub.unmuteChats(ids), done: 'Notifications on for $name');
    return;
  }
  final pick = await showPPSheet<String>(
    context,
    title: 'Mute notifications',
    builder: (ctx) {
      final c = ctx.pp;
      Widget row(String key, String title) => PPListRow(leading: PPIconBox(PPIcons.bellOff, background: c.soft, color: c.ink), title: title, onTap: () => Navigator.pop(ctx, key));
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('No notifications for new messages from $name. You can still see them in the app.', style: PPText.sm.copyWith(color: c.ink2)),
        const SizedBox(height: 12),
        PPGroup(children: [row('8h', '8 hours'), row('1w', '1 week'), row('always', 'Always')]),
      ]);
    },
  );
  if (pick == null || !context.mounted) return;
  final Duration? time = switch (pick) { '8h' => const Duration(hours: 8), '1w' => const Duration(days: 7), _ => null };
  await chatTry(context, () => hub.muteChats(ids, time), done: '$name muted');
}

/// Long-press on a chat (or a whole community) in a list: mute or unmute, and mark as read.
/// [extra] adds rows of its own (key, title, icon) and gets the picked key back.
Future<void> chatListOptions(BuildContext context, ChatHub hub, {required String title, required List<String> ids, required int unread, List<(String, String, String)> extra = const [], void Function(String key)? onExtra}) async {
  final muted = ids.isNotEmpty && ids.every(hub.isMuted);
  final pick = await showPPSheet<String>(
    context,
    title: title,
    builder: (ctx) {
      final c = ctx.pp;
      return PPGroup(children: [
        PPListRow(
          leading: PPIconBox(muted ? PPIcons.bell : PPIcons.bellOff, background: c.soft, color: c.ink),
          title: muted ? 'Unmute notifications' : 'Mute notifications',
          subtitle: mutedLabel(hub, ids),
          onTap: () => Navigator.pop(ctx, 'mute'),
        ),
        if (unread > 0) PPListRow(leading: PPIconBox(PPIcons.check, background: c.soft, color: c.ink), title: 'Mark as read', onTap: () => Navigator.pop(ctx, 'read')),
        for (final (key, label, icon) in extra) PPListRow(leading: PPIconBox(icon, background: c.soft, color: c.ink), title: label, onTap: () => Navigator.pop(ctx, key)),
      ]);
    },
  );
  if (pick == null || !context.mounted) return;
  switch (pick) {
    case 'mute':
      await muteOrUnmute(context, hub, ids, title);
    case 'read':
      await chatTry(context, () => hub.markAllRead(ids));
    default:
      onExtra?.call(pick);
  }
}

/// Opens (or starts) the direct chat with someone.
Future<void> openDirectChat(BuildContext context, ChatHub hub, String userId) async {
  String? id;
  final ok = await chatTry(context, () async => id = await hub.directChat(userId));
  if (ok && id != null && context.mounted) await Navigator.pushNamed(context, Routes.conversation, arguments: id);
}

/// Sends [text] to a chat the user picks (their groups and direct chats). Returns whether it was sent.
Future<bool> sendToChat(BuildContext context, ChatHub hub, String text) async {
  await hub.refresh();
  if (!context.mounted) return false;
  final list = hub.chats.where((c) => c.canSend).toList();
  if (list.isEmpty) {
    toastPP(context, 'Join a community or start a chat first');
    return false;
  }
  final pick = await showPPSheet<ChatSummary>(
    context,
    title: 'Send to a chat',
    builder: (ctx) => Column(children: [
      for (final ch in list)
        ChatRow(
          avatar: ChatAvatar(avatarId: ch.isDm ? ch.avatarId : (ch.avatarId ?? ch.communityAvatar), name: ch.name, announce: ch.isAnnounce, size: 42),
          title: ch.name,
          subtitle: ch.isDm ? 'Direct message' : ch.communityName,
          onTap: () => Navigator.pop(ctx, ch),
        ),
    ]),
  );
  if (pick == null || !context.mounted) return false;
  return chatTry(context, () => hub.send(pick.id, text: text), done: 'Sent to ${pick.name}');
}

/// Shown instead of chats when they are not connected. Signed in on the phone but the online
/// login is missing: try again, or log in again.
class ChatsOffline extends StatefulWidget {
  const ChatsOffline({super.key});
  @override
  State<ChatsOffline> createState() => _ChatsOfflineState();
}

class _ChatsOfflineState extends State<ChatsOffline> {
  bool _busy = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    // try once by itself first
    WidgetsBinding.instance.addPostFrameCallback((_) => _retry(quiet: true));
  }

  Future<void> _retry({bool quiet = false}) async {
    if (!mounted || _busy) return;
    final app = context.appRead;
    if (!app.online || !app.signedIn) return;
    setState(() => _busy = true);
    final ok = await app.reconnectChats();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failed = !ok;
    });
    if (!ok && !quiet) toastPP(context, 'Still not connected. Check the internet, or log in again.');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    if (!app.online) return const PPEmpty('Chats need an internet connection. Connect and open Petlee again.');
    return PPCard(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PPIcon(PPIcons.users, size: 28, color: c.muted),
        const SizedBox(height: 10),
        Text(_busy ? 'Connecting your chats…' : 'Chats are not connected', textAlign: TextAlign.center, style: PPText.text(16, weight: 700, color: c.ink)),
        const SizedBox(height: 4),
        Text(
          _failed ? 'Your online login has ended on this phone. Log in again to use chats; your pets and records stay.' : 'Check the internet connection, then try again.',
          textAlign: TextAlign.center,
          style: PPText.sm.copyWith(color: c.muted),
        ),
        const SizedBox(height: 14),
        PPButton(_busy ? 'Connecting…' : 'Try again', height: 46, onTap: _busy ? null : _retry),
        if (_failed) ...[
          const SizedBox(height: 8),
          PPButton('Log in again', kind: PPButtonKind.outline, height: 46, onTap: () async {
            await context.appRead.signOut();
            if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
          }),
        ],
      ]),
    );
  }
}
