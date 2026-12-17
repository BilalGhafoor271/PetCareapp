import 'package:material_ui/material_ui.dart';

import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../chat_hub.dart';
import '../chat_safety.dart';
import '../chat_widgets.dart';
import '../../admin/admin_widgets.dart';

/// "Chats" in the Community tab: invitations, then the user's communities and direct chats, newest
/// first, with buttons to create or find a community.
class ChatsSection extends StatefulWidget {
  const ChatsSection({super.key});
  @override
  State<ChatsSection> createState() => _ChatsSectionState();
}

class _ChatsSectionState extends State<ChatsSection> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final app = context.appRead;
      app.saveChatProfile();
      app.chats.refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final hub = context.app.chats;
    return ListenableBuilder(
      listenable: hub,
      builder: (context, _) {
        if (!hub.online) {
          return const Padding(padding: EdgeInsets.only(top: 16), child: ChatsOffline());
        }
        final rows = <(DateTime, Widget)>[];
        final byCommunity = <String, List<ChatSummary>>{};
        for (final ch in hub.chats) {
          if (ch.isDm) {
            rows.add((ch.lastAt, DirectRow(ch, key: ValueKey(ch.id))));
          } else {
            byCommunity.putIfAbsent(ch.communityId!, () => []).add(ch);
          }
        }
        for (final e in byCommunity.entries) {
          final list = e.value..sort((a, b) => b.lastAt.compareTo(a.lastAt));
          final top = list.first;
          final unread = list.fold(0, (n, x) => n + x.unread);
          rows.add((
            top.lastAt,
            ChatRow(
              key: ValueKey(e.key),
              avatar: ChatAvatar(avatarId: top.communityAvatar, name: top.communityName, square: true),
              title: top.communityName,
              subtitle: top.isAnnounce || top.lastKind == null ? top.preview : '${top.name} · ${top.preview}',
              time: top.lastAt,
              unread: unread,
              muted: list.every((x) => hub.isMuted(x.id)),
              onTap: () => Navigator.pushNamed(context, Routes.communityHome, arguments: e.key),
              onLongPress: () => chatListOptions(context, hub, title: top.communityName, ids: [for (final x in list) x.id], unread: unread),
            ),
          ));
        }
        rows.sort((a, b) => b.$1.compareTo(a.$1));
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SizedBox(height: 14),
          if (hub.isAdmin) ...[
            PPTap(
              onTap: () => Navigator.pushNamed(context, Routes.reviewReports),
              semanticLabel: 'Reports to review: ${hub.openReports}',
              child: PPNotice('Reports to review', kind: hub.openReports > 0 ? PPNoticeKind.amber : PPNoticeKind.sky, icon: PPIcons.shield, child: Row(children: [
                Expanded(child: Text(hub.openReports == 0 ? 'Reports to review: none right now' : '${hub.openReports} report${hub.openReports == 1 ? '' : 's'} to review', style: PPText.sm.copyWith(color: c.ink, fontWeight: FontWeight.w600))),
                const SizedBox(width: 8),
                PPIcon(PPIcons.chev, size: 18, color: c.ink),
              ])),
            ),
            const SizedBox(height: 10),
          ],
          if (hub.suspended) ...[
            PPNotice('Your account is suspended ${hub.suspendedUntil == null ? '' : '${suspendedFor(hub.suspendedUntil)} '}for breaking the community rules. You can read, but not send messages or post.', kind: PPNoticeKind.clay, icon: PPIcons.shield),
            const SizedBox(height: 10),
          ],
          if (hub.myUsernameLoaded && hub.myUsername == null) ...[
            const UsernameNudge(),
            const SizedBox(height: 10),
          ],
          for (final inv in hub.invites) ...[
            _InviteCard(inv),
            const SizedBox(height: 10),
          ],
          Row(children: [
            Expanded(child: PPButton('New community', icon: PPIcons.plus, height: 46, onTap: () => Navigator.pushNamed(context, Routes.newCommunity))),
            const SizedBox(width: 10),
            Expanded(child: PPButton('Find', kind: PPButtonKind.outline, icon: PPIcons.search, height: 46, onTap: () => Navigator.pushNamed(context, Routes.findCommunities))),
          ]),
          const SizedBox(height: 12),
          if (!hub.loaded && hub.problem == null)
            const Padding(padding: EdgeInsets.all(28), child: Center(child: SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 3))))
          else if (hub.problem != null && rows.isEmpty)
            Column(children: [
              const SizedBox(height: 12),
              Text(hub.problem!, textAlign: TextAlign.center, style: PPText.sm.copyWith(color: c.muted)),
              const SizedBox(height: 10),
              PPButton('Try again', kind: PPButtonKind.secondary, expand: false, height: 42, onTap: hub.refresh),
            ])
          else if (rows.isEmpty)
            PPCard(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 22),
              child: Column(children: [
                PPIcon(PPIcons.users, size: 28, color: c.muted),
                const SizedBox(height: 10),
                Text('No chats yet', style: PPText.text(16, weight: 700, color: c.ink), textAlign: TextAlign.center),
                const SizedBox(height: 4),
                Text('Create a community for your street, park or breed, or find one to join. Its people can chat in groups, like on WhatsApp.',
                    style: PPText.sm.copyWith(color: c.muted), textAlign: TextAlign.center),
              ]),
            )
          else
            PPCard(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), child: Column(children: [for (final r in rows) r.$2])),
          const SizedBox(height: 18),
        ]);
      },
    );
  }
}

/// "Sara invited you to Lahore Goldens" with Join and Decline.
class _InviteCard extends StatelessWidget {
  const _InviteCard(this.inv);
  final Invite inv;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final hub = context.app.chats;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: c.skyT, borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          ChatAvatar(avatarId: inv.avatarId, name: inv.name, size: 44, square: true),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${inv.invitedBy} invited you', style: PPText.xs.copyWith(color: c.ink2)),
              Text(inv.name, style: PPText.text(15.5, weight: 700, color: c.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
              Text('${inv.members} ${inv.members == 1 ? 'member' : 'members'}', style: PPText.xs.copyWith(color: c.muted)),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: PPButton('Join', height: 42, onTap: () async {
              if (await chatTry(context, () => hub.answerInvite(inv.communityId, true), done: 'You joined ${inv.name}') && context.mounted) {
                Navigator.pushNamed(context, Routes.communityHome, arguments: inv.communityId);
              }
            }),
          ),
          const SizedBox(width: 10),
          Expanded(child: PPButton('Decline', kind: PPButtonKind.outline, height: 42, onTap: () => chatTry(context, () => hub.answerInvite(inv.communityId, false)))),
        ]),
      ]),
    );
  }
}

/// Messages (the chat button in the Community tab, and the inbox): every chat, newest first,
/// like WhatsApp's Chats list. Older chats with rescues (kept on this phone) are listed below.
class DirectMessagesScreen extends StatefulWidget {
  const DirectMessagesScreen({super.key});
  @override
  State<DirectMessagesScreen> createState() => _DirectMessagesScreenState();
}

class _DirectMessagesScreenState extends State<DirectMessagesScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.appRead.chats.refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final hub = app.chats;
    final threads = app.community.sortedThreads;
    final all = [...hub.chats]..sort((a, b) => b.lastAt.compareTo(a.lastAt));
    return PPSubPage(
      title: 'Messages',
      gap: 12,
      children: [
        if (!hub.online)
          const ChatsOffline()
        else if (all.isEmpty)
          const PPEmpty('No messages yet. Join a community, or tap "Message" on a breeding listing or on someone in a community.')
        else
          PPCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(children: [
              for (final ch in all)
                ch.isDm
                    ? DirectRow(ch, key: ValueKey(ch.id))
                    : ChatRow(
                        key: ValueKey(ch.id),
                        avatar: ChatAvatar(avatarId: ch.avatarId ?? ch.communityAvatar, name: ch.name, announce: ch.isAnnounce),
                        title: ch.isAnnounce ? ch.communityName : '${ch.name} · ${ch.communityName}',
                        subtitle: ch.isAnnounce ? 'Announcements: ${ch.preview}' : ch.preview,
                        time: ch.lastKind == null ? null : ch.lastAt,
                        unread: ch.unread,
                        muted: hub.isMuted(ch.id),
                        onTap: () => Navigator.pushNamed(context, Routes.conversation, arguments: ch.id),
                        onLongPress: () => chatListOptions(context, hub, title: ch.isAnnounce ? ch.communityName : ch.name, ids: [ch.id], unread: ch.unread),
                      ),
            ]),
          ),
        if (threads.isNotEmpty) ...[
          const PPGroupLabel('Rescue chats on this phone'),
          PPCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(children: [
              for (final t in threads)
                ChatRow(
                  key: ValueKey(t.id),
                  avatar: ChatAvatar(name: t.peerShort),
                  title: t.about.isEmpty ? t.peerShort : '${t.peerShort} · ${t.about}',
                  subtitle: t.last == null ? 'Say hello' : '${t.last!.mine ? 'You: ' : ''}${t.last!.text.isEmpty ? 'Photo' : t.last!.text}',
                  time: t.last?.t,
                  unread: t.unread,
                  onTap: () => Navigator.pushNamed(context, Routes.thread, arguments: t.id),
                ),
            ]),
          ),
        ],
      ],
    );
  }
}
