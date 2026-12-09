import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/account_store.dart';
import '../../../data/app_services.dart';
import '../../../data/pets_store.dart';
import '../community_store.dart';
import '../widgets/common.dart';

/// The QR payload: plain text any phone camera can read (no web link, there is no server).
/// Only the lines switched on under "On the tag" are included.
String tagPayload(Pet p, AccountStore a, PetTag tag) {
  final kind = [p.speciesLabel, if (p.breed.isNotEmpty) p.breed].join(', ');
  final first = a.name.trim().isEmpty ? '' : a.name.trim().split(' ').first;
  return [
    'PETLEE PET TAG',
    if (tag.lost) 'I AM LOST. PLEASE HELP ME GET HOME!',
    'Pet: ${p.name} ($kind)',
    if (tag.showName && first.isNotEmpty) 'Owner: $first',
    if (tag.showAllergies) 'Allergies: ${p.allergies.trim().isEmpty ? 'None known' : p.allergies.trim()}',
    if (tag.showAllergies && p.conditions.trim().isNotEmpty) 'Health: ${p.conditions.trim()}',
    if (tag.message.trim().isNotEmpty) 'Note: ${tag.message.trim()}',
    if (tag.showPhone && a.phone.trim().isNotEmpty) 'Call: ${a.phone.trim()}',
    if (tag.showMessage) 'Please message my owner in the Petlee app. Thank you!',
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
          text: '${p.name}\'s Petlee tag. Print it about 3 cm wide.',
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

  Future<void> _editNote(Pet p) async {
    final store = context.appRead.community;
    final ctl = TextEditingController(text: store.tagFor(p.id).message);
    final ok = await showPPSheet<bool>(
      context,
      title: 'Note for finders',
      builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PPField(controller: ctl, autofocus: true, maxLines: 2, hint: 'e.g. Friendly. Please help me get home.'),
        const SizedBox(height: 16),
        PPButton('Save', onTap: () => Navigator.pop(ctx, true)),
      ]),
    );
    final v = ctl.text;
    disposeAfterSheet([ctl]);
    if (ok == true && mounted) {
      store.setTagMessage(p.id, v);
      _msg.text = v.trim();
      toastPP(context, 'Saved');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final p = app.pets.byId(_petId);
    if (p == null) return const PPSubPage(title: 'Pet tag', children: [PPEmpty('Add a pet first.')]);
    final store = app.community;
    final tag = store.tagFor(p.id);
    final payload = tagPayload(p, app.account, tag);
    final pets = app.pets.pets;
    final first = app.account.name.trim().isEmpty ? '' : app.account.firstName;
    final phone = app.account.phone.trim();
    PPListRow toggle(String title, String sub, bool v, String what) =>
        PPListRow(title: title, subtitle: sub, trailing: PPSwitch(value: v, onChanged: (x) => store.setTagShows(p.id, what, x)));
    return PPSubPage(
      title: '${p.name}\'s tag',
      gap: 0,
      trailing: PPIconButton(PPIcons.upload, label: 'Share tag', background: Colors.transparent, onTap: () => _share(p, payload)),
      bottom: tag.lost
          ? PPButton('${p.name} is home safe', kind: PPButtonKind.done, icon: PPIcons.check, onTap: () => _home(p))
          : PPButton('Share or print the tag', icon: PPIcons.download, onTap: () => _share(p, payload)),
      children: [
        if (pets.length > 1) ...[
          PPSegmented<String>(
            options: [for (final x in pets) (x.id, x.name)],
            value: p.id,
            onChanged: (id) => setState(() {
              _petId = id;
              _msg.text = store.tagFor(id).message;
            }),
          ),
          const SizedBox(height: 12),
        ],
        Text('Put this on ${p.name}\'s collar. Any phone camera can read it, no app needed, and it shows how to reach you.', style: PPText.sm.copyWith(color: c.ink2)),
        if (tag.lost) ...[
          const SizedBox(height: 12),
          PPNotice('${p.name} is marked as lost. The tag says so too.', kind: PPNoticeKind.sos, icon: PPIcons.alert),
        ],
        const SizedBox(height: 18),
        Center(child: RepaintBoundary(key: _tagKey, child: _PrintableTag(pet: p, tag: tag, payload: payload))),
        const SizedBox(height: 12),
        Text('Tag ${tag.code} · print about 3 cm wide', textAlign: TextAlign.center, style: PPText.xs.copyWith(color: c.muted)),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: PPButton('Finder view', kind: PPButtonKind.outline, icon: PPIcons.eye, height: 44, onTap: () => Navigator.pushNamed(context, Routes.tagFinder, arguments: p.id))),
          const SizedBox(width: 10),
          Expanded(
            child: PPButton('Copy link', kind: PPButtonKind.outline, icon: PPIcons.qr, height: 44, onTap: () async {
              await Clipboard.setData(ClipboardData(text: payload));
              if (context.mounted) toastPP(context, 'Tag text copied');
            }),
          ),
        ]),
        const Sect('On the tag'),
        PPGroup(inset: 14, children: [
          toggle('Your first name', first.isEmpty ? 'Add your name in Settings' : first, tag.showName, 'name'),
          toggle('Message button', 'Finders message you in Petlee', tag.showMessage, 'message'),
          toggle('Allergies', p.allergies.trim().isEmpty ? 'None known' : 'Allergic to ${p.allergies.trim().toLowerCase()}', tag.showAllergies, 'allergies'),
          toggle('Phone number', !tag.showPhone ? 'Hidden. Safer for you.' : (phone.isEmpty ? 'Add your phone in Settings' : phone), tag.showPhone, 'phone'),
        ]),
        const SizedBox(height: 10),
        PPGroup(inset: 14, children: [
          PPListRow(title: 'Note for finders', subtitle: tag.message.trim().isEmpty ? 'None' : tag.message.trim(), chevron: true, onTap: () => _editNote(p)),
        ]),
        if (tag.scans.isNotEmpty) ...[
          const Sect('Recent scans'),
          PPGroup(children: [
            for (var i = 0; i < tag.scans.length && i < 5; i++)
              PPListRow(leading: PPIconBox(PPIcons.pin, background: c.mossT, color: c.moss), title: tag.scans[i].by, subtitle: agoLong(tag.scans[i].t)),
          ]),
        ],
        if (!tag.lost) ...[
          const SizedBox(height: 16),
          PPButton('Mark ${p.name} as lost', kind: PPButtonKind.danger, icon: PPIcons.search, height: 44, onTap: () => _markLost(p)),
        ],
      ],
    );
  }
}

/// The printable tag (design: a yolk tag on a ring). Always the same colours, so it prints well.
class _PrintableTag extends StatelessWidget {
  const _PrintableTag({required this.pet, required this.tag, required this.payload});
  final Pet pet;
  final PetTag tag;
  final String payload;

  @override
  Widget build(BuildContext context) {
    const ink = PPColors.onYolk;
    return SizedBox(
      width: 248,
      child: Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
        Padding(
          padding: const EdgeInsets.only(top: 11),
          child: Container(
            padding: const EdgeInsets.fromLTRB(22, 26, 22, 18),
            decoration: BoxDecoration(
              color: PPColors.yolk,
              borderRadius: BorderRadius.circular(40),
              boxShadow: const [BoxShadow(color: Color(0x803C2800), blurRadius: 40, spreadRadius: -24, offset: Offset(0, 24))],
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                PetShot(name: pet.name, species: pet.species, spec: pet.avatar, photo: pet.photoPath, size: 30, tintColor: '#F5C443'),
                const SizedBox(width: 8),
                Flexible(child: Text(pet.name, style: PPText.display(24, spacing: -0.72, color: ink), maxLines: 1, overflow: TextOverflow.ellipsis)),
              ]),
              const SizedBox(height: 4),
              Text(tag.lost ? 'I AM LOST · PLEASE SCAN' : 'SCAN ME · HELP ME HOME', style: PPText.text(10.5, weight: 800, color: ink).copyWith(letterSpacing: .84)),
              const SizedBox(height: 12),
              Container(
                width: 150,
                height: 150,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                child: QrImageView(
                  data: payload,
                  padding: EdgeInsets.zero,
                  backgroundColor: Colors.white,
                  errorCorrectionLevel: QrErrorCorrectLevel.M,
                  eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: ink),
                  dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: ink),
                  semanticsLabel: 'QR code for ${pet.name}\'s tag',
                ),
              ),
              if (tag.showAllergies && pet.allergies.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const PPIcon(PPIcons.alert, size: 14, color: ink),
                  const SizedBox(width: 6),
                  Flexible(child: Text('Allergic to ${pet.allergies.trim().toLowerCase()}', style: PPText.text(12, weight: 700, color: ink), maxLines: 1, overflow: TextOverflow.ellipsis)),
                ]),
              ],
            ]),
          ),
        ),
        // ring hole, above the tag
        Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(shape: BoxShape.circle, color: context.pp.ground, border: Border.all(color: const Color(0xFF8A8178), width: 5)),
        ),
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
    final named = tag.showName && app.account.name.trim().isNotEmpty;
    final owner = named ? app.account.firstName : 'the family';
    final allergy = tag.showAllergies && p.allergies.trim().isNotEmpty;
    return PPSubPage(
      title: 'You found ${p.name}',
      subtitle: 'Preview of what finders see',
      gap: 10,
      bottom: tag.showMessage ? PPGoButton('Message ${named ? owner : 'the owner'}', onTap: () => _message(context, p.id, p.name, named ? owner : 'the owner')) : null,
      children: [
        PPCard(
          color: tag.lost ? c.sosT : c.mossT,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(children: [
            PPIcon(tag.lost ? PPIcons.alert : PPIcons.heart, size: 20, color: c.ink),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tag.lost ? 'THIS PET IS LOST' : 'THANK YOU FOR HELPING', style: PPText.eyebrow.copyWith(color: tag.lost ? c.sos : c.moss)),
                const SizedBox(height: 4),
                Text(tag.lost ? 'Please help ${p.name} get home!' : '${p.name} lives nearby. Please let $owner know.', style: PPText.h4.copyWith(color: c.ink)),
              ]),
            ),
          ]),
        ),
        PPCard(
          radius: 28,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 22),
          child: Column(children: [
            PetShot(name: p.name, species: p.species, spec: p.avatar, photo: p.photoPath, size: 150, tintColor: p.photoBg),
            const SizedBox(height: 12),
            Text(p.name, style: PPText.d2.copyWith(color: c.ink)),
            const SizedBox(height: 4),
            Text([p.speciesLabel, if (p.breed.isNotEmpty) p.breed, p.sex == 'f' ? 'Female' : 'Male'].join(' · '), style: PPText.sm.copyWith(color: c.ink2)),
            if (tag.message.trim().isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('\u201c${tag.message.trim()}\u201d', textAlign: TextAlign.center, style: PPText.p.copyWith(color: c.ink, fontStyle: FontStyle.italic)),
            ],
          ]),
        ),
        if (allergy || (tag.showAllergies && p.conditions.trim().isNotEmpty))
          PPNotice(
            '',
            kind: PPNoticeKind.amber,
            icon: PPIcons.alert,
            child: Text(
              [if (allergy) 'Allergic to ${p.allergies.trim().toLowerCase()}. Please don\'t give treats.', if (p.conditions.trim().isNotEmpty) 'Health: ${p.conditions.trim()}'].join('\n'),
              style: PPText.text(14, weight: 600, color: c.amber),
            ),
          ),
        const SizedBox(height: 2),
        PPButton('Send my location', kind: PPButtonKind.outline, icon: PPIcons.pin, onTap: () {
          app.community.tagScanned(p.id, 'Shared location: near Maple Street park');
          toastPP(context, 'Location sent to $owner');
        }),
        const SizedBox(height: 2),
        Text('Your location is only shared when you tap the button. Can\'t reach anyone? An animal shelter can scan ${p.name} for a microchip.', textAlign: TextAlign.center, style: PPText.xs.copyWith(color: c.muted)),
      ],
    );
  }
}
