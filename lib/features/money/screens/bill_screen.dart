import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/format.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/bill_reader.dart';
import '../../../data/docx_text.dart';
import '../../../data/repo.dart';
import '../../../engine/bill_explainer.dart';
import '../money_store.dart';
import '../widgets/money_widgets.dart';

/// Explain a bill: take a photo, choose a photo or PDF, or paste the text. The phone reads it
/// (no internet), finds each line and its price, and explains every line in plain words.
class BillScreen extends StatefulWidget {
  const BillScreen({super.key});
  @override
  State<BillScreen> createState() => _BillScreenState();
}

class _BillScreenState extends State<BillScreen> {
  bool _reading = false;
  BillResult? _result;
  String? _photo; // kept as the receipt when saving

  // ---------------------------------------------------------------- getting the bill

  /// The one "Upload bill" button: take a photo, or choose a file (PDF, Word or picture).
  Future<void> _upload() async {
    final choice = await showPPSheet<String>(context, title: 'Upload bill', builder: (ctx) {
      final c = ctx.pp;
      Widget row(String icon, String title, String sub, String value) => PPListRow(
            divider: false,
            leading: PPIconBox(icon, background: c.tanSoft, color: c.tanText, size: 46, iconSize: 22),
            title: title,
            subtitle: sub,
            chevron: true,
            onTap: () => Navigator.pop(ctx, value),
          );
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        row(PPIcons.camera, 'Take a photo', 'Lay the bill flat in good light', 'camera'),
        row(PPIcons.file, 'Choose from library', 'PDF, Word file or picture', 'library'),
      ]);
    });
    if (!mounted || choice == null) return;
    if (choice == 'camera') return _fromCamera();
    return _fromLibrary();
  }

  Future<void> _fromCamera() async {
    try {
      final x = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 2400, maxHeight: 2400, imageQuality: 90);
      if (x == null) return;
      await _read(x.path, photo: true);
    } catch (_) {
      if (mounted) toastPP(context, 'Could not open the camera.');
    }
  }

  static const _pictures = {'jpg', 'jpeg', 'png', 'heic', 'heif', 'webp'};

  Future<void> _fromLibrary() async {
    try {
      final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['pdf', 'docx', 'jpg', 'jpeg', 'png', 'heic', 'heif', 'webp']);
      final path = files.isEmpty ? null : files.first.path;
      if (path == null) return;
      final ext = path.split('.').last.toLowerCase();
      if (ext == 'docx') return await _readWord(path);
      if (ext == 'pdf' || _pictures.contains(ext)) return await _read(path, photo: ext != 'pdf');
      if (mounted) toastPP(context, 'Please choose a PDF, Word file or picture.');
    } catch (_) {
      if (mounted) toastPP(context, 'Could not open that file.');
    }
  }

  Future<void> _readWord(String path) async {
    setState(() => _reading = true);
    var text = '';
    try {
      text = await DocxText.read(path);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _reading = false;
      _photo = null;
      _result = BillExplainer.fromText(text);
    });
    if (text.trim().isEmpty) toastPP(context, 'No text found in that Word file.');
  }

  Future<void> _read(String path, {required bool photo}) async {
    setState(() => _reading = true);
    final lines = await BillReader.read(path);
    if (!mounted) return;
    final r = BillExplainer.fromLines(lines);
    setState(() {
      _reading = false;
      _photo = photo ? path : null;
      _result = r;
    });
    if (lines.isEmpty) toastPP(context, 'No text found. Try a clearer photo.');
  }

  void _example() => setState(() {
        _photo = null;
        _result = BillExplainer.fromText(BillExplainer.sampleText);
      });

  // ---------------------------------------------------------------- saving to Money

  Future<void> _save(BillResult r) async {
    final app = context.appRead;
    final pets = app.pets.pets;
    if (pets.isEmpty) return toastPP(context, 'Add a pet first');
    final amount = TextEditingController(text: amountText(r.grandTotal));
    final what = TextEditingController(text: r.clinic ?? 'Clinic bill');
    var petId = app.pets.active?.id ?? pets.first.id;
    final cat = r.moneyCategory;
    final ok = await showPPSheet<bool>(context, title: 'Save to Money', builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
          final c = ctx.pp;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PPField(label: 'Amount', controller: amount, suffix: app.currency, keyboardType: const TextInputType.numberWithOptions(decimal: true)),
            const SizedBox(height: 12),
            PPField(label: 'Name', controller: what),
            if (pets.length > 1) ...[
              const SizedBox(height: 12),
              Text('For', style: PPText.label.copyWith(color: c.ink)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final p in pets) PPChip(p.name, expand: false, selected: petId == p.id, onTap: () => set(() => petId = p.id)),
              ]),
            ],
            const SizedBox(height: 10),
            Text('Saved under ${expCatLabel(cat)}. You can change it later.', style: PPText.caption.copyWith(color: c.muted)),
            const SizedBox(height: 14),
            PPButton('Save', onTap: () => Navigator.pop(ctx, true)),
          ]);
        }));
    final (a, w) = (amount.text, what.text.trim());
    disposeAfterSheet([amount, what]);
    if (ok != true || !mounted) return;
    final v = parseAmount(a);
    if (v == null || v <= 0) return toastPP(context, 'Enter the amount');
    final receipt = await _keepPhoto(_photo);
    final note = r.charges.map((i) => '${i.title}: ${Fmt.money(i.amount, app.currency)}').join('\n');
    app.money.saveExpense(Expense(id: newId('e'), petId: petId, label: w.isEmpty ? 'Clinic bill' : w, amount: v, category: cat, date: DateTime.now(), note: note, receiptPath: receipt));
    if (!mounted) return;
    toastPP(context, 'Saved to Money: ${Fmt.money(v, app.currency)}');
    Navigator.pop(context);
  }

  /// Copies the bill photo into the app's own folder so the receipt stays after the original is gone.
  Future<String?> _keepPhoto(String? path) async {
    if (path == null) return null;
    try {
      final dir = Directory('${(await getApplicationDocumentsDirectory()).path}/receipts');
      await dir.create(recursive: true);
      final dest = '${dir.path}/bill_${DateTime.now().millisecondsSinceEpoch}.jpg';
      await File(path).copy(dest);
      return dest;
    } catch (_) {
      return path;
    }
  }

  // ---------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    final r = _result;
    return PPSubPage(
      title: 'Explain a bill',
      children: _reading ? [const _Reading()] : (r == null ? _start(context) : _explained(context, r)),
    );
  }

  List<Widget> _start(BuildContext context) {
    final c = context.pp;
    return [
      PPCard(
        radius: 24,
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PPIconBox(PPIcons.receipt, background: c.tanSoft, color: c.tanText, size: 52, iconSize: 26),
          const SizedBox(height: 12),
          Text('What did I pay for?', style: PPText.display(26, height: 30, color: c.ink)),
          const SizedBox(height: 6),
          Text('Upload a pet clinic bill and we will explain every line in plain words: what it is, what it costs and what to ask about.', style: PPText.body.copyWith(color: c.ink2)),
          const SizedBox(height: 16),
          PPButton('Upload bill', icon: PPIcons.share, onTap: _upload),
          const SizedBox(height: 8),
          Center(child: Text('Photo, PDF or Word file', style: PPText.caption.copyWith(color: c.muted))),
        ]),
      ),
      PPButton('See an example', kind: PPButtonKind.secondary, onTap: _example),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        PPIcon(PPIcons.lock, size: 14, color: c.muted),
        const SizedBox(width: 6),
        Flexible(child: Text('Read on this phone. Nothing is uploaded to the internet.', style: PPText.caption.copyWith(color: c.muted))),
      ]),
    ];
  }

  List<Widget> _explained(BuildContext context, BillResult r) {
    final c = context.pp;
    final cur = context.app.currency;
    String money(num v) => Fmt.money(v, cur);

    if (r.isEmpty) {
      return [
        PPCard(
          radius: 24,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('We could not find any prices', style: PPText.section.copyWith(color: c.ink)),
            const SizedBox(height: 6),
            Text('Try again with the whole bill in the photo, flat and in good light, or choose the PDF.', style: PPText.body.copyWith(color: c.ink2)),
          ]),
        ),
        PPButton('Try again', onTap: () => setState(() => _result = null)),
      ];
    }

    final adds = r.addsUp;
    final kinds = r.byKind;
    final charged = r.charges.fold(0.0, (a, b) => a + b.amount);
    final top = kinds.isEmpty ? null : kinds.first;
    final big = r.biggest;
    return [
      // ---------------------------------------------- total and check
      PPCard(
        radius: 24,
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (r.clinic != null || r.date != null)
            Text([r.clinic, r.date].whereType<String>().join(' · '), style: PPText.text(14, weight: 700, color: c.muted), maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text.rich(TextSpan(children: [
            TextSpan(text: r.total == null ? 'Lines add up to ' : 'Total ', style: PPText.text(20, weight: 700, color: c.ink)),
            TextSpan(text: money(r.grandTotal), style: PPText.number(28, color: c.ink)),
          ])),
          const SizedBox(height: 4),
          Text('${r.charges.length} ${r.charges.length == 1 ? 'item' : 'items'}${r.tax != null ? ' · tax ${money(r.tax!)}' : ''}${r.discounts.isNotEmpty ? ' · ${money(-r.discounts.fold(0.0, (a, b) => a + b.amount))} off' : ''}',
              style: PPText.caption.copyWith(color: c.muted)),
          if (adds != null) ...[
            const SizedBox(height: 12),
            _Note(
              ok: adds,
              text: adds ? 'The lines add up to the total.' : 'The lines don\'t add up to the total. Some lines may have been read wrongly, so check them against the paper bill.',
            ),
          ],
        ]),
      ),

      // ---------------------------------------------- in short
      if (top != null)
        PPCard(
          radius: 24,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('In short', style: PPText.section.copyWith(color: c.ink)),
            const SizedBox(height: 6),
            Text(
              [
                'Most of this bill (${(top.$2 / (charged <= 0 ? 1 : charged) * 100).round()}%) was ${top.$1.label.toLowerCase()}.',
                if (big != null) 'The biggest single cost was ${big.title.toLowerCase()}: ${money(big.amount)}.',
                if (r.unsure.isNotEmpty) '${r.unsure.length} ${r.unsure.length == 1 ? 'line is' : 'lines are'} not in our list. Ask the clinic about ${r.unsure.length == 1 ? 'it' : 'them'}.',
              ].join(' '),
              style: PPText.body.copyWith(color: c.ink2),
            ),
            const SizedBox(height: 10),
            for (final (k, v) in kinds)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Expanded(child: Text(k.label, style: PPText.text(15, weight: 700, color: c.ink))),
                    Text(money(v), style: PPText.text(15, weight: 800, color: c.ink)),
                  ]),
                  const SizedBox(height: 4),
                  PPProgressBar(value: charged <= 0 ? 0 : v / charged, color: catColors(context, k.moneyCategory).$1, height: 6),
                ]),
              ),
          ]),
        ),

      // ---------------------------------------------- line by line
      Text('Line by line', style: PPText.section.copyWith(color: c.ink)),
      for (final i in r.items) _ItemCard(item: i, money: money),

      if (r.unreadable.isNotEmpty)
        PPCard(
          radius: 20,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Prices we could not match to a name', style: PPText.bodyStrong.copyWith(color: c.ink)),
            const SizedBox(height: 4),
            for (final u in r.unreadable) Text('• $u', style: PPText.caption.copyWith(color: c.ink2)),
            const SizedBox(height: 4),
            Text('Check these on the paper bill.', style: PPText.caption.copyWith(color: c.muted)),
          ]),
        ),

      if (r.unsure.isNotEmpty)
        PPCard(
          radius: 20,
          color: c.amberSoft,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Questions to ask the clinic', style: PPText.bodyStrong.copyWith(color: c.amberText)),
            const SizedBox(height: 6),
            for (final i in r.unsure) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(i.kind == BillKind.medicine ? '• What is "${i.name}" for, and how do I give it?' : '• What was "${i.name}" for?', style: PPText.body.copyWith(color: c.ink))),
          ]),
        ),

      Text('This explains what each line usually means. It is not advice about your pet. If something looks wrong, ask the clinic.', style: PPText.caption.copyWith(color: c.muted), textAlign: TextAlign.center),
      PPButton('Save to Money', icon: PPIcons.plus, onTap: () => _save(r)),
      PPButton('Explain another bill', kind: PPButtonKind.secondary, onTap: () => setState(() => _result = null)),
    ];
  }
}

class _Reading extends StatelessWidget {
  const _Reading();
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return PPCard(
      radius: 24,
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
      child: Column(children: [
        SizedBox(width: 36, height: 36, child: CircularProgressIndicator(strokeWidth: 3, color: c.ink)),
        const SizedBox(height: 16),
        Text('Reading your bill…', style: PPText.section.copyWith(color: c.ink)),
        const SizedBox(height: 4),
        Text('This happens on your phone.', style: PPText.caption.copyWith(color: c.muted)),
      ]),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.ok, required this.text});
  final bool ok;
  final String text;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: ok ? c.leafSoft : c.amberSoft, borderRadius: BorderRadius.circular(14)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PPIcon(ok ? PPIcons.check : PPIcons.warn, size: 18, color: ok ? c.leaf : c.amberText),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: PPText.text(14, weight: 700, color: ok ? c.ink : c.amberText))),
      ]),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({required this.item, required this.money});
  final BillItem item;
  final String Function(num) money;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final i = item;
    final showName = i.name.toLowerCase() != i.title.toLowerCase();
    return PPCard(
      radius: 20,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CatBox(i.kind.moneyCategory, size: 38),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Text(i.title, style: PPText.text(16, weight: 800, color: c.ink))),
              const SizedBox(width: 8),
              Text(money(i.amount), style: PPText.text(16, weight: 800, color: i.amount < 0 ? c.leaf : c.ink)),
            ]),
            if (showName) Padding(padding: const EdgeInsets.only(top: 2), child: Text('On the bill: ${i.name}', style: PPText.caption.copyWith(color: c.muted))),
            const SizedBox(height: 6),
            Text(i.plain, style: PPText.body.copyWith(color: c.ink2)),
            if (i.extra != null || i.strength != null) ...[
              const SizedBox(height: 4),
              Text([if (i.strength != null && (i.sure || i.kind != BillKind.medicine)) 'Strength or size: ${i.strength}.', ?i.extra].join(' '), style: PPText.caption.copyWith(color: c.ink2)),
            ],
            if (!i.sure) ...[
              const SizedBox(height: 8),
              Align(alignment: Alignment.centerLeft, child: PPBadge(i.title == i.name ? 'Not sure' : 'Name not in our list', background: c.amberSoft, color: c.amberText, icon: PPIcons.warn)),
            ],
          ]),
        ),
      ]),
    );
  }
}
