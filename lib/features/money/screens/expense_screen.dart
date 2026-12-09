import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/avatar/pet_avatar.dart';
import '../../../core/avatar/sample_photos.dart';
import '../../../core/format.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/repo.dart';
import '../money_store.dart';
import '../widgets/money_widgets.dart';

/// Add or edit an expense (design 24 "Edit expense" / 25 "Add expense").
/// Route args: String? expenseId (null = add, 'new:' + category = add in that category).
class ExpenseScreen extends StatefulWidget {
  const ExpenseScreen({super.key});
  @override
  State<ExpenseScreen> createState() => _ExpenseScreenState();
}

/// "For" value meaning every pet (the design's "Both" chip): the amount is split between them.
const _allPets = '*';

class _ExpenseScreenState extends State<ExpenseScreen> {
  final _label = TextEditingController();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  final _amountFocus = FocusNode();
  String? _cat;
  String? _petId;
  DateTime _date = DateTime.now();
  String? _receipt;
  Expense? _editing;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _amountFocus.addListener(() => setState(() {}));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    final app = context.appRead;
    final arg = ModalRoute.of(context)?.settings.arguments as String?;
    final isNew = arg != null && arg.startsWith('new:');
    if (isNew) _cat = arg.substring(4);
    _editing = app.money.expense(isNew ? null : arg);
    final e = _editing;
    if (e != null) {
      _label.text = e.label;
      _amount.text = amountText(e.amount);
      _note.text = e.note;
      _cat = e.category;
      _petId = e.petId;
      _date = e.date;
      _receipt = e.receiptPath;
    } else {
      final pets = app.pets.pets;
      _petId = pets.length == 1 ? pets.first.id : null;
    }
  }

  @override
  void dispose() {
    _label.dispose();
    _amount.dispose();
    _note.dispose();
    _amountFocus.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2015), lastDate: DateTime.now().add(const Duration(days: 365)));
    if (d != null) setState(() => _date = d);
  }

  Future<void> _pickReceipt() async {
    final src = await showPPSheet<ImageSource>(context, title: 'Receipt photo', builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PPButton('Take a photo', kind: PPButtonKind.secondary, icon: PPIcons.camera, onTap: () => Navigator.pop(ctx, ImageSource.camera)),
          const SizedBox(height: 8),
          PPButton('Choose from photos', kind: PPButtonKind.secondary, icon: PPIcons.image, onTap: () => Navigator.pop(ctx, ImageSource.gallery)),
        ]));
    if (src == null) return;
    try {
      final f = await ImagePicker().pickImage(source: src, maxWidth: 1600, imageQuality: 80);
      if (f != null && mounted) setState(() => _receipt = f.path);
    } catch (_) {
      if (mounted) toastPP(context, "Couldn't open photos");
    }
  }

  void _save() {
    final app = context.appRead;
    final amount = parseAmount(_amount.text);
    if (amount == null || amount <= 0) {
      toastPP(context, 'Enter an amount');
      return;
    }
    final pets = app.pets.pets;
    if (pets.isEmpty) {
      toastPP(context, 'Add a pet first');
      return;
    }
    if (_cat == null) {
      toastPP(context, 'Choose a category');
      return;
    }
    if (_petId == null) {
      toastPP(context, 'Choose who it was for');
      return;
    }
    final cat = _cat!;
    final label = _label.text.trim().isEmpty ? expCatLabel(cat) : _label.text.trim();
    final note = _note.text.trim();

    if (_petId == _allPets && _editing == null) {
      // "Both": one expense per pet, the amount split evenly (the last one takes the rounding).
      final each = (amount / pets.length * 100).floorToDouble() / 100;
      for (var k = 0; k < pets.length; k++) {
        final part = k == pets.length - 1 ? ((amount - each * (pets.length - 1)) * 100).roundToDouble() / 100 : each;
        app.money.saveExpense(Expense(id: newId('e'), petId: pets[k].id, label: label, amount: part, category: cat, date: _date, note: note, receiptPath: _receipt));
      }
      toastPP(context, 'Expense added, split between ${pets.length} pets');
      Navigator.pop(context);
      return;
    }

    final petId = _petId == _allPets ? (_editing?.petId ?? pets.first.id) : _petId!;
    final e = _editing ?? Expense(id: newId('e'), petId: petId, label: label, amount: amount, category: cat, date: _date);
    e
      ..petId = petId
      ..label = label
      ..amount = amount
      ..category = cat
      ..date = _date
      ..note = note
      ..receiptPath = _receipt;
    app.money.saveExpense(e);
    toastPP(context, _editing == null ? 'Expense added' : 'Expense saved');
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    final ok = await confirmPP(context, title: 'Delete this expense?', confirm: 'Delete', danger: true);
    if (!ok || !mounted) return;
    context.appRead.money.deleteExpense(_editing!.id);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final c = context.pp;
    final pets = app.pets.pets;
    final cats = orderedCats();
    final isNew = _editing == null;
    final today = DateUtils.isSameDay(_date, DateTime.now());

    return PPSubPage(
      title: isNew ? 'Add expense' : 'Edit expense',
      gap: 0,
      bottom: PPButton(isNew ? 'Add expense' : 'Save', onTap: _save),
      children: [
        // ------------------------------------------------ big amount
        const SizedBox(height: 8),
        _AmountInput(controller: _amount, focus: _amountFocus, currency: app.currency, autofocus: isNew && _cat != null, onChanged: () => setState(() {})),
        const SizedBox(height: 8),
        Center(child: PPBadge.plain(context, app.currency)),

        const SizedBox(height: 18),
        PPField(label: 'What was it?', controller: _label, hint: 'e.g. Salmon kibble 12 kg', textInputAction: TextInputAction.next),

        _Lbl('Category'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final k in cats) PPChip(expCatLabel(k), expand: false, selected: _cat == k, onTap: () => setState(() => _cat = k)),
        ]),

        if (pets.length > 1) ...[
          _Lbl('For'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final p in pets)
              _PetChip(
                label: p.name,
                selected: _petId == p.id,
                onTap: () => setState(() => _petId = p.id),
                avatar: PetAvatar(spec: p.avatar, photo: p.photoPath, size: 30, background: petTint(p.species, name: p.name, chosen: p.photoBg), animate: false, label: p.name),
              ),
            if (isNew) _PetChip(label: pets.length == 2 ? 'Both' : 'All pets', selected: _petId == _allPets, onTap: () => setState(() => _petId = _allPets)),
          ]),
        ],

        const SizedBox(height: 16),
        PPGroup(children: [
          PPListRow(
            leading: SizedBox(width: 30, child: Align(alignment: Alignment.centerLeft, child: PPIcon(PPIcons.cal, size: 24, color: c.ink))),
            title: 'Date',
            subtitle: isNew && today ? 'Today' : '${Fmt.weekday(_date)}, ${Fmt.date(_date, withYear: true)}',
            chevron: true,
            onTap: _pickDate,
          ),
        ]),

        const SizedBox(height: 18),
        PPField(label: 'Note', optional: 'Optional', controller: _note, hint: 'Anything to remember', maxLines: 3),

        _Lbl('Receipt', optional: 'Optional'),
        if (_receipt != null)
          PPCard(
            padding: const EdgeInsets.all(10),
            onTap: _pickReceipt,
            semanticLabel: 'Change receipt photo',
            child: Row(children: [
              LocalPhoto(_receipt!, width: 52, height: 64, radius: 10),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_receipt!.split('/').last, style: PPText.h4.copyWith(color: c.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 4),
                  Text('Photo of the receipt · tap to change', style: PPText.xs.copyWith(color: c.muted)),
                ]),
              ),
              PPIconButton(PPIcons.x, label: 'Remove receipt', border: false, background: Colors.transparent, color: c.ink, iconSize: 18, onTap: () => setState(() => _receipt = null)),
            ]),
          )
        else
          PPTap(
            onTap: _pickReceipt,
            semanticLabel: 'Add a photo of the receipt',
            child: DashedBox(
              child: Center(
                child: Column(children: [
                  PPIcon(PPIcons.camera, size: 22, color: c.muted),
                  const SizedBox(height: 6),
                  Text('Add a photo of the receipt', style: PPText.xs.copyWith(color: c.muted)),
                ]),
              ),
            ),
          ),

        if (!isNew) ...[
          const SizedBox(height: 16),
          PPButton('Delete expense', kind: PPButtonKind.danger, icon: PPIcons.trash, height: 44, onTap: _delete),
        ],
      ],
    );
  }
}

/// Field label (design `.lbl`: 18 above, 8 below, optional note on the right).
class _Lbl extends StatelessWidget {
  const _Lbl(this.text, {this.optional});
  final String text;
  final String? optional;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 18, 2, 8),
      child: Row(children: [
        Expanded(child: Text(text, style: PPText.label.copyWith(color: c.ink2))),
        if (optional != null) Text(optional!, style: PPText.text(13, color: c.muted)),
      ]),
    );
  }
}

/// Chip with an optional pet photo on the left (design: `.chip` with `av(k,30)`).
class _PetChip extends StatelessWidget {
  const _PetChip({required this.label, required this.selected, required this.onTap, this.avatar});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget? avatar;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return PPTap(
      onTap: onTap,
      selected: selected,
      semanticLabel: label,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        height: 38,
        padding: EdgeInsets.fromLTRB(avatar == null ? 15 : 4, 0, 15, 0),
        decoration: BoxDecoration(color: selected ? c.btn : c.surface, borderRadius: BorderRadius.circular(999), border: Border.all(color: selected ? Colors.transparent : c.line)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (avatar != null) ...[avatar!, const SizedBox(width: 6)],
          Text(label, style: PPText.text(13.5, weight: 600, color: selected ? c.btnFg : c.ink)),
        ]),
      ),
    );
  }
}

/// The big centred amount ("$58.00", cents dimmed). A hidden text field takes the typing.
class _AmountInput extends StatelessWidget {
  const _AmountInput({required this.controller, required this.focus, required this.currency, required this.autofocus, required this.onChanged});
  final TextEditingController controller;
  final FocusNode focus;
  final String currency;
  final bool autofocus;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final sym = Fmt.currencySymbol(currency);
    final raw = controller.text.replaceAll(RegExp(r'[^0-9.]'), '');
    final dot = raw.indexOf('.');
    final whole = dot < 0 ? raw : raw.substring(0, dot);
    final typedCents = dot < 0 ? null : raw.substring(dot + 1);
    final big = PPText.number(60, color: c.ink).copyWith(height: 1.05);
    final dim = big.copyWith(color: c.muted);
    final grouped = whole.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
    final caret = focus.hasFocus ? Container(width: 3, height: 48, margin: const EdgeInsets.only(right: 2), color: c.ink) : null;

    final InlineSpan amount = raw.isEmpty
        ? TextSpan(text: '${sym}0.00', style: dim)
        : TextSpan(children: [
            TextSpan(text: '$sym$grouped', style: big),
            if (typedCents == null)
              TextSpan(text: '.00', style: dim)
            else ...[
              TextSpan(text: '.$typedCents', style: big),
              if (typedCents.length < 2) TextSpan(text: '0' * (2 - typedCents.length), style: dim),
            ],
          ]);

    return Column(children: [
      Text('Amount', style: PPText.xs.copyWith(color: c.muted)),
      const SizedBox(height: 6),
      Stack(alignment: Alignment.center, children: [
        GestureDetector(
          onTap: focus.requestFocus,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (caret != null && raw.isEmpty) caret,
              Text.rich(amount, maxLines: 1),
              if (caret != null && raw.isNotEmpty) Padding(padding: const EdgeInsets.only(left: 2), child: caret),
            ]),
          ),
        ),
        // the real input: invisible, on top, so a tap opens the number keyboard
        Positioned.fill(
          child: Opacity(
            opacity: 0,
            child: TextField(
              controller: controller,
              focusNode: focus,
              autofocus: autofocus,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              showCursor: false,
              enableInteractiveSelection: false,
              onChanged: (_) => onChanged(),
              decoration: const InputDecoration(border: InputBorder.none, isCollapsed: true),
              style: const TextStyle(fontSize: 40),
            ),
          ),
        ),
      ]),
    ]);
  }
}
