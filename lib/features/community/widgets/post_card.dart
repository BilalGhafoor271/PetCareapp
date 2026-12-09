import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../../core/avatar/sample_photos.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../community_store.dart';
import 'common.dart';

/// A post (design `post()`): person photo with a small pet badge, name, room · time, text, likes and replies.
/// On the tab, tapping opens the room ([onOpen]). In a room, [expanded] shows the replies and a reply box;
/// other posts open theirs when "N replies" is tapped.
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
  late bool _open = widget.expanded;
  bool _all = false;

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
    setState(() => _all = true);
    FocusScope.of(context).unfocus();
  }

  Future<void> _more() async {
    final p = widget.post;
    final store = context.appRead.community;
    final act = await showPPSheet<String>(
      context,
      title: p.mine ? 'Your post' : 'Post',
      builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PPButton('Share', kind: PPButtonKind.secondary, icon: PPIcons.upload, onTap: () => Navigator.pop(ctx, 'share')),
        const SizedBox(height: 8),
        if (p.mine)
          PPButton('Delete post', kind: PPButtonKind.danger, icon: PPIcons.trash, onTap: () => Navigator.pop(ctx, 'delete'))
        else
          PPButton('Report post', kind: PPButtonKind.danger, icon: PPIcons.flag, onTap: () => Navigator.pop(ctx, 'report')),
      ]),
    );
    if (!mounted) return;
    switch (act) {
      case 'share':
        shareText('${p.who} on Petlee:\n\n${p.text}');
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
    final me = context.app.account.firstName;
    final replies = p.replies;
    final shown = _all ? replies : replies.take(2).toList();
    final sub = [if (widget.roomName != null) widget.roomName!, if (p.area.isNotEmpty) p.area, widget.roomName != null ? agoShort(p.t) : agoLong(p.t)].join(' · ');
    return PPCard(
      onTap: widget.onOpen,
      semanticLabel: widget.onOpen == null ? null : 'Post by ${p.who}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          PersonPic(name: p.mine ? me : p.by, size: 40, petName: p.petName.isEmpty ? null : p.petName, petSpecies: p.avatar.species),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.who, style: PPText.h4.copyWith(fontSize: 14.5, color: c.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(sub, style: PPText.xs.copyWith(color: c.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
          PPTap(onTap: _more, semanticLabel: 'More', child: SizedBox(width: 36, height: 36, child: Center(child: PPIcon(PPIcons.more, size: 20, color: c.muted)))),
        ]),
        const SizedBox(height: 12),
        Text(p.text, style: PPText.p.copyWith(color: c.ink)),
        if (p.photo != null && File(p.photo!).existsSync()) ...[
          const SizedBox(height: 12),
          ClipRRect(borderRadius: BorderRadius.circular(16), child: Image.file(File(p.photo!), fit: BoxFit.cover, height: 200, width: double.infinity)),
        ],
        if (_open) ...[
          if (shown.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.only(left: 12),
              decoration: BoxDecoration(border: Border(left: BorderSide(color: c.line2, width: 2))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (var i = 0; i < shown.length; i++) ...[
                  if (i > 0) const SizedBox(height: 12),
                  Text.rich(TextSpan(children: [
                    TextSpan(text: shown[i].mine ? 'You' : shown[i].by, style: PPText.text(12, weight: 700, color: c.ink)),
                    TextSpan(text: ' · ${agoShort(shown[i].t)}'),
                  ]), style: PPText.xs.copyWith(color: c.muted)),
                  const SizedBox(height: 4),
                  Text(shown[i].text, style: PPText.sm.copyWith(color: c.ink)),
                ],
              ]),
            ),
          if (replies.length > shown.length)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Align(alignment: Alignment.centerLeft, child: PPLink('Show all ${replies.length} replies', onTap: () => setState(() => _all = true), size: 13)),
            ),
          const SizedBox(height: 12),
          _ReplyBox(controller: _reply, onSend: _sendReply),
        ],
        const SizedBox(height: 12),
        DefaultTextStyle(
          style: PPText.sm.copyWith(color: c.ink2),
          child: Row(children: [
            _LikeButton(liked: p.liked, count: p.likeCount, onTap: () => context.appRead.community.toggleLike(p.id)),
            const SizedBox(width: 18),
            PPTap(
              onTap: widget.onOpen ?? () => setState(() => _open = !_open),
              semanticLabel: '${replies.length} replies',
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                PPIcon(PPIcons.chat, size: 18, color: c.ink2),
                const SizedBox(width: 6),
                Text('${replies.length} ${replies.length == 1 ? 'reply' : 'replies'}'),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Pill reply field with a round dark send button (design: "Write a reply").
class _ReplyBox extends StatelessWidget {
  const _ReplyBox({required this.controller, required this.onSend});
  final TextEditingController controller;
  final VoidCallback onSend;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Container(
      height: 46,
      padding: const EdgeInsets.only(left: 16, right: 5),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(999), border: Border.all(color: c.line)),
      child: Row(children: [
        Expanded(
          child: TextField(
            controller: controller,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => onSend(),
            cursorColor: c.ink,
            style: PPText.text(15.5, color: c.ink),
            decoration: InputDecoration(
              hintText: 'Write a reply',
              hintStyle: PPText.text(15.5, color: c.muted),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              isDense: true,
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ),
        PPIconButton(PPIcons.up, label: 'Send reply', size: 36, iconSize: 18, background: c.btn, color: c.btnFg, border: false, onTap: onSend),
      ]),
    );
  }
}

class _LikeButton extends StatelessWidget {
  const _LikeButton({required this.liked, required this.count, required this.onTap});
  final bool liked;
  final int count;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final color = liked ? c.sos : c.ink2;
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
          Text('$count', style: TextStyle(color: color)),
        ]),
      ),
    );
  }
}
