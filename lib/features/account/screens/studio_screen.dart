import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/avatar/avatar_catalog.dart';
import '../../../core/avatar/pet_avatar.dart';
import '../../../core/avatar/sample_photos.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/pets_store.dart';
import 'companion_screen.dart';

/// Argument used by onboarding / "add a pet": after the photo screen comes the reveal (for the
/// first pet, setting up after sign-up, the walking companion step comes first).
/// Other features open the studio with a plain String petId (edit, then back).
class StudioFlow {
  const StudioFlow(this.petId);
  final String petId;
}

/// 06 · Avatar: pick one of the cartoon avatars (downloaded from the online project, see
/// [StickerLibrary]; the pet's species first) and the backdrop it sits on. The avatar is saved as
/// `pet.photoPath` (`sticker:<id>`), the backdrop as `pet.photoBg`.
class StudioScreen extends StatefulWidget {
  const StudioScreen({super.key});
  @override
  State<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends State<StudioScreen> {
  Pet? _pet;
  bool _flow = false;
  bool _init = false;
  String? _bg; // chosen backdrop '#RRGGBB' (null = the pet's default tint)
  String _tab = 'avatar'; // avatar | bg
  String? _sticker; // chosen sticker path

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final arg = ModalRoute.of(context)?.settings.arguments;
    final pets = context.appRead.pets;
    if (arg is StudioFlow) {
      _flow = true;
      _pet = pets.byId(arg.petId);
    } else {
      _pet = arg is String ? pets.byId(arg) : pets.active;
    }
    _bg = _pet?.photoBg;
    final p = _pet;
    _sticker = isSticker(p?.photoPath) ? upgradeStickerPath(p!.photoPath) : null;
    _pickDefault();
    final lib = StickerLibrary.instance;
    lib.addListener(_avatarsChanged);
    if (!lib.ready) lib.refresh(first: _pet?.species); // not all downloaded yet, or it failed: try now (this pet's kind first)
  }

  // before the avatars arrive there is nothing to pick; once they do, start on the pet's own
  void _pickDefault() {
    final p = _pet;
    if (p == null) return;
    final chosen = stickerIdOf(_sticker);
    if (chosen != null && stickerById(chosen) != null) return;
    _sticker = defaultSticker(p.species, p.breed)?.path ?? _sticker;
  }

  void _avatarsChanged() {
    if (!mounted) return;
    setState(_pickDefault);
  }

  @override
  void dispose() {
    StickerLibrary.instance.removeListener(_avatarsChanged);
    super.dispose();
  }

  String get _name => _pet?.name ?? 'your pet';

  String get _shownBg {
    final p = _pet;
    return _bg ?? (p == null ? '#F8E9C8' : petTint(p.species, name: p.name));
  }

  void _setBg(String hex) {
    HapticFeedback.selectionClick();
    setState(() => _bg = hex);
  }

  // "Surprise me": a random backdrop other than the current one.
  void _surprise() {
    final options = [for (final b in kPhotoBackdrops) if (b.$2 != _bg) b.$2];
    _setBg(options[math.Random().nextInt(options.length)]);
  }

  void _save() {
    final p = _pet;
    final nav = Navigator.of(context);
    if (p != null) {
      p.photoBg = _bg;
      if (_sticker != null) p.photoPath = _sticker;
      context.appRead.pets.update(p);
    }
    if (_flow && p != null) {
      final first = context.appRead.pets.pets.length <= 1;
      nav.pushReplacementNamed(first ? Routes.companion : Routes.reveal, arguments: first ? CompanionFlow(p.id) : p.id);
    } else {
      toastPP(context, "$_name's avatar is saved");
      nav.pop();
    }
  }

  // ---------------------------------------------------------------- panels
  Widget _swatch(String name, String hex) {
    final c = context.pp;
    final on = hex == _bg;
    return PPTap(
      onTap: () => _setBg(hex),
      selected: on,
      semanticLabel: '$name backdrop',
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        AnimatedContainer(
          duration: PPMotion.select,
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: hexColor(hex),
            shape: BoxShape.circle,
            boxShadow: on ? [BoxShadow(color: c.surface3, spreadRadius: 3), BoxShadow(color: c.ink, spreadRadius: 5)] : [BoxShadow(color: c.line2, spreadRadius: 1)],
          ),
          child: on ? PPIcon(PPIcons.check, size: 20, color: name == 'Night' ? Colors.white : PPColors.onYolk) : null,
        ),
        const SizedBox(height: 6),
        Text(name, style: PPText.text(12, weight: 600, color: c.ink2)),
      ]),
    );
  }

  Widget _backdrops() {
    final c = context.pp;
    final p = _pet;
    final name = kPhotoBackdrops.where((b) => b.$2 == _shownBg).firstOrNull?.$1 ?? 'Brand tint';
    final note = p == null ? '' : ' $_name sits on it.';
    Widget row(int from) => Row(children: [for (final (n, hex) in kPhotoBackdrops.sublist(from, from + 4)) Expanded(child: Center(child: _swatch(n, hex)))]);
    return Column(key: const ValueKey('bg'), mainAxisSize: MainAxisSize.min, children: [
      row(0),
      const SizedBox(height: 14),
      row(4),
      const SizedBox(height: 8),
      Text.rich(
        TextSpan(children: [
          const TextSpan(text: 'Backdrop: '),
          TextSpan(text: name, style: TextStyle(color: c.ink, fontWeight: FontWeight.w700)),
          TextSpan(text: '.$note'),
        ]),
        textAlign: TextAlign.center,
        maxLines: 2,
        style: PPText.xs.copyWith(color: c.muted),
      ),
    ]);
  }

  // "Avatar": the downloaded cartoon avatars, the pet's own species first.
  Widget _stickers() {
    final c = context.pp;
    final p = _pet;
    if (p == null) return const SizedBox.shrink();
    final lib = StickerLibrary.instance;
    final list = stickersFor(p.species);
    if (list.isEmpty) {
      // the list itself is still downloading (or could not be); once it's here the avatars show
      // straight away and fill in one by one
      final failed = !lib.busy;
      return SizedBox(
        key: const ValueKey('avatar'),
        height: 236,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          if (!failed) const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3)),
          const SizedBox(height: 14),
          Text(failed ? (lib.problem ?? 'Some avatars could not be downloaded. Check your internet connection.') : avatarsDownloading(lib),
              textAlign: TextAlign.center, style: PPText.sm.copyWith(color: c.muted)),
          if (failed) ...[
            const SizedBox(height: 14),
            PPButton('Try again', kind: PPButtonKind.secondary, expand: false, height: 44, onTap: lib.refresh),
          ],
        ]),
      );
    }
    final chosen = list.where((s) => s.path == _sticker).firstOrNull;
    return Column(key: const ValueKey('avatar'), mainAxisSize: MainAxisSize.min, children: [
      SizedBox(
        height: 236,
        child: GridView.builder(
          padding: EdgeInsets.zero,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4, mainAxisSpacing: 10, crossAxisSpacing: 10),
          itemCount: list.length,
          itemBuilder: (context, i) {
            final s = list[i];
            final on = s.path == _sticker;
            return PPTap(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _sticker = s.path);
                if (lib.stateOf(s.id) != StickerState.ready) lib.fetch(s.id); // this one first
              },
              selected: on,
              semanticLabel: s.label,
              child: AnimatedContainer(
                duration: PPMotion.select,
                decoration: BoxDecoration(
                  color: hexColor(_shownBg),
                  shape: BoxShape.circle,
                  boxShadow: on ? [BoxShadow(color: c.surface3, spreadRadius: 2), BoxShadow(color: c.ink, spreadRadius: 4)] : [BoxShadow(color: c.line2, spreadRadius: 1)],
                ),
                child: ClipOval(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
                    child: StickerImage(s.id, fit: BoxFit.contain, alignment: Alignment.bottomCenter, cacheWidth: 200, progress: true),
                  ),
                ),
              ),
            );
          },
        ),
      ),
      const SizedBox(height: 8),
      if (!lib.ready && !lib.busy)
        // some could not be downloaded: a quiet line with a retry, the rest stay usable
        PPTap(
          onTap: () => lib.refresh(first: p.species),
          semanticLabel: 'Try downloading the avatars again',
          child: Text('Some avatars didn’t download. Tap to try again.', textAlign: TextAlign.center, style: PPText.xs.copyWith(color: c.muted)),
        )
      else
        Text(chosen == null ? 'Tap an avatar for $_name.' : (lib.stateOf(chosen.id) == StickerState.ready ? chosen.label : '${chosen.label} · downloading…'),
            textAlign: TextAlign.center, style: PPText.xs.copyWith(color: c.muted)),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final p = _pet;
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: c.ground,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          // nav bar: back · "Profile photo / For Milo" · dice
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
            child: SizedBox(
              height: 52,
              child: Row(children: [
                PPIconButton(PPIcons.back, label: 'Back', onTap: () => Navigator.of(context).maybePop()),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('Avatar', style: PPText.h4.copyWith(color: c.ink)),
                    Text('For $_name', style: PPText.text(12, color: c.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ]),
                ),
                const SizedBox(width: 10),
                PPIconButton(PPIcons.dice, label: 'Surprise me: random backdrop', onTap: _surprise),
              ]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 2, 20, 0),
            child: SizedBox(
              width: double.infinity,
              child: PPEnter(child: Text('Pick an avatar\nfor $_name.', style: PPText.d2.copyWith(color: c.ink))),
            ),
          ),
          Expanded(
            child: LayoutBuilder(builder: (context, box) {
              final size = math.min(250.0, box.maxHeight - 24).clamp(80.0, 250.0);
              return Center(
                child: p == null
                    ? const SizedBox.shrink()
                    : AnimatedSwitcher(
                        duration: PPMotion.select,
                        child: PetAvatar(
                          key: ValueKey('$_sticker|$_shownBg'),
                          spec: p.avatar,
                          photo: _sticker ?? p.photoPath,
                          size: size,
                          background: _shownBg,
                          animate: false,
                          label: "$_name's avatar",
                        ),
                      ),
              );
            }),
          ),
          // the sheet: Avatar / Background chips, sticker grid or 8 swatches, Save avatar
          Container(
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
              boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 40, spreadRadius: -20, offset: Offset(0, -10))],
            ),
            padding: EdgeInsets.fromLTRB(20, 12, 20, 30 + bottomPad),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Center(child: Container(width: 40, height: 5, decoration: BoxDecoration(color: c.line2, borderRadius: BorderRadius.circular(3)))),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(children: [
                      PPChip('Avatar', selected: _tab == 'avatar', expand: false, onTap: () => setState(() => _tab = 'avatar')),
                      const SizedBox(width: 8),
                      PPChip('Background', selected: _tab == 'bg', expand: false, onTap: () => setState(() => _tab = 'bg')),
                    ]),
                  ),
                ),
              ]),
              const SizedBox(height: 18),
              AnimatedSize(
                duration: const Duration(milliseconds: 250),
                curve: PPMotion.standard,
                alignment: Alignment.topCenter,
                child: _tab == 'bg' ? _backdrops() : _stickers(),
              ),
              const SizedBox(height: 18),
              PPButton('Save avatar', onTap: _save),
            ]),
          ),
        ]),
      ),
    );
  }
}
