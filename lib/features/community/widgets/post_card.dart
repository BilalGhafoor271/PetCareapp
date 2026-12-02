import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../community_store.dart';
import 'common.dart';

/// A post in a room. Compact on the tab (tap opens the room); [expanded] shows replies and a reply box.
class PostCard extends StatefulWidget {
  const PostCard({super.key, required this.post, this.roomName, this.onOpen, this.expanded = false});
  final Post post;
  final String? roomName;
  final VoidCallback? onOpen;
  final bool expanded;
  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard> {
  final _reply = TextEditingController();
  bool _showReplies = false;

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  void _sendReply() {
    final t = _reply.text.trim();
    if (t.isEmpty) return;
    final app = context.appRead;
    app.community.addReply(widget.post.id, t, app.account.firstName);
    _reply.clear();
    setState(() => _showReplies = true);
    FocusScope.of(context).unfocus();
  }

  Future<void> _more() async {
    final p = widget.post;
    final store = context.appRead.community;
    final act = await showPPSheet<String>(
      context,
      title: p.mine ? 'Your post' : 'Post',
      builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PPButton('Share', kind: PPButtonKind.secondary, icon: PPIcons.share, onTap: () => Navigator.pop(ctx, 'share')),
        const SizedBox(height: 8),
        if (p.mine)
          PPButton('Delete post', kind: PPButtonKind.danger, icon: PPIcons.trash, onTap: () => Navigator.pop(ctx, 'delete'))
        else
          PPButton('Report post', kind: PPButtonKind.danger, icon: PPIcons.warn, onTap: () => Navigator.pop(ctx, 'report')),
      ]),
    );
    if (!mounted) return;
    switch (act) {
      case 'share':
        shareText('${p.who} on PawPilot:\n\n${p.text}');
      case 'delete':
        if (await confirmPP(context, title: 'Delete this post?', confirm: 'Delete', danger: true)) store.deletePost(p.id);
      case 'report':
        await showReportSheet(context, kind: 'post', ref: p.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final p = widget.post;
    final open = widget.expanded;
    final replies = open ? p.replies : const <Reply>[];
    final shown = _showReplies ? replies : replies.take(2).toList();
    return PPCard(
      onTap: open ? null : widget.onOpen,
      semanticLabel: open ? null : 'Post by ${p.who}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          OtherPetAvatar(p.avatar, size: 40, background: c.ground, label: p.petName.isEmpty ? p.by : p.petName),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.who, style: PPText.text(15, weight: 800, color: c.ink)),
              Text([if (widget.roomName != null) widget.roomName!, Fmt.ago(p.t)].join(' · '), style: PPText.caption.copyWith(color: c.muted)),
            ]),
          ),
          if (open) PPIconButton(_dots, label: 'More', size: 36, iconSize: 18, background: Colors.transparent, color: c.muted, onTap: _more),
        ]),
        const SizedBox(height: 10),
        Text(p.text, style: PPText.body.copyWith(color: c.ink)),
        const SizedBox(height: 4),
        Row(children: [
          _LikeButton(liked: p.liked, count: p.likeCount, onTap: () => context.appRead.community.toggleLike(p.id)),
          const SizedBox(width: 16),
          PPIcon(PPIcons.msg, size: 18, color: c.ink2),
          const SizedBox(width: 6),
          Text('${p.replies.length} ${p.replies.length == 1 ? 'reply' : 'replies'}', style: PPText.text(14, weight: 700, color: c.ink2)),
        ]),
        if (open) ...[
          for (final r in shown)
            Container(
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: BoxDecoration(color: r.mine ? c.tanSoft : c.soft, borderRadius: BorderRadius.circular(14)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${r.mine ? 'You' : r.by} · ${Fmt.ago(r.t)}', style: PPText.caption.copyWith(color: c.muted, fontSize: 12)),
                Text(r.text, style: PPText.text(15, color: c.ink)),
              ]),
            ),
          if (replies.length > shown.length)
            PPTap(
              onTap: () => setState(() => _showReplies = true),
              semanticLabel: 'Show all replies',
              child: Padding(padding: const EdgeInsets.only(top: 8), child: Text('Show all ${replies.length} replies', style: PPText.label.copyWith(color: c.ink))),
            ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: PPField(controller: _reply, hint: 'Write a reply', textInputAction: TextInputAction.send, onSubmitted: (_) => _sendReply())),
            const SizedBox(width: 8),
            PPIconButton(PPIcons.send, label: 'Send reply', background: c.ink, color: c.onInk, onTap: _sendReply),
          ]),
        ],
      ]),
    );
  }
}

const _dots = '<svg viewBox="0 0 24 24" fill="currentColor"><circle cx="5" cy="12" r="2"/><circle cx="12" cy="12" r="2"/><circle cx="19" cy="12" r="2"/></svg>';

class _LikeButton extends StatelessWidget {
  const _LikeButton({required this.liked, required this.count, required this.onTap});
  final bool liked;
  final int count;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final color = liked ? c.red : c.ink2;
    return PPTap(
      onTap: onTap,
      selected: liked,
      semanticLabel: liked ? 'Unlike, $count likes' : 'Like, $count likes',
      child: AnimatedScale(
        scale: liked ? 1.08 : 1,
        duration: PPMotion.select,
        curve: PPMotion.spring,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          PPIcon(liked ? PPIcons.heartFilled : PPIcons.heart, size: 18, color: color),
          const SizedBox(width: 6),
          Text('$count', style: PPText.text(14, weight: 700, color: color)),
        ]),
      ),
    );
  }
}
