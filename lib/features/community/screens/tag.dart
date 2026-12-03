import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/avatar/pet_avatar.dart';
import '../../../core/format.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/account_store.dart';
import '../../../data/app_services.dart';
import '../../../data/pets_store.dart';
import '../community_store.dart';
import '../widgets/common.dart';

/// The QR payload: plain text any phone camera can read (no web link, there is no server).
String tagPayload(Pet p, AccountStore a, PetTag tag) {
  final kind = [p.speciesLabel, if (p.breed.isNotEmpty) p.breed].join(', ');
  return [
    'PAWPILOT PET TAG',
    if (tag.lost) 'I AM LOST. PLEASE HELP ME GET HOME!',
    'Pet: ${p.name} ($kind)',
    'Owner: ${a.name.isEmpty ? 'My family' : a.name}',
    'Allergies: ${p.allergies.trim().isEmpty ? 'None known' : p.allergies.trim()}',
    if (p.conditions.trim().isNotEmpty) 'Health: ${p.conditions.trim()}',
    if (tag.message.trim().isNotEmpty) 'Note: ${tag.message.trim()}',
    'Please message my owner in the PawPilot app. Thank you!',
    'Tag ${tag.code}',
  ].join('\n');
}

/// Lost-pet QR tag for one of the user's pets. Args: String petId.
class TagScreen extends StatefulWidget {
  const TagScreen({super.key});
  @override
  State<TagScreen> createState() => _TagScreenState();
}

class _TagScreenState extends State<TagScreen> {
  final _tagKey = GlobalKey();
  final _msg = TextEditingController();
  String? _petId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_petId != null) return;
    final app = context.appRead;
    final arg = routeArg(context);
    _petId = app.pets.byId(arg)?.id ?? app.pets.active?.id;
    if (_petId != null) _msg.text = app.community.tagFor(_petId!).message;
  }

  @override
  void dispose() {
    _msg.dispose();
    super.dispose();
  }

  Future<void> _share(Pet p, String payload) async {
    try {
      final boundary = _tagKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      final img = await boundary?.toImage(pixelRatio: 3);
      final data = await img?.toByteData(format: ui.ImageByteFormat.png);
      if (data != null) {
        await SharePlus.instance.share(ShareParams(
          files: [XFile.fromData(data.buffer.asUint8List(), mimeType: 'image/png', name: 'pawpilot-tag-${p.name.toLowerCase()}.png')],
          text: '${p.name}\'s PawPilot tag. Print it about 3 cm wide.',
          subject: '${p.name}\'s pet tag',
        ));
        return;
      }
    } catch (_) {
      // fall back to sharing the text below
    }
    await shareText(payload, subject: '${p.name}\'s pet tag');
  }

  Future<void> _markLost(Pet p) async {
    final app = context.appRead;
    final post = await showPPSheet<bool>(
      context,
      title: 'Mark ${p.name} as lost?',
      builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('The tag will say "${p.name} is lost". You can also make a lost post to share with people nearby.', style: PPText.body.copyWith(color: ctx.pp.ink2)),
        const SizedBox(height: 16),
        PPButton('Mark lost and make a post', onTap: () => Navigator.pop(ctx, true)),
        const SizedBox(height: 8),
        PPButton('Only mark the tag', kind: PPButtonKind.secondary, onTap: () => Navigator.pop(ctx, false)),
      ]),
    );
    if (post == null || !mounted) return;
    app.community.setTagLost(p.id, true);
    if (post) {
      if (app.pets.activeId != p.id) app.pets.select(p.id);
      Navigator.pushNamed(context, Routes.reportLost, arguments: 'lost');
    }
  }

  void _home(Pet p) {
    final store = context.appRead.community;
    final l = store.lostReportFor(p.id);
    if (l != null) {
      store.markReunited(l.id);
    } else {
      store.setTagLost(p.id, false);
    }
    toastPP(context, 'So happy ${p.name} is home!');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final p = app.pets.byId(_petId);
    if (p == null) return const PPSubPage(title: 'Pet tag', children: [PPEmpty('Add a pet first.')]);
    final tag = app.community.tagFor(p.id);
    final payload = tagPayload(p, app.account, tag);
    final pets = app.pets.pets;
    return PPSubPage(
      title: '${p.name}\'s tag',
      trailing: PPIconButton(PPIcons.share, label: 'Share tag', background: Colors.transparent, onTap: () => _share(p, payload)),
      bottom: tag.lost
          ? PPButton('${p.name} is home safe', kind: PPButtonKind.done, icon: PPIcons.check, onTap: () => _home(p))
          : PPButton('Share or print the tag', icon: kPrintIcon, onTap: () => _share(p, payload)),
      children: [
        if (pets.length > 1)
          PPSegmented<String>(
            options: [for (final x in pets) (x.id, x.name)],
            value: p.id,
            onChanged: (id) => setState(() {
              _petId = id;
              _msg.text = app.community.tagFor(id).message;
            }),
          ),
        Text('Put this QR code on ${p.name}\'s collar. Any phone camera can read it, no app needed, and it shows how to reach you.', style: PPText.body.copyWith(color: c.ink2)),
        if (tag.lost)
          PPCard(
            color: c.redSoft,
            child: Row(children: [
              PPIcon(PPIcons.warn, color: c.redText),
              const SizedBox(width: 10),
              Expanded(child: Text('${p.name} is marked as lost. The tag says so too.', style: PPText.text(15, weight: 700, color: c.redText))),
            ]),
          ),
        Center(
          child: RepaintBoundary(
            key: _tagKey,
            child: _PrintableTag(pet: p, tag: tag, payload: payload),
          ),
        ),
        Center(child: Text('Tag ${tag.code} · print about 3 cm wide', style: PPText.caption.copyWith(color: c.muted))),
        Row(children: [
          Expanded(child: PPButton('Finder view', kind: PPButtonKind.outline, icon: kEyeIcon, height: 50, onTap: () => Navigator.pushNamed(context, Routes.tagFinder, arguments: p.id))),
          const SizedBox(width: 10),
          Expanded(child: PPButton('QR text', kind: PPButtonKind.outline, icon: kQrIcon, height: 50, onTap: () => _showPayload(payload))),
        ]),
        const PPSectionHeader('On the tag'),
        PPCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(children: [
            PPListRow(divider: false, leading: PPIconBox(PPIcons.users, background: c.ground, color: c.ink2), title: 'Owner', subtitle: app.account.name.isEmpty ? 'Add your name in Settings' : app.account.name),
            PPListRow(leading: PPIconBox(PPIcons.warn, background: c.amberSoft, color: c.amberText), title: 'Allergies', subtitle: p.allergies.isEmpty ? 'None known' : p.allergies),
          ]),
        ),
        PPField(
          label: 'Note for the finder',
          controller: _msg,
          maxLines: 2,
          hint: 'e.g. Friendly. Please help me get home.',
          onSubmitted: (v) => app.community.setTagMessage(p.id, v),
          onChanged: (v) => app.community.tagFor(p.id).message = v,
        ),
        PPButton('Save note', kind: PPButtonKind.secondary, height: 46, onTap: () {
          app.community.setTagMessage(p.id, _msg.text);
          FocusScope.of(context).unfocus();
          toastPP(context, 'Saved');
        }),
        if (tag.scans.isNotEmpty) ...[
          const PPSectionHeader('Recent scans'),
          PPCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(children: [
              for (var i = 0; i < tag.scans.length && i < 5; i++)
                PPListRow(divider: i > 0, leading: PPIconBox(PPIcons.pin, background: c.leafSoft, color: c.leaf, size: 36, iconSize: 18), title: tag.scans[i].by, subtitle: Fmt.ago(tag.scans[i].t)),
            ]),
          ),
        ],
        if (!tag.lost) PPButton('Mark ${p.name} as lost', kind: PPButtonKind.danger, icon: PPIcons.search, onTap: () => _markLost(p)),
      ],
    );
  }

  void _showPayload(String payload) => showPPSheet(
        context,
        title: 'Inside the QR code',
        builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: ctx.pp.soft, borderRadius: BorderRadius.circular(16)),
            child: Text(payload, style: PPText.text(15, weight: 600, color: ctx.pp.ink)),
          ),
          const SizedBox(height: 10),
          Text('Plain text only. Nothing is stored online.', style: PPText.caption.copyWith(color: ctx.pp.muted)),
        ]),
      );
}

/// The printable tag preview (always light, so it prints well).
class _PrintableTag extends StatelessWidget {
  const _PrintableTag({required this.pet, required this.tag, required this.payload});
  final Pet pet;
  final PetTag tag;
  final String payload;

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF1F3A2E);
    final accent = tag.lost ? const Color(0xFFB42318) : const Color(0xFFFF8A3D);
    return Container(
      width: 260,
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(36),
        border: Border.all(color: accent, width: 5),
        boxShadow: const [BoxShadow(color: Color(0x1F1F3A2E), blurRadius: 24, offset: Offset(0, 10))],
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        // ring hole
        Container(width: 22, height: 22, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: const Color(0xFFDCE3D2), width: 4))),
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          PetAvatar(spec: pet.avatar, photo: pet.photoPath, size: 40, background: '#FFE6D3', animate: false, label: pet.name),
          const SizedBox(width: 8),
          Flexible(child: Text(pet.name, style: PPText.display(28, color: ink), maxLines: 1, overflow: TextOverflow.ellipsis)),
        ]),
        const SizedBox(height: 4),
        Text(tag.lost ? 'I AM LOST · PLEASE SCAN' : 'SCAN ME · HELP ME HOME', style: PPText.overline.copyWith(color: accent)),
        const SizedBox(height: 10),
        QrImageView(
          data: payload,
          size: 180,
          padding: EdgeInsets.zero,
          backgroundColor: Colors.white,
          errorCorrectionLevel: QrErrorCorrectLevel.M,
          eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: ink),
          dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: ink),
          semanticsLabel: 'QR code for ${pet.name}\'s tag',
        ),
        const SizedBox(height: 10),
        if (pet.allergies.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text('Allergic to ${pet.allergies.toLowerCase()}', style: PPText.text(13, weight: 800, color: const Color(0xFF7A4E00))),
        ],
      ]),
    );
  }
}

/// What a finder sees for the user's pet (a preview of the scan). Args: String petId.
/// Finders reach the owner only through an in-app message, never by phone.
class TagFinderScreen extends StatelessWidget {
  const TagFinderScreen({super.key});

  Future<void> _message(BuildContext context, String petId, String petName, String owner) async {
    final text = TextEditingController();
    final ok = await showPPSheet<bool>(
      context,
      title: 'Message $owner',
      builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PPField(controller: text, autofocus: true, maxLines: 3, hint: 'e.g. I found $petName near the park. He is safe with me.'),
        const SizedBox(height: 16),
        PPButton('Send', onTap: () => Navigator.pop(ctx, true)),
      ]),
    );
    final msg = text.text.trim();
    disposeAfterSheet([text]);
    if (ok != true || msg.isEmpty || !context.mounted) return;
    context.appRead.community.tagScanned(petId, msg);
    toastPP(context, 'Sent. Thank you for helping!');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final p = app.pets.byId(routeArg(context)) ?? app.pets.active;
    if (p == null) return const PPSubPage(title: 'Found a pet', children: [PPEmpty('This tag isn\'t active. An animal shelter can scan for a microchip.')]);
    final tag = app.community.tagFor(p.id);
    final owner = app.account.firstName == 'there' ? 'the family' : app.account.firstName;
    return PPSubPage(
      title: 'You found ${p.name}',
      subtitle: 'Preview of what finders see',
      bottom: PPButton('Message $owner', icon: PPIcons.msg, onTap: () => _message(context, p.id, p.name, owner)),
      children: [
        PPCard(
          color: tag.lost ? c.redSoft : c.leafSoft,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tag.lost ? 'THIS PET IS LOST' : 'THANK YOU FOR HELPING', style: PPText.overline.copyWith(color: tag.lost ? c.redText : c.leaf)),
            const SizedBox(height: 2),
            Text(tag.lost ? 'Please help ${p.name} get home!' : '${p.name} lives nearby. Please let $owner know.', style: PPText.headline.copyWith(color: c.ink)),
          ]),
        ),
        PPCard(
          radius: 26,
          padding: const EdgeInsets.all(20),
          child: Column(children: [
            PetAvatar(spec: p.avatar, photo: p.photoPath, size: 140, background: colorHex(c.ground), label: p.name),
            const SizedBox(height: 10),
            Text(p.name, style: PPText.screenTitle.copyWith(color: c.ink)),
            Text([p.speciesLabel, if (p.breed.isNotEmpty) p.breed, p.sex == 'f' ? 'Female' : 'Male'].join(' · '), style: PPText.caption.copyWith(color: c.muted)),
            if (tag.message.trim().isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('"${tag.message.trim()}"', textAlign: TextAlign.center, style: PPText.body.copyWith(color: c.ink)),
            ],
          ]),
        ),
        if (p.allergies.isNotEmpty || p.conditions.isNotEmpty)
          PPCard(
            color: c.amberSoft,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              PPIcon(PPIcons.warn, color: c.amberText),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  [if (p.allergies.isNotEmpty) 'Allergic to ${p.allergies.toLowerCase()}. Please don\'t give treats.', if (p.conditions.isNotEmpty) 'Health: ${p.conditions}'].join('\n'),
                  style: PPText.text(15, weight: 700, color: c.amberText),
                ),
              ),
            ]),
          ),
        PPButton('Send my location', kind: PPButtonKind.secondary, icon: PPIcons.pin, onTap: () {
          app.community.tagScanned(p.id, 'Shared location: near Maple Street park');
          toastPP(context, 'Sent. Thank you!');
        }),
        Text('Your location is only shared when you tap the button. Can\'t reach anyone? An animal shelter can scan ${p.name} for a microchip.', textAlign: TextAlign.center, style: PPText.caption.copyWith(color: c.muted)),
      ],
    );
  }
}
