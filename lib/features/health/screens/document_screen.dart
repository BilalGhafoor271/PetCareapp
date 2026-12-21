import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/format.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/repo.dart';
import '../health_store.dart';
import '../widgets/health_widgets.dart';

/// Add or view a health document (args: String? documentId): a photo of a paper record or a typed note.
/// Photos are copied into the app's own folder on the device; nothing is uploaded.
class DocumentScreen extends StatefulWidget {
  const DocumentScreen({super.key});
  @override
  State<DocumentScreen> createState() => _DocumentScreenState();
}

class _DocumentScreenState extends State<DocumentScreen> {
  HealthDoc? _existing;
  bool _init = false;
  final _title = TextEditingController();
  final _note = TextEditingController();
  String _kind = 'photo';
  String? _path;
  DateTime _date = DateTime.now();
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final d = context.appRead.health.documentById(ModalRoute.of(context)?.settings.arguments as String?);
    if (d != null) {
      _existing = d;
      _title.text = d.title;
      _note.text = d.note;
      _kind = d.kind == 'note' ? 'note' : 'photo';
      _path = d.path;
      _date = d.date;
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    setState(() => _busy = true);
    try {
      final x = await ImagePicker().pickImage(source: source, maxWidth: 2200, imageQuality: 85);
      if (x == null) return;
      final dir = Directory('${(await getApplicationDocumentsDirectory()).path}/health_docs');
      if (!dir.existsSync()) dir.createSync(recursive: true);
      final ext = x.path.contains('.') ? x.path.substring(x.path.lastIndexOf('.')) : '.jpg';
      final dest = '${dir.path}/${newId('doc')}$ext';
      await File(x.path).copy(dest);
      if (mounted) setState(() => _path = dest);
    } catch (_) {
      if (mounted) toastPP(context, 'Could not add the photo');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _save() {
    final title = _title.text.trim();
    if (title.isEmpty) {
      toastPP(context, 'Give it a name');
      return;
    }
    if (_kind == 'photo' && _path == null && _existing?.kind != 'file') {
      toastPP(context, 'Add a photo, or switch to a note');
      return;
    }
    if (_kind == 'note' && _note.text.trim().isEmpty) {
      toastPP(context, 'Write the note first');
      return;
    }
    final app = context.appRead;
    final pet = app.pets.active;
    if (pet == null) return;
    final d = _existing ?? HealthDoc(id: newId('d'), petId: pet.id, title: title, date: _date);
    d
      ..title = title
      ..date = _date
      ..kind = _existing?.kind == 'file' && _path == null && _kind == 'photo' ? 'file' : _kind
      ..path = _kind == 'photo' ? _path : null
      ..note = _note.text.trim();
    app.health.saveDocument(d);
    Navigator.pop(context);
    toastPP(context, _existing == null ? 'Saved to records' : 'Saved');
  }

  void _share(HealthDoc d) {
    final pet = healthPet(context);
    final text = '${d.title}${pet == null ? '' : ' (${pet.name})'} · ${Fmt.date(d.date, withYear: true)}${d.note.isEmpty ? '' : '\n\n${d.note}'}';
    final p = d.path;
    if (p != null && File(p).existsSync()) {
      SharePlus.instance.share(ShareParams(files: [XFile(p)], text: text, subject: d.title));
    } else {
      SharePlus.instance.share(ShareParams(text: text, subject: d.title));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final pet = healthPet(context);
    final shared = pet?.isShared ?? false;
    final ex = _existing;
    final hasFile = _path != null && File(_path!).existsSync();
    return PPSubPage(
      title: ex == null ? 'Add a record' : ex.title,
      subtitle: pet == null ? null : 'For ${pet.name}',
      gap: 0,
      trailing: ex == null ? null : PPIconButton(PPIcons.upload, label: 'Share', background: Colors.transparent, onTap: () => _share(ex)),
      bottom: shared ? null : PPButton(ex == null ? 'Save record' : 'Save', onTap: _busy ? null : _save),
      children: [
        if (shared) ...[PPNotice('Only ${pet!.sharedBy} can change ${pet.name}’s documents.', kind: PPNoticeKind.sky), const Gap(12)],
        const Gap(4),
        PPSegmented<String>(options: const [('photo', 'Photo'), ('note', 'Note')], value: _kind, onChanged: (v) => setState(() => _kind = v)),
        if (_kind == 'photo') ...[
          const Gap(12),
          if (hasFile)
            ClipRRect(borderRadius: BorderRadius.circular(22), child: Image.file(File(_path!), fit: BoxFit.cover, width: double.infinity, height: 220))
          else
            DashedBorder(
              color: c.line2,
              radius: 22,
              child: SizedBox(
                height: 180,
                width: double.infinity,
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  PPIcon(ex?.kind == 'file' ? PPIcons.doc : PPIcons.image, size: 24, color: c.ink),
                  const SizedBox(height: 14),
                  Text(ex?.kind == 'file' ? 'Saved file' : 'Snap the paper record', style: PPText.h4.copyWith(color: c.ink)),
                  const SizedBox(height: 4),
                  Text(
                    ex?.kind == 'file' ? '${ex!.pages} ${ex.pages == 1 ? 'page' : 'pages'}' : 'Vaccination cards, lab results, prescriptions',
                    textAlign: TextAlign.center,
                    style: PPText.xs.copyWith(color: c.muted),
                  ),
                ]),
              ),
            ),
          const Gap(10),
          Row(children: [
            Expanded(child: PPButton('Take photo', kind: PPButtonKind.outline, icon: PPIcons.camera, height: 44, onTap: _busy ? null : () => _pick(ImageSource.camera))),
            const SizedBox(width: 10),
            Expanded(child: PPButton(hasFile ? 'Replace' : 'Choose', kind: PPButtonKind.outline, icon: PPIcons.image, height: 44, onTap: _busy ? null : () => _pick(ImageSource.gallery))),
          ]),
        ],
        const FieldLabel('Name'),
        PPField(controller: _title, hint: _kind == 'note' ? 'e.g. Food allergy note' : 'e.g. Vaccination certificate'),
        const Gap(10),
        PPGroup(children: [
          HealthRow(
            icon: PPIcons.cal,
            chevron: true,
            title: 'Date',
            subtitle: Fmt.date(_date, withYear: true),
            onTap: () async {
              final d = await pickDate(context, _date, last: DateTime.now());
              if (d != null) setState(() => _date = d);
            },
          ),
        ]),
        FieldLabel('Note', optional: _kind == 'note' ? null : 'Optional'),
        PPField(controller: _note, hint: 'e.g. All values normal. Recheck in a year.', maxLines: _kind == 'note' ? 6 : 4),
        if (_kind == 'note' && pet != null) ...[
          const Gap(12),
          PPNotice(
            pet.allergies.isEmpty
                ? 'Petlee AI reads allergies from ${pet.name}\'s profile. Add any allergy there too, so food advice skips it.'
                : 'Petlee AI also knows ${pet.name}\'s allergies from the profile (${pet.allergies}), so food advice skips them.',
            kind: PPNoticeKind.sky,
            icon: PPIcons.ask,
          ),
        ],
        if (ex != null && !shared) ...[
          const Gap(16),
          PPButton('Delete record', kind: PPButtonKind.danger, icon: PPIcons.trash, height: 44, onTap: () async {
            final ok = await confirmPP(context, title: 'Delete "${ex.title}"?', confirm: 'Delete', danger: true);
            if (!ok || !context.mounted) return;
            final p = ex.path;
            context.appRead.health.deleteDocument(ex.id);
            if (p != null) {
              try {
                final f = File(p);
                if (f.existsSync()) f.deleteSync();
              } catch (_) {}
            }
            Navigator.pop(context);
          }),
        ],
      ],
    );
  }
}
