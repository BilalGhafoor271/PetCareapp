import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/avatar/avatar_catalog.dart';
import '../../../core/avatar/companion_preview.dart';
import '../../../core/avatar/sample_photos.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';

/// Opens [CompanionScreen] as a step of setting up after sign-up (after the avatar): with a
/// Continue button that goes on to the profile reveal.
class CompanionFlow {
  const CompanionFlow(this.petId);
  final String petId;
}

/// Settings > Walking companion: turn on the pet that walks and plays around the app (the roaming
/// pet, off until turned on here) and pick which one. A companion is the walking version of an
/// avatar; picking one turns it on. Its pieces are downloaded the first time it is shown. Also a
/// step of setting up after sign-up, right after the avatar (argument [CompanionFlow]).
class CompanionScreen extends StatefulWidget {
  const CompanionScreen({super.key});

  @override
  State<CompanionScreen> createState() => _CompanionScreenState();
}

class _CompanionScreenState extends State<CompanionScreen> {
  @override
  void initState() {
    super.initState();
    final lib = StickerLibrary.instance;
    if (!lib.ready) lib.refresh(); // not all downloaded yet, or it failed: try now
  }

  bool _here(PetSticker s) => StickerLibrary.instance.stateOf(s.id, withRig: true) == StickerState.ready;

  void _turn(bool on) {
    HapticFeedback.selectionClick();
    context.appRead.account.set((a) => a.companion = on);
  }

  void _pick(PetSticker s) {
    HapticFeedback.selectionClick();
    if (!_here(s)) StickerLibrary.instance.fetch(s.id); // this one first
    context.appRead.account.set((a) {
      a.companionId = s.id;
      a.companion = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final a = app.account;
    final flow = ModalRoute.of(context)?.settings.arguments;
    final pet = (flow is CompanionFlow ? app.pets.byId(flow.petId) : null) ?? app.pets.active;
    final species = pet?.species ?? 'dog';
    return ListenableBuilder(
      listenable: StickerLibrary.instance,
      builder: (context, _) {
        final lib = StickerLibrary.instance;
        final own = stickerIdOf(upgradeStickerPath(pet?.photoPath));
        // the pet's own avatar's companion first, then its species
        final list = [...companions(species).where((s) => s.id == own), ...companions(species).where((s) => s.id != own)];
        final shown = companionFor(a.companionId, photoPath: pet?.photoPath, species: species);
        final backdrop = hexColor(pet?.photoBg ?? petTint(species, name: pet?.name));
        return PPSubPage(
          title: 'Walking companion',
          subtitle: flow is CompanionFlow ? 'A pet that walks around the app with you' : null,
          bottom: flow is CompanionFlow
              ? PPButton(a.companion ? 'Continue' : 'Skip for now',
                  onTap: () => Navigator.of(context).pushReplacementNamed(Routes.reveal, arguments: flow.petId))
              : null,
          bottomNote: flow is CompanionFlow ? 'You can change this anytime in Settings' : null,
          gap: 0,
          children: [
            // the chosen one, walking
            PPEnter(
              child: Container(
                height: 210,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(color: backdrop, borderRadius: BorderRadius.circular(28)),
                child: Stack(children: [
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: shown == null
                          ? _waiting(context, lib)
                          : !_here(shown)
                              ? SizedBox(width: 150, height: 150, child: StickerImage(shown.id, progress: true))
                              : CompanionPreview(shown, key: ValueKey(shown.id), size: 176, walking: a.companion, ground: const Color(0x33000000)),
                    ),
                  ),
                  Positioned(
                    left: 14,
                    top: 14,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: .85), borderRadius: BorderRadius.circular(20)),
                      child: Text(a.companion ? (shown == null ? 'On' : shown.label) : 'Off',
                          style: PPText.text(12, weight: 700, color: PPColors.onYolk)),
                    ),
                  ),
                ]),
              ),
            ),
            const SizedBox(height: 14),
            PPEnter(
              index: 1,
              child: PPCard(
                onTap: () => _turn(!a.companion),
                semanticLabel: 'Show companion',
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Show companion', style: PPText.h4.copyWith(color: c.ink)),
                      const SizedBox(height: 4),
                      Text(a.companion ? 'It walks and plays around the app. Tap it to play, hold to pet it.' : 'Turn on to have it walk and play around the app.',
                          style: PPText.xs.copyWith(color: c.muted)),
                    ]),
                  ),
                  const SizedBox(width: 12),
                  PPSwitch(value: a.companion, onChanged: _turn),
                ]),
              ),
            ),
            const SizedBox(height: 26),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                Expanded(child: Text('Choose a companion', style: PPText.h3.copyWith(color: c.ink))),
                if (list.isNotEmpty) Text('${list.length}', style: PPText.xs.copyWith(color: c.muted)),
              ]),
            ),
            const SizedBox(height: 12),
            PPEnter(
              index: 2,
              child: list.isEmpty
                  ? PPCard(child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 120), child: Center(child: _waiting(context, lib))))
                  : GridView.count(
                      crossAxisCount: 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: .92,
                      children: [
                        for (final s in list)
                          _tile(context, s, chosen: a.companion && s.id == shown?.id, note: s.id == own && pet != null ? "${pet.name}'s avatar" : null),
                      ],
                    ),
            ),
            const SizedBox(height: 14),
            Text('Each companion is the walking version of an avatar.',
                textAlign: TextAlign.center, style: PPText.xs.copyWith(color: c.muted)),
          ],
        );
      },
    );
  }

  Widget _tile(BuildContext context, PetSticker s, {required bool chosen, String? note}) {
    final c = context.pp;
    return PPTap(
      onTap: () => _pick(s),
      selected: chosen,
      semanticLabel: '${s.label} companion${note == null ? '' : ', $note'}',
      child: AnimatedContainer(
        duration: PPMotion.select,
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(22),
          boxShadow: chosen ? [BoxShadow(color: c.ground, spreadRadius: 2), BoxShadow(color: c.ink, spreadRadius: 4)] : [BoxShadow(color: c.line2, spreadRadius: 1)],
        ),
        child: Column(children: [
          Expanded(child: _here(s) ? FittedBox(child: CompanionPreview(s, size: 120)) : StickerImage(s.id, progress: true)),
          const SizedBox(height: 4),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (chosen) ...[PPIcon(PPIcons.check, size: 16, color: c.ink), const SizedBox(width: 4)],
            Flexible(child: Text(s.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: PPText.text(14, weight: 700, color: c.ink))),
          ]),
          Text(note ?? (s.species == 'cat' ? 'Cat' : 'Dog'), maxLines: 1, overflow: TextOverflow.ellipsis, style: PPText.xs.copyWith(color: c.muted)),
        ]),
      ),
    );
  }

  // the list is still downloading, or could not be
  Widget _waiting(BuildContext context, StickerLibrary lib) {
    final c = context.pp;
    final none = lib.all.isNotEmpty; // the list is here, and none has a companion
    final failed = !lib.busy && !none;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      if (!failed && !none) const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 3)),
      const SizedBox(height: 12),
      Text(none ? 'No companions yet.' : (failed ? (lib.problem ?? 'Some avatars could not be downloaded. Check your internet connection.') : avatarsDownloading(lib)), textAlign: TextAlign.center, style: PPText.sm.copyWith(color: c.muted)),
      if (failed) ...[
        const SizedBox(height: 12),
        PPButton('Try again', kind: PPButtonKind.secondary, expand: false, height: 44, onTap: lib.refresh),
      ],
    ]);
  }
}
