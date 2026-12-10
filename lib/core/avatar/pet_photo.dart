import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../widgets/widgets.dart';
import 'avatar_spec.dart';
import 'pet_cutout.dart';
import 'pet_toon.dart';

/// What the owner chose in the pet photo sheet.
sealed class PetPhotoChoice {
  const PetPhotoChoice();
}

/// A new photo, already copied into the app's own folder. [path] is the AI cartoon of the pet when
/// one could be made, else its cut-out, else the photo itself ([avatar] is the drawn cartoon matched to the photo).
class PetPhotoPicked extends PetPhotoChoice {
  const PetPhotoPicked(this.path, {this.avatar});
  final String path;
  final AvatarSpec? avatar;
}

/// Go back to the cartoon avatar.
class PetPhotoRemoved extends PetPhotoChoice {
  const PetPhotoRemoved();
}

/// Sheet: take a photo, choose one from the library, or (when a photo is set) use the cartoon again.
/// The photo is resized and copied into the app's documents folder, so it stays on this phone
/// and survives the original being deleted from the library. Then the pet is cut out of it and the
/// cartoon is matched to it ([PetCutout], on the phone). Returns null when cancelled.
Future<PetPhotoChoice?> choosePetPhoto(BuildContext context,
    {required String petId, required String petName, String? current, AvatarSpec? avatar, String species = 'dog', String breed = ''}) async {
  final source = await showPPSheet<Object>(context, title: '$petName\'s photo', builder: (ctx) {
    final c = ctx.pp;
    Widget row(String icon, String label, Object value, {Color? color}) => PPListRow(
          divider: false,
          leading: PPIconBox(icon, background: c.ground, color: color ?? c.ink),
          title: label,
          titleStyle: PPText.bodyStrong.copyWith(color: color ?? c.ink),
          onTap: () => Navigator.pop(ctx, value),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      row(PPIcons.camera, 'Take a photo', ImageSource.camera),
      row(PPIcons.photo, 'Choose from photos', ImageSource.gallery),
      if (current != null) row(PPIcons.paw, 'Use the cartoon avatar', 'cartoon', color: c.redText),
      const SizedBox(height: 6),
      Text('Petlee draws $petName as a cartoon on this phone. Nothing is uploaded.', style: PPText.caption.copyWith(color: c.muted), textAlign: TextAlign.center),
    ]);
  });
  if (source == null) return null;
  if (source == 'cartoon') {
    await _deleteOwned(current);
    return const PetPhotoRemoved();
  }
  try {
    final x = await ImagePicker().pickImage(source: source as ImageSource, maxWidth: 1600, maxHeight: 1600, imageQuality: 92);
    if (x == null) return null;
    final dir = Directory('${(await getApplicationDocumentsDirectory()).path}/pet_photos');
    await dir.create(recursive: true);
    final ext = x.path.toLowerCase().endsWith('.png') ? 'png' : 'jpg';
    final dest = '${dir.path}/${petId}_${DateTime.now().millisecondsSinceEpoch}.$ext';
    await File(x.path).copy(dest);
    await _deleteOwned(current);
    if (!context.mounted) return PetPhotoPicked(dest);
    final start = avatar ?? AvatarSpec.forSpecies(species);
    final cut = await cutOutWithProgress(context, dest, petName: petName, avatar: start, species: species, breed: breed);
    // the pet redrawn as a cartoon by the on-phone AI, from the cut-out (or the whole photo when no cut-out could be made)
    final toon = !context.mounted ? null : await toonWithProgress(context, cut?.path ?? dest, petName: petName);
    // no cut-out on this phone: still draw the cartoon to match the photo
    return PetPhotoPicked(toon ?? cut?.path ?? dest, avatar: cut?.spec ?? await PetCutout.matchFromPhoto(dest, current: start, species: species, breed: breed));
  } catch (e) {
    if (context.mounted) toastPP(context, source == ImageSource.camera ? 'Could not open the camera.' : 'Could not open your photos.');
    return null;
  }
}

/// Runs [PetCutout.make] behind a small "Finding Milo in the photo…" card.
Future<PetCutoutResult?> cutOutWithProgress(BuildContext context, String photo,
    {required String petName, required AvatarSpec avatar, required String species, String breed = ''}) async {
  final r = await _withBusyCard(context, 'Finding $petName in the photo…', 'On this phone, a few seconds.',
      () => PetCutout.make(photo, current: avatar, species: species, breed: breed));
  if (r == null && context.mounted) {
    toastPP(context, PetCutout.notReady ? 'The cut-out tool is still getting ready on this phone. Try Cut-out again in a minute.' : 'Could not find $petName in the photo, so it is shown as it is.');
  }
  return r;
}

/// Runs [PetToon.make] behind a small "Drawing Milo as a cartoon…" card. Returns the cartoon's path, or null.
Future<String?> toonWithProgress(BuildContext context, String cutout, {required String petName}) async {
  final r = await _withBusyCard(context, 'Drawing $petName as a cartoon…', 'AI on this phone. Nothing is uploaded.', () => PetToon.make(cutout));
  if (r == null && context.mounted) toastPP(context, 'Could not draw the cartoon on this phone, so the cut-out is shown.');
  return r;
}

/// Shows a small card with a spinner while [work] runs, then closes it.
Future<T?> _withBusyCard<T>(BuildContext context, String title, String subtitle, Future<T?> Function() work) async {
  final nav = Navigator.of(context, rootNavigator: true);
  var open = true;
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    useRootNavigator: true,
    builder: (ctx) {
      final c = ctx.pp;
      return PopScope(
        canPop: false,
        child: Center(
          child: Container(
            width: 250,
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
            decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(24)),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(width: 34, height: 34, child: CircularProgressIndicator(strokeWidth: 3, color: c.ink)),
              const SizedBox(height: 16),
              Text(title, textAlign: TextAlign.center, style: PPText.bodyStrong.copyWith(color: c.ink, decoration: TextDecoration.none)),
              const SizedBox(height: 4),
              Text(subtitle, textAlign: TextAlign.center, style: PPText.caption.copyWith(color: c.muted, decoration: TextDecoration.none)),
            ]),
          ),
        ),
      );
    },
  ).whenComplete(() => open = false);
  final r = await work();
  if (open) nav.pop();
  return r;
}

/// Deletes an old photo and its cut-out, but only if they live in our own folder.
Future<void> _deleteOwned(String? path) async {
  if (path == null || !path.contains('/pet_photos/')) return;
  for (final p in {path, originalOf(path), cutoutPathFor(path), toonPathFor(path)}) {
    if (p == null) continue;
    try {
      final f = File(p);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }
}

/// Deletes a photo the app owns, together with its cut-out (for "use the cartoon").
Future<void> deletePetPhoto(String? path) => _deleteOwned(path);
