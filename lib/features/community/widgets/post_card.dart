import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../../core/avatar/sample_photos.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../community_store.dart';
import 'common.dart';
import '../../../core/icons/line_icons.dart';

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

  Future<void> _sendReply() async {
    final t = _reply.text.trim();
    if (t.isEmpty) return;
    if (!await CommunitySafety.check(context, t) || !mounted) return;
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
        PPButton('Share', kind: PPButtonKind.secondary, icon: PPLineIcons.upload, onTap: () => Navigator.pop(ctx, 'share')),
        const SizedBox(height: 8),
        if (p.mine)
          PPButton('Delete post', kind: PPButtonKind.danger, icon: PPLineIcons.trash, onTap: () => Navigator.pop(ctx, 'delete'))
        else ...[
          PPButton('Report post', kind: PPButtonKind.secondary, icon: PPLineIcons.flag, onTap: () => Navigator.pop(ctx, 'report')),
          const SizedBox(height: 8),
          PPButton('Block ${p.by}', kind: PPButtonKind.danger, icon: PPLineIcons.x, onTap: () => Navigator.pop(ctx, 'block')),
        ],
      ]),
    );
    if (!mounted) return;
    switch (act) {
      case 'share':
        shareText('${p.who} on Petlee:\n\n${p.text}');
      case 'delete':
        if (await confirmPP(context, title: 'Delete this post?', confirm: 'Delete', danger: true)) store.deletePost(p.id);
      case 'report':
        await showReportSheet(context, kind: 'post', ref: p.id, by: p.by);
      case 'block':
        await CommunitySafety.block(context, p.by);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final p = widget.post;
    final me = context.app.account.firstName;
    final replies = context.app.community.visibleReplies(p);
    final shown = _all ? replies : replies.take(2).toList();
    final sub = [if (widget.roomName != null) widget.roomName!, if (p.area.isNotEmpty) p.area, widget.roomName != null ? agoShort(p.t) : agoLong(p.t)].join(' · ');
    return CommCard(
      // the action row keeps 44 pt tap targets, so the bottom padding is smaller to look like 16
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      onTap: widget.onOpen,
      semanticLabel: widget.onOpen == null ? null : 'Post by ${p.who}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          _AuthorPic(name: p.mine ? me : p.by, petName: p.petName, species: p.avatar.species),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.who, style: commName(context), maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(sub, style: commSub(context), maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
          PPTap(onTap: _more, semanticLabel: 'More', child: SizedBox(width: 36, height: 36, child: Center(child: PPIcon(PPLineIcons.more, size: 20, color: c.muted)))),
        ]),
        const SizedBox(height: 12),
        Text(p.text, style: PPText.text(15, weight: 400, height: 22.5, color: c.ink)),
        if (p.photo != null && File(p.photo!).existsSync()) ...[
          const SizedBox(height: 12),
          ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.file(File(p.photo!), fit: BoxFit.cover, height: 200, width: double.infinity)),
        ],
        if (_open) ...[
          if (shown.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.only(left: 12),
              decoration: BoxDecoration(border: Border(left: BorderSide(color: c.line2, width: 2))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final (n, (i, r)) in shown.indexed) ...[
                  if (n > 0) const SizedBox(height: 12),
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text.rich(TextSpan(children: [
                          TextSpan(text: r.mine ? 'You' : r.by, style: PPText.text(12.5, weight: 600, color: c.ink)),
                          TextSpan(text: ' · ${agoShort(r.t)}'),
                        ]), style: PPText.xs.copyWith(color: c.muted)),
                        const SizedBox(height: 4),
                        Text(r.text, style: PPText.sm.copyWith(color: c.ink)),
                      ]),
                    ),
                    if (!r.mine)
                      PPTap(
                        onTap: () => CommunitySafety.actions(context, name: r.by, kind: 'reply', ref: '${p.id}|$i', what: 'reply'),
                        semanticLabel: 'Report or block ${r.by}',
                        child: SizedBox(width: 32, height: 28, child: Center(child: PPIcon(PPLineIcons.more, size: 16, color: c.muted))),
                      ),
                  ]),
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
        const SizedBox(height: 2),
        DefaultTextStyle(
          style: PPText.text(13.5, weight: 400, color: c.muted),
          child: Row(children: [
            _LikeButton(liked: p.liked, count: p.likeCount, onTap: () => context.appRead.community.toggleLike(p.id)),
            const SizedBox(width: 18),
            PPTap(
              onTap: widget.onOpen ?? () => setState(() => _open = !_open),
              semanticLabel: '${replies.length} replies',
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                PPIcon(PPLineIcons.chat, size: 16, color: c.muted),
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

/// Reply field at radius 14 with a square dark send button (design: "Write a reply").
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
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: c.line2)),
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
        PPIconButton(PPLineIcons.up, label: 'Send reply', square: true, size: 36, iconSize: 18, background: c.btn, color: c.btnFg, border: false, onTap: onSend),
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
    final color = liked ? c.sos : c.muted;
    return PPTap(
      onTap: onTap,
      selected: liked,
      semanticLabel: liked ? 'Unlike, $count likes' : 'Like, $count likes',
      child: AnimatedScale(
        scale: liked ? 1.08 : 1,
        duration: PPMotion.select,
        curve: PPMotion.spring,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          PPIcon(liked ? PPLineIcons.heartFilled : PPLineIcons.heart, size: 16, color: color),
          const SizedBox(width: 6),
          Text('$count', style: TextStyle(color: color)),
        ]),
      ),
    );
  }
}

/// Author picture in a radius-10 square: the pet's photo when the post names a pet, else the person's photo or initial.
class _AuthorPic extends StatelessWidget {
  const _AuthorPic({required this.name, required this.petName, required this.species});
  final String name;
  final String petName;
  final String species;
  @override
  Widget build(BuildContext context) {
    const size = 36.0;
    if (petName.isNotEmpty) return PetShot(name: petName, species: species, size: size, radius: 10, label: '$name and $petName');
    final c = context.pp;
    final src = personPhoto(name);
    return Semantics(
      image: true,
      label: name,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: c.soft, borderRadius: BorderRadius.circular(10)),
        clipBehavior: Clip.antiAlias,
        alignment: Alignment.center,
        child: src != null
            ? Image.asset(src, fit: BoxFit.cover, width: size, height: size, cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round())
            : Text(name.isEmpty ? '?' : name[0].toUpperCase(), style: PPText.text(15, weight: 600, color: c.ink)),
      ),
    );
  }
}
