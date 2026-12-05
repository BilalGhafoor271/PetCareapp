import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/repo.dart';
import '../money_store.dart';
import '../widgets/money_widgets.dart';

/// Add or edit an expense. Route args: String? expenseId (null = add, 'new:' + category = add in that category).
class ExpenseScreen extends StatefulWidget {
  const ExpenseScreen({super.key});
  @override
  State<ExpenseScreen> createState() => _ExpenseScreenState();
}

class _ExpenseScreenState extends State<ExpenseScreen> {
  final _label = TextEditingController();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  String _cat = 'food';
  String? _petId;
  DateTime _date = DateTime.now();
  String? _receipt;
  Expense? _editing;
  bool _ready = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    final app = context.appRead;
    final arg = ModalRoute.of(context)?.settings.arguments as String?;
    final id = arg != null && arg.startsWith('new:') ? null : arg;
    if (arg != null && arg.startsWith('new:')) _cat = arg.substring(4);
    _editing = app.money.expense(id);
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
      _petId = app.pets.active?.id;
    }
  }

  @override
  void dispose() {
    _label.dispose();
    _amount.dispose();
    _note.dispose();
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
          PPButton('Choose from photos', kind: PPButtonKind.secondary, icon: PPIcons.photo, onTap: () => Navigator.pop(ctx, ImageSource.gallery)),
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
    final petId = _petId ?? app.pets.active?.id;
    if (petId == null) {
      toastPP(context, 'Add a pet first');
      return;
    }
    final label = _label.text.trim().isEmpty ? expCatLabel(_cat) : _label.text.trim();
    final e = _editing ?? Expense(id: newId('e'), petId: petId, label: label, amount: amount, category: _cat, date: _date);
    e
      ..petId = petId
      ..label = label
      ..amount = amount
      ..category = _cat
      ..date = _date
      ..note = _note.text.trim()
      ..receiptPath = _receipt;
    app.money.saveExpense(e);
    toastPP(context, _editing == null ? 'Expense added' : 'Saved');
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
    final cats = expCats();
    return PPSubPage(
      title: _editing == null ? 'Add expense' : 'Edit expense',
      bottom: PPButton(_editing == null ? 'Add expense' : 'Save', onTap: _save),
      children: [
        PPField(
          label: 'Amount',
          controller: _amount,
          hint: '0.00',
          suffix: app.currency,
          autofocus: _editing == null,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        PPField(label: 'What was it?', controller: _label, hint: 'Salmon kibble 12 kg', textInputAction: TextInputAction.next),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Category', style: PPText.label.copyWith(color: c.ink)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final k in cats.keys) PPChip(cats[k]!, expand: false, selected: _cat == k, onTap: () => setState(() => _cat = k)),
          ]),
        ]),
        if (pets.length > 1)
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('For', style: PPText.label.copyWith(color: c.ink)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final p in pets) PPChip(p.name, expand: false, selected: _petId == p.id, onTap: () => setState(() => _petId = p.id)),
            ]),
          ]),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Date', style: PPText.label.copyWith(color: c.ink)),
          const SizedBox(height: 8),
          PPCard(
            radius: 16,
            onTap: _pickDate,
            semanticLabel: 'Date ${Fmt.date(_date, withYear: true)}',
            child: Row(children: [
              PPIcon(PPIcons.calendar, color: c.ink2, size: 20),
              const SizedBox(width: 10),
              Expanded(child: Text(Fmt.dayLabel(_date), style: PPText.text(17, weight: 600, color: c.ink))),
              PPIcon(PPIcons.chev, color: c.muted, size: 18),
            ]),
          ),
        ]),
        PPField(label: 'Note (optional)', controller: _note, hint: 'Anything to remember', maxLines: 2),
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Receipt (optional)', style: PPText.label.copyWith(color: c.ink)),
          const SizedBox(height: 8),
          if (_receipt != null) ...[
            LocalPhoto(_receipt!),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: PPButton('Change', kind: PPButtonKind.secondary, height: 46, onTap: _pickReceipt)),
              const SizedBox(width: 8),
              Expanded(child: PPButton('Remove', kind: PPButtonKind.danger, height: 46, onTap: () => setState(() => _receipt = null))),
            ]),
          ] else
            PPButton('Add receipt photo', kind: PPButtonKind.outline, icon: PPIcons.camera, height: 50, onTap: _pickReceipt),
        ]),
        if (_editing != null) PPButton('Delete expense', kind: PPButtonKind.danger, icon: PPIcons.trash, onTap: _delete),
      ],
    );
  }
}
