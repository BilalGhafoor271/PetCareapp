import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../widgets/widgets.dart';

/// What the owner chose in the pet photo sheet.
sealed class PetPhotoChoice {
  const PetPhotoChoice();
}

/// A new photo, already copied into the app's own folder.
class PetPhotoPicked extends PetPhotoChoice {
  const PetPhotoPicked(this.path);
  final String path;
}

/// Go back to the cartoon avatar.
class PetPhotoRemoved extends PetPhotoChoice {
  const PetPhotoRemoved();
}

/// Sheet: take a photo, choose one from the library, or (when a photo is set) use the cartoon again.
/// The photo is resized and copied into the app's documents folder, so it stays on this phone
/// and survives the original being deleted from the library. Returns null when cancelled.
Future<PetPhotoChoice?> choosePetPhoto(BuildContext context, {required String petId, required String petName, String? current}) async {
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
      Text('The photo stays on this phone.', style: PPText.caption.copyWith(color: c.muted), textAlign: TextAlign.center),
    ]);
  });
  if (source == null) return null;
  if (source == 'cartoon') {
    await _deleteOwned(current);
    return const PetPhotoRemoved();
  }
  try {
    final x = await ImagePicker().pickImage(source: source as ImageSource, maxWidth: 1000, maxHeight: 1000, imageQuality: 85);
    if (x == null) return null;
    final dir = Directory('${(await getApplicationDocumentsDirectory()).path}/pet_photos');
    await dir.create(recursive: true);
    final ext = x.path.toLowerCase().endsWith('.png') ? 'png' : 'jpg';
    final dest = '${dir.path}/${petId}_${DateTime.now().millisecondsSinceEpoch}.$ext';
    await File(x.path).copy(dest);
    await _deleteOwned(current);
    return PetPhotoPicked(dest);
  } catch (e) {
    if (context.mounted) toastPP(context, source == ImageSource.camera ? 'Could not open the camera.' : 'Could not open your photos.');
    return null;
  }
}

/// Deletes an old photo, but only if it lives in our own folder.
Future<void> _deleteOwned(String? path) async {
  if (path == null || !path.contains('/pet_photos/')) return;
  try {
    final f = File(path);
    if (await f.exists()) await f.delete();
  } catch (_) {}
}
