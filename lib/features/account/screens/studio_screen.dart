import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/avatar/pet_avatar.dart';
import '../../../core/avatar/pet_photo.dart';
import '../../../core/avatar/sample_photos.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/pets_store.dart';

/// Argument used by onboarding / "add a pet": after the photo screen comes the reveal.
/// Other features open the studio with a plain String petId (edit, then back).
class StudioFlow {
  const StudioFlow(this.petId);
  final String petId;
}

/// 06 · Profile photo: take or choose a photo of the pet and pick the backdrop it sits on.
/// The photo itself is shown as it is (there is no automatic cut-out); with no photo the cartoon avatar is used.
/// The backdrop is saved to `pet.photoBg`.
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
  String _tab = 'bg'; // bg | frame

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

  // The photo sheet copies the new photo into the app's folder and deletes the old one at once,
  // so the pet is updated straight away (not on "Save photo") to never point at a deleted file.
  Future<void> _choosePhoto() async {
    final p = _pet;
    if (p == null) return;
    final r = await choosePetPhoto(context, petId: p.id, petName: p.name, current: p.photoPath);
    if (r == null || !mounted) return;
    setState(() {
      p.photoPath = switch (r) {
        PetPhotoPicked(:final path) => path,
        PetPhotoRemoved() => null,
      };
    });
    context.appRead.pets.update(p);
  }

  // Back to the cartoon: forget the photo (and delete the copy in the app's own folder, as the photo sheet does).
  Future<void> _useCartoon() async {
    final p = _pet;
    final path = p?.photoPath;
    if (p == null || path == null) return;
    setState(() => p.photoPath = null);
    context.appRead.pets.update(p);
    if (path.contains('/pet_photos/')) {
      try {
        final f = File(path);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
  }

  void _save() {
    final p = _pet;
    final nav = Navigator.of(context);
    if (p != null) {
      p.photoBg = _bg;
      context.appRead.pets.update(p);
    }
    if (_flow && p != null) {
      nav.pushReplacementNamed(Routes.reveal, arguments: p.id);
    } else {
      toastPP(context, "$_name's photo is saved");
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
    final own = p?.photoPath != null && !p!.photoPath!.startsWith('asset:');
    final note = p?.photoPath == null
        ? ' Shows behind $_name\'s cartoon.'
        : own
            ? ' Your photo is shown as it is.'
            : ' $_name\'s photo sits on top.';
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

  // "Frame": what fills the circle, the pet's photo or the cartoon avatar.
  Widget _frames() {
    final c = context.pp;
    final p = _pet;
    if (p == null) return const SizedBox.shrink();
    final hasPhoto = p.photoPath != null;
    Widget tile(String label, bool on, Widget pic, VoidCallback onTap) => Expanded(
          child: PPTap(
            onTap: onTap,
            selected: on,
            semanticLabel: label,
            child: AnimatedContainer(
              duration: PPMotion.select,
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                color: on ? c.btn : c.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: on ? Colors.transparent : c.line),
              ),
              child: Column(children: [
                pic,
                const SizedBox(height: 8),
                Text(label, style: PPText.text(13, weight: 600, color: on ? c.btnFg : c.ink)),
              ]),
            ),
          ),
        );
    return Column(key: const ValueKey('frame'), mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        tile(
          'Photo',
          hasPhoto,
          hasPhoto
              ? PetAvatar(spec: p.avatar, photo: p.photoPath, size: 72, background: _shownBg, animate: false, label: '')
              : Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(color: hexColor(_shownBg), shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: PPIcon(PPIcons.camera, size: 26, color: _shownBg == '#2A2C36' ? Colors.white : PPColors.onYolk),
                ),
          _choosePhoto,
        ),
        const SizedBox(width: 10),
        const SizedBox(width: 10),
        tile('Cartoon', !hasPhoto, PetAvatar(spec: p.avatar, size: 72, background: _shownBg, animate: false, label: ''), hasPhoto ? _useCartoon : () {}),
      ]),
      const SizedBox(height: 10),
      Text(hasPhoto ? 'Tap Cartoon to go back to $_name\'s drawn avatar.' : 'Add a photo with the camera or from your photos.',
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
                    Text('Profile photo', style: PPText.h4.copyWith(color: c.ink)),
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
              child: PPEnter(child: Text('Make it look\nlike $_name.', style: PPText.d2.copyWith(color: c.ink))),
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
                          key: ValueKey('${p.photoPath}|$_shownBg'),
                          spec: p.avatar,
                          photo: p.photoPath,
                          size: size,
                          background: _shownBg,
                          animate: p.photoPath == null,
                          label: "$_name's profile photo",
                        ),
                      ),
              );
            }),
          ),
          // the sheet (design: surface, radius 32, handle, chips + camera/photos buttons, 8 swatches, Save photo)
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
                      PPChip('Background', selected: _tab == 'bg', expand: false, onTap: () => setState(() => _tab = 'bg')),
                      const SizedBox(width: 8),
                      PPChip('Frame', selected: _tab == 'frame', expand: false, onTap: () => setState(() => _tab = 'frame')),
                    ]),
                  ),
                ),
                const SizedBox(width: 8),
                PPIconButton(PPIcons.camera, label: 'Take a photo', iconSize: 18, onTap: _choosePhoto),
                const SizedBox(width: 8),
                PPIconButton(PPIcons.image, label: 'Choose from your photos', iconSize: 18, onTap: _choosePhoto),
              ]),
              const SizedBox(height: 18),
              AnimatedSize(
                duration: const Duration(milliseconds: 250),
                curve: PPMotion.standard,
                alignment: Alignment.topCenter,
                child: _tab == 'bg' ? _backdrops() : _frames(),
              ),
              const SizedBox(height: 18),
              PPButton('Save photo', onTap: _save),
            ]),
          ),
        ]),
      ),
    );
  }
}
