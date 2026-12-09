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
  BillResult? _savedFor; // the result already saved to Money (so the save button shows a tick)

  // ---------------------------------------------------------------- getting the bill

  /// The one "Upload a bill" button: take a photo, choose a photo, or choose a file (PDF, Word or picture).
  Future<void> _upload() async {
    final choice = await showPPSheet<String>(context, title: 'Upload a bill', builder: (ctx) {
      final c = ctx.pp;
      Widget row(String icon, String title, String sub, String value) => PPListRow(
            divider: false,
            leading: PPIconBox(icon, background: c.clayT, color: c.clay, size: 46, iconSize: 22, radius: 14, solid: true),
            title: title,
            subtitle: sub,
            chevron: true,
            onTap: () => Navigator.pop(ctx, value),
          );
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        row(PPIcons.camera, 'Take a photo', 'Lay the bill flat in good light', 'camera'),
        row(PPIcons.image, 'Choose a photo', 'A picture of the bill from your photos', 'photos'),
        row(PPIcons.doc, 'Choose a file', 'PDF, Word file or picture', 'file'),
      ]);
    });
    if (!mounted || choice == null) return;
    if (choice == 'camera') return _fromCamera();
    if (choice == 'photos') return _fromPhotos();
    return _fromLibrary();
  }

  Future<void> _fromPhotos() async {
    try {
      final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2400, maxHeight: 2400, imageQuality: 90);
      if (x == null) return;
      await _read(x.path, photo: true);
    } catch (_) {
      if (mounted) toastPP(context, 'Could not open your photos.');
    }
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
    if (identical(_savedFor, r)) return toastPP(context, 'Already saved to Money');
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
    setState(() => _savedFor = r);
    toastPP(context, 'Saved to Money · ${expCatLabel(cat)}');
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
    final c = context.pp;
    final explained = !_reading && r != null && !r.isEmpty;
    final saved = r != null && identical(_savedFor, r);
    return PPSubPage(
      title: r == null || _reading ? 'Explain a bill' : 'Bill, explained',
      gap: 0,
      onBack: r != null && !_reading ? () => setState(() => _result = null) : null,
      trailing: explained
          ? PPIconButton(saved ? PPIcons.check : PPIcons.download,
              label: 'Save to Money', border: false, background: Colors.transparent, color: saved ? c.moss : c.ink, onTap: () => _save(r))
          : null,
      children: _reading ? [const _Reading()] : (r == null ? _start(context) : _explained(context, r)),
    );
  }

  List<Widget> _start(BuildContext context) {
    final c = context.pp;
    return [
      const SizedBox(height: 6),
      const _BillHero(),
      const SizedBox(height: 20),
      Text('What did I\npay for?', style: PPText.d2.copyWith(color: c.ink)),
      const SizedBox(height: 8),
      // "what it usually costs" from the design is left out: the explainer has no price data.
      Text("Upload a pet care bill and we'll explain every line in plain words: what it is, and what to ask about.", style: PPText.p.copyWith(color: c.ink2)),
      const SizedBox(height: 20),
      PPGoButton('Upload a bill', onTap: _upload),
      const SizedBox(height: 8),
      Text('Photo, PDF or Word file', style: PPText.xs.copyWith(color: c.muted), textAlign: TextAlign.center),
      const SizedBox(height: 16),
      Center(
        child: PPTap(
          onTap: _example,
          semanticLabel: 'See an example first',
          child: Text('See an example first',
              style: PPText.text(13, weight: 600, color: c.ink).copyWith(decoration: TextDecoration.underline, decorationColor: c.line2)),
        ),
      ),
      const SizedBox(height: 20),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        PPIcon(PPIcons.lock, size: 14, color: c.muted),
        const SizedBox(width: 8),
        Flexible(child: Text('Read on this phone. Nothing is uploaded.', style: PPText.xs.copyWith(color: c.muted))),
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
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('We could not find any prices', style: PPText.h3.copyWith(color: c.ink)),
            const SizedBox(height: 6),
            Text('Try again with the whole bill in the photo, flat and in good light, or choose the PDF.', style: PPText.p.copyWith(color: c.ink2)),
          ]),
        ),
        const SizedBox(height: 16),
        PPButton('Try again', onTap: () => setState(() => _result = null)),
      ];
    }

    final adds = r.addsUp;
    final kinds = r.byKind;
    final charges = r.charges;
    final charged = charges.fold(0.0, (a, b) => a + b.amount);
    final top = kinds.isEmpty ? null : kinds.first;
    final big = r.biggest;
    final discount = -r.discounts.fold(0.0, (a, b) => a + b.amount);
    final twice = _sameLines(charges);
    final bold = PPText.text(14.5, weight: 700, height: 21.75, color: c.ink);
    final plainStyle = PPText.p.copyWith(color: c.ink);

    return [
      // ---------------------------------------------- total and check
      PPCard(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (r.clinic != null || r.date != null)
            Text([r.clinic, if (r.date != null) _niceDate(r.date!)].whereType<String>().join(' · '), style: PPText.xs.copyWith(color: c.muted), maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 6),
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(money(r.grandTotal), style: PPText.number(44, color: c.ink))),
          Text(
            [
              '${charges.length} ${charges.length == 1 ? 'item' : 'items'}',
              if (r.tax != null) 'tax ${money(r.tax!)}',
              if (discount > 0) '${money(discount)} discount',
            ].join(' · '),
            style: PPText.xs.copyWith(color: c.muted),
          ),
          const SizedBox(height: 12),
          if (adds == true && twice.isEmpty)
            PPNotice('', kind: PPNoticeKind.moss, icon: PPIcons.check, child: _rich('The lines add up to the total.', ' No double charges found.', c.moss))
          else if (adds == true)
            PPNotice('', kind: PPNoticeKind.amber, icon: PPIcons.alert, child: _rich('The lines add up to the total.', ' But ${twice.length == 1 ? '“${twice.first}” is' : '${twice.length} lines are'} on the bill twice. Ask if that is right.', c.amber))
          else if (adds == false)
            PPNotice('', kind: PPNoticeKind.amber, icon: PPIcons.alert, child: _rich("The lines don't add up to the total.", ' Some lines may have been read wrongly, so check them against the paper bill.', c.amber))
          else
            const PPNotice("We couldn't find a total on the bill, so this is the lines added up.", kind: PPNoticeKind.plain, icon: PPIcons.info),
        ]),
      ),

      // ---------------------------------------------- in short
      if (top != null) ...[
        Padding(padding: const EdgeInsets.fromLTRB(2, 26, 2, 12), child: Text('In short', style: PPText.h3.copyWith(color: c.ink))),
        Text.rich(TextSpan(style: plainStyle, children: [
          TextSpan(text: 'Most of this bill (${(top.$2 / (charged <= 0 ? 1 : charged) * 100).round()}%) was '),
          TextSpan(text: _kindLabel(top.$1).toLowerCase(), style: bold),
          const TextSpan(text: '.'),
          if (big != null) ...[
            const TextSpan(text: ' The biggest single cost was the '),
            TextSpan(text: '${big.title} at ${money(big.amount)}', style: bold),
            const TextSpan(text: '.'),
          ],
          if (r.unsure.isNotEmpty) TextSpan(text: ' ${r.unsure.length} ${r.unsure.length == 1 ? 'line is' : 'lines are'} not in our list. Ask the clinic about ${r.unsure.length == 1 ? 'it' : 'them'}.'),
        ])),
        const SizedBox(height: 14),
        ClipRRect(
          borderRadius: BorderRadius.circular(7),
          child: SizedBox(
            height: 14,
            child: Row(children: [
              for (var k = 0; k < kinds.length; k++) ...[
                if (k > 0) const SizedBox(width: 2),
                Flexible(flex: (kinds[k].$2 / (charged <= 0 ? 1 : charged) * 1000).round().clamp(1, 1000), child: Container(color: _kindColor(c, kinds[k].$1))),
              ],
            ]),
          ),
        ),
        const SizedBox(height: 12),
        for (var k = 0; k < kinds.length; k++)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(border: k > 0 ? Border(top: BorderSide(color: c.line)) : null),
            child: Row(children: [
              Container(width: 10, height: 10, decoration: BoxDecoration(color: _kindColor(c, kinds[k].$1), borderRadius: BorderRadius.circular(3))),
              const SizedBox(width: 8),
              Expanded(child: Text(_kindLabel(kinds[k].$1), style: PPText.text(14, color: c.ink2))),
              Text(money(kinds[k].$2), style: PPText.number(14, color: c.ink)),
            ]),
          ),
      ],

      // ---------------------------------------------- line by line
      Padding(
        padding: const EdgeInsets.fromLTRB(2, 26, 2, 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Expanded(child: Text('Line by line', style: PPText.h3.copyWith(color: c.ink))),
          Text('${charges.length} ${charges.length == 1 ? 'item' : 'items'}', style: PPText.xs.copyWith(color: c.muted)),
        ]),
      ),
      for (var k = 0; k < r.items.length; k++) ...[
        if (k > 0) const SizedBox(height: 10),
        _ItemCard(item: r.items[k], money: money),
      ],

      if (r.unreadable.isNotEmpty) ...[
        const SizedBox(height: 10),
        PPCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Prices we could not match to a name', style: PPText.h4.copyWith(color: c.ink)),
            const SizedBox(height: 4),
            for (final u in r.unreadable) Text('• $u', style: PPText.sm.copyWith(color: c.ink2)),
            const SizedBox(height: 4),
            Text('Check these on the paper bill.', style: PPText.xs.copyWith(color: c.muted)),
          ]),
        ),
      ],

      const SizedBox(height: 20),
      Text('This explains what each line usually means. It is not advice about your pet. If something looks wrong, ask the clinic.',
          style: PPText.xs.copyWith(color: c.muted), textAlign: TextAlign.center),
      const SizedBox(height: 16),
      PPButton(identical(_savedFor, r) ? 'Saved to Money' : 'Save to Money', icon: identical(_savedFor, r) ? PPIcons.check : PPIcons.download, onTap: () => _save(r)),
      const SizedBox(height: 10),
      PPButton('Explain another bill', kind: PPButtonKind.outline, onTap: () => setState(() => _result = null)),
    ];
  }

  Widget _rich(String strong, String rest, Color color) => Text.rich(TextSpan(children: [
        TextSpan(text: strong, style: PPText.text(12.5, weight: 700, height: 18.1, color: color)),
        TextSpan(text: rest, style: PPText.text(12.5, height: 18.1, color: color)),
      ]));
}

/// Lines that appear twice with the same name and price (possible double charges).
List<String> _sameLines(List<BillItem> charges) {
  final seen = <String, int>{};
  for (final i in charges) {
    final k = '${i.name.toLowerCase().trim()}|${i.amount.toStringAsFixed(2)}';
    seen[k] = (seen[k] ?? 0) + 1;
  }
  return <String>{for (final i in charges) if ((seen['${i.name.toLowerCase().trim()}|${i.amount.toStringAsFixed(2)}'] ?? 0) > 1) i.name}.toList();
}

/// "14/11/2026" → "Nov 14, 2026" when the day can only be the first number (or the second); otherwise as printed.
String _niceDate(String raw) {
  final m = RegExp(r'^(\d{1,2})[./-](\d{1,2})[./-](\d{2,4})$').firstMatch(raw.trim());
  if (m == null) return raw;
  final a = int.parse(m.group(1)!), b = int.parse(m.group(2)!);
  var y = int.parse(m.group(3)!);
  if (y < 100) y += 2000;
  final (day, month) = a > 12 && b <= 12 ? (a, b) : (b > 12 && a <= 12 ? (b, a) : (0, 0));
  if (day == 0 || month < 1 || day > 31) return raw;
  return Fmt.date(DateTime(y, month, day), withYear: true);
}

String _kindLabel(BillKind k) => k == BillKind.consult ? 'Check-up & visit' : k.label;

Color _kindColor(PPColors c, BillKind k) => switch (k) {
      BillKind.test => c.ink,
      BillKind.stay => c.clay,
      BillKind.consult => c.sky,
      BillKind.medicine => c.amber,
      BillKind.treatment => c.sage,
      BillKind.vaccine => c.moss,
      BillKind.food => PPColors.yolk,
      BillKind.grooming => c.sos,
      BillKind.supply => c.line2,
      _ => c.muted,
    };

/// What to ask about a line, when there is a useful question (shown as "Ask: …").
String? _askFor(BillItem i) {
  if (!i.sure) return i.kind == BillKind.medicine ? 'What is “${i.name}” for, and how do I give it?' : 'What was “${i.name}” for?';
  return switch (i.kind) {
    BillKind.test => 'What did the results show? Do we need to recheck anything?',
    BillKind.medicine => 'How and when do I give it, and for how long?',
    BillKind.treatment => 'What was this for, and does it need doing again?',
    BillKind.stay => 'What was done while my pet stayed in?',
    BillKind.vaccine => 'When is the next one due?',
    _ => null,
  };
}

/// The illustrated receipt on yolk, with the "Radiographs = X-rays" bubble (design 28).
class _BillHero extends StatelessWidget {
  const _BillHero();
  @override
  Widget build(BuildContext context) {
    TextStyle fig(double s, {double w = 500, Color color = const Color(0xFF5C544B)}) => PPText.text(s, weight: w, height: s * 1.2, color: color);
    TextStyle dis(double s) => PPText.display(s, height: s * 1.2, color: PPColors.onYolk);
    Widget at(double x, double baseline, double size, Widget child) => Positioned(left: x, top: baseline - size * 1.0, child: child);
    return ExcludeSemantics(
      child: SizedBox(
        height: 250,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(child: Container(decoration: BoxDecoration(color: PPColors.yolk, borderRadius: BorderRadius.circular(28)))),
          Positioned(
            top: 18,
            left: 0,
            right: 0,
            child: Center(
              child: Transform.rotate(
                angle: -4 * 3.14159 / 180,
                child: SizedBox(
                  width: 190,
                  height: 220,
                  child: FittedBox(
                    child: SizedBox(
                      width: 200,
                      height: 220,
                      child: Stack(clipBehavior: Clip.none, children: [
                        const Positioned.fill(child: CustomPaint(painter: _PaperPainter())),
                        at(30, 34, 13, Text('Riverside Animal Clinic', style: dis(13))),
                        for (final (y, t, v) in const [(62.0, 'Consultation – standard', '45.00'), (82.0, 'CBC + chem panel', '86.00'), (122.0, 'Hospitalisation 4h', '55.00'), (142.0, 'Cerenia inj. 1ml', '28.00')]) ...[
                          at(30, y, 9.5, Text(t, style: fig(9.5))),
                          at(150, y, 9.5, Text(v, style: fig(9.5))),
                        ],
                        Positioned(left: 22, top: 91, child: Container(width: 156, height: 20, decoration: BoxDecoration(color: PPColors.onYolk, borderRadius: BorderRadius.circular(6)))),
                        at(30, 105, 9.5, Text('Radiographs 2 views', style: fig(9.5, w: 700, color: PPColors.yolk))),
                        at(146, 105, 9.5, Text('120.00', style: fig(9.5, w: 700, color: PPColors.yolk))),
                        Positioned(left: 30, top: 162, child: Container(width: 140, height: 1, color: PPColors.onYolk.withValues(alpha: .15))),
                        at(30, 180, 12, Text('Total', style: dis(12))),
                        at(132, 180, 12, Text(r'$445.08', style: dis(12))),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            right: 14,
            top: 120,
            child: Container(
              constraints: const BoxConstraints(maxWidth: 152), // CSS max-width 130 + padding
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: const BoxDecoration(
                color: PPColors.onYolk,
                borderRadius: BorderRadius.only(topLeft: Radius.circular(14), topRight: Radius.circular(14), bottomRight: Radius.circular(4), bottomLeft: Radius.circular(14)),
              ),
              child: Text('“Radiographs” = X-rays. Two pictures, two angles.', style: PPText.text(12, weight: 600, height: 15.6, color: const Color(0xFFFBF8F3))),
            ),
          ),
        ]),
      ),
    );
  }
}

class _PaperPainter extends CustomPainter {
  const _PaperPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final p = Path()
      ..moveTo(14, 6)
      ..lineTo(186, 6)
      ..lineTo(186, 202);
    var x = 186.0;
    for (var k = 0; k < 10; k++) {
      x -= 14.3;
      p.lineTo(x, k.isEven ? 194 : 202);
    }
    p
      ..lineTo(14, 194)
      ..close();
    canvas.drawPath(
        p.shift(const Offset(0, 18)),
        Paint()
          ..color = const Color(0x403C2800)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10));
    canvas.drawPath(p, Paint()..color = const Color(0xFFFBF8F3));
  }

  @override
  bool shouldRepaint(_PaperPainter old) => false;
}

class _Reading extends StatelessWidget {
  const _Reading();
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return PPCard(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
      child: Column(children: [
        SizedBox(width: 36, height: 36, child: CircularProgressIndicator(strokeWidth: 3, color: c.ink)),
        const SizedBox(height: 16),
        Text('Reading your bill…', style: PPText.h3.copyWith(color: c.ink)),
        const SizedBox(height: 4),
        Text('This happens on your phone.', style: PPText.xs.copyWith(color: c.muted)),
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
    final ask = _askFor(i);
    final more = [if (i.strength != null && (i.sure || i.kind != BillKind.medicine)) 'Strength or size: ${i.strength}.', ?i.extra].join(' ');
    return PPCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(i.title, style: PPText.h4.copyWith(color: c.ink))),
          const SizedBox(width: 8),
          Text(money(i.amount), style: PPText.number(16, color: i.amount < 0 ? c.moss : c.ink)),
        ]),
        if (showName) Padding(padding: const EdgeInsets.only(top: 4), child: Text('On the bill: “${i.name}”', style: PPText.xs.copyWith(color: c.muted))),
        const SizedBox(height: 8),
        Text(i.plain, style: PPText.sm.copyWith(color: c.ink2)),
        if (more.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(more, style: PPText.xs.copyWith(color: c.ink2))),
        if (!i.sure) ...[
          const SizedBox(height: 8),
          Align(alignment: Alignment.centerLeft, child: PPBadge(i.title == i.name ? 'Not sure' : 'Name not in our list', background: c.amberT, color: c.amber, icon: PPIcons.alert)),
        ],
        if (ask != null) ...[
          const SizedBox(height: 12),
          PPNotice('', kind: PPNoticeKind.plain, icon: PPIcons.chat, child: Text.rich(TextSpan(children: [
            TextSpan(text: 'Ask: ', style: PPText.text(12.5, weight: 700, height: 18.1, color: c.ink2)),
            TextSpan(text: '“$ask”', style: PPText.text(12.5, height: 18.1, color: c.ink2)),
          ]))),
        ],
      ]),
    );
  }
}
