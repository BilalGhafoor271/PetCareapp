import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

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

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final pet = healthPet(context);
    final ex = _existing;
    final hasFile = _path != null && File(_path!).existsSync();
    return PPSubPage(
      title: ex == null ? 'Add a record' : ex.title,
      subtitle: pet == null ? null : 'For ${pet.name}',
      bottom: PPButton(ex == null ? 'Save record' : 'Save', onTap: _busy ? null : _save),
      children: [
        PPSegmented<String>(options: const [('photo', 'Photo'), ('note', 'Note')], value: _kind, onChanged: (v) => setState(() => _kind = v)),
        if (_kind == 'photo') ...[
          if (hasFile)
            ClipRRect(borderRadius: BorderRadius.circular(22), child: Image.file(File(_path!), fit: BoxFit.cover, width: double.infinity))
          else
            PPCard(
              radius: 22,
              color: c.soft,
              border: c.line,
              padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
              child: Column(children: [
                PPIcon(ex?.kind == 'file' ? PPIcons.file : PPIcons.photo, size: 34, color: c.muted),
                const SizedBox(height: 8),
                Text(
                  ex?.kind == 'file' ? '${ex!.pages} ${ex.pages == 1 ? 'page' : 'pages'} · saved file' : 'Snap the paper record or pick a photo.',
                  textAlign: TextAlign.center,
                  style: PPText.caption.copyWith(color: c.muted),
                ),
              ]),
            ),
          Row(children: [
            Expanded(child: PPButton('Take photo', kind: PPButtonKind.outline, icon: PPIcons.camera, height: 48, radius: 14, onTap: _busy ? null : () => _pick(ImageSource.camera))),
            const SizedBox(width: 8),
            Expanded(child: PPButton(hasFile ? 'Replace' : 'Choose', kind: PPButtonKind.outline, icon: PPIcons.photo, height: 48, radius: 14, onTap: _busy ? null : () => _pick(ImageSource.gallery))),
          ]),
        ],
        PPField(label: 'Name', controller: _title, hint: _kind == 'note' ? 'e.g. Food allergy note' : 'e.g. Vaccination certificate'),
        PPCard(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: PPListRow(
            divider: false,
            chevron: true,
            leading: PPIconBox(PPIcons.calendar, background: c.soft, color: c.ink),
            title: 'Date',
            subtitle: Fmt.date(_date, withYear: true),
            onTap: () async {
              final d = await pickDate(context, _date, last: DateTime.now());
              if (d != null) setState(() => _date = d);
            },
          ),
        ),
        PPField(label: _kind == 'note' ? 'Note' : 'Note (optional)', controller: _note, hint: 'e.g. All values normal. Recheck in a year.', maxLines: _kind == 'note' ? 6 : 3),
        if (ex != null)
          PPButton('Delete record', kind: PPButtonKind.danger, onTap: () async {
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
    );
  }
}
