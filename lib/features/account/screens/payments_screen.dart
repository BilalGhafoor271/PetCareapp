import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/format.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../account_local.dart';
import '../widgets/account_widgets.dart';

const _testCards = {'4242424242424242': 'Visa', '4000056655665556': 'Visa', '5555555555554444': 'Mastercard', '378282246310005': 'Amex'};

bool _luhn(String n) {
  var s = 0;
  var alt = false;
  for (var i = n.length - 1; i >= 0; i--) {
    var d = int.parse(n[i]);
    if (alt) {
      d *= 2;
      if (d > 9) d -= 9;
    }
    s += d;
    alt = !alt;
  }
  return n.length >= 13 && s % 10 == 0;
}

/// Add a (test) card. Only brand, last 4 and expiry are kept. Returns the new card.
Future<PayCard?> showAddCardSheet(BuildContext context, AccountLocal local) {
  final num = TextEditingController();
  final exp = TextEditingController();
  final cvc = TextEditingController();
  String? error;
  return showPPSheet<PayCard>(
    context,
    title: 'Add a card',
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        final c = ctx.pp;
        void save() {
          final n = num.text.replaceAll(RegExp(r'\D'), '');
          final e = exp.text.trim();
          final m = RegExp(r'^(\d{2})/(\d{2})$').firstMatch(e);
          String? err;
          if (!_luhn(n)) {
            err = "That card number doesn't look right.";
          } else if (!_testCards.containsKey(n)) {
            err = 'This demo only takes test cards, like 4242 4242 4242 4242. Please don\'t enter a real card.';
          } else if (m == null || int.parse(m[1]!) < 1 || int.parse(m[1]!) > 12) {
            err = 'Enter the expiry as MM/YY.';
          } else if (DateTime(2000 + int.parse(m[2]!), int.parse(m[1]!) + 1, 0).isBefore(DateTime.now())) {
            err = 'This card has expired.';
          } else if (!RegExp(r'^\d{3,4}$').hasMatch(cvc.text)) {
            err = 'Enter the 3 or 4 digit security code.';
          } else if (local.cards.any((x) => x.last4 == n.substring(n.length - 4) && x.exp == e)) {
            err = 'This card is already saved.';
          }
          if (err != null) {
            set(() => error = err);
            return;
          }
          final card = local.addCard(_testCards[n]!, n.substring(n.length - 4), e);
          Navigator.pop(ctx, card);
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PPCard(
              color: c.amberSoft,
              child: Text('Demo: only test cards work, like 4242 4242 4242 4242. Nothing is charged.', style: PPText.text(14, weight: 600, color: c.amberText)),
            ),
            const SizedBox(height: 14),
            PPField(
              label: 'Card number',
              controller: num,
              hint: '1234 1234 1234 1234',
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(19), _GroupFormatter(4, ' ')],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: PPField(
                    label: 'Expiry',
                    controller: exp,
                    hint: 'MM/YY',
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4), _ExpiryFormatter()],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: PPField(
                    label: 'Security code',
                    controller: cvc,
                    hint: 'CVC',
                    obscure: true,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
                  ),
                ),
              ],
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(error!, style: PPText.text(14, weight: 700, color: c.redText)),
              ),
            const SizedBox(height: 18),
            PPButton('Save card', onTap: save),
            const SizedBox(height: 10),
            const FootNote('We keep only the card brand, the last 4 digits and the expiry date.'),
          ],
        );
      },
    ),
  );
}

class _GroupFormatter extends TextInputFormatter {
  _GroupFormatter(this.size, this.sep);
  final int size;
  final String sep;
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final d = newValue.text.replaceAll(RegExp(r'\D'), '');
    final b = StringBuffer();
    for (var i = 0; i < d.length; i++) {
      if (i > 0 && i % size == 0) b.write(sep);
      b.write(d[i]);
    }
    final t = b.toString();
    return TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: t.length),
    );
  }
}

class _ExpiryFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final d = newValue.text.replaceAll(RegExp(r'\D'), '');
    final t = d.length > 2 ? '${d.substring(0, 2)}/${d.substring(2)}' : d;
    return TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: t.length),
    );
  }
}

/// Small brand chip ("VISA", "MC", "AMEX").
class CardBrandChip extends StatelessWidget {
  const CardBrandChip(this.brand, {super.key});
  final String brand;
  @override
  Widget build(BuildContext context) {
    final (bg, label) = switch (brand) {
      'Visa' => (const Color(0xFF1A1F71), 'VISA'),
      'Mastercard' => (const Color(0xFF242424), 'MC'),
      'Amex' => (const Color(0xFF2E77BC), 'AMEX'),
      _ => (context.pp.ink2, 'CARD'),
    };
    return Container(
      width: 48,
      height: 32,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Text(label, style: PPText.text(11, weight: 900, color: Colors.white).copyWith(letterSpacing: .5)),
    );
  }
}

/// Payments: saved cards and receipts (demo, local only).
class PaymentsScreen extends StatelessWidget {
  const PaymentsScreen({super.key});

  void _receipt(BuildContext context, AccountLocal local, Payment p) {
    final no = 'PP-${p.date.millisecondsSinceEpoch.toString().substring(6)}';
    final card = local.card(p.cardId);
    final when = '${Fmt.date(p.date, withYear: true)}, ${Fmt.time(p.date)}';
    final total = Fmt.money(p.amount.abs(), p.currency);
    showPPSheet<void>(
      context,
      title: 'Receipt',
      builder: (ctx) {
        final c = ctx.pp;
        Widget kv(String k, String v, {bool strong = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  k,
                  style: PPText.text(15, weight: strong ? 800 : 500, color: strong ? c.ink : c.ink2),
                ),
              ),
              Text(
                v,
                style: strong ? PPText.number(20, color: c.ink) : PPText.text(15, weight: 700, color: c.ink),
              ),
            ],
          ),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('PawPilot', style: PPText.headline.copyWith(color: c.ink)),
                ),
                Text('No. $no', style: PPText.caption.copyWith(color: c.muted)),
              ],
            ),
            Text(when, style: PPText.caption.copyWith(color: c.muted)),
            Divider(color: c.line, height: 24),
            kv(p.title, Fmt.money(p.amount, p.currency)),
            kv(p.amount < 0 ? 'Total refunded' : 'Total paid', total, strong: true),
            kv('Card', card?.label ?? 'A removed card'),
            const SizedBox(height: 8),
            const FootNote('Demo receipt. No real payment was taken.'),
            const SizedBox(height: 14),
            PPButton(
              'Share receipt',
              kind: PPButtonKind.outline,
              icon: PPIcons.share,
              onTap: () {
                final txt = [
                  'PawPilot receipt $no',
                  when,
                  '',
                  '${p.title}: ${Fmt.money(p.amount, p.currency)}',
                  'Total: $total',
                  'Card: ${card?.label ?? '-'}',
                  '',
                  'Demo receipt. No real payment was taken.',
                ].join('\n');
                SharePlus.instance.share(ShareParams(text: txt, subject: 'PawPilot receipt $no'));
              },
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final local = AccountLocal.of(app);
    return ListenableBuilder(
      listenable: local,
      builder: (context, _) {
        final now = DateTime.now();
        final month = local.payments.where((p) => p.date.year == now.year && p.date.month == now.month && p.currency == app.currency).fold<double>(0, (s, p) => s + p.amount);
        return PPSubPage(
          title: 'Payments',
          children: [
            PPEnter(
              child: Row(
                children: [
                  Expanded(
                    child: _Stat(label: 'Paid this month', value: Fmt.money(month, app.currency)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _Stat(label: 'Receipts', value: '${local.payments.length}'),
                  ),
                ],
              ),
            ),
            PPEnter(index: 1, child: const PPSectionHeader('Cards')),
            PPEnter(
              index: 2,
              child: RowsCard(
                children: [
                  if (local.cards.isEmpty) const PPEmpty('No cards yet.'),
                  for (final (i, card) in local.cards.indexed)
                    PPListRow(
                      divider: i > 0,
                      leading: CardBrandChip(card.brand),
                      title: card.label,
                      subtitle: 'Expires ${card.exp}${card.isDefault ? ' · Default' : ''}',
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!card.isDefault)
                            PPPillButton(
                              'Make default',
                              height: 32,
                              onTap: () {
                                local.makeDefault(card.id);
                                toastPP(context, 'Default card updated');
                              },
                            ),
                          PPIconButton(
                            PPIcons.close,
                            label: 'Remove ${card.label}',
                            background: Colors.transparent,
                            color: c.muted,
                            iconSize: 16,
                            onTap: () async {
                              final ok = await confirmPP(context, title: 'Remove ${card.label}?', confirm: 'Remove', danger: true);
                              if (ok) local.removeCard(card.id);
                            },
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 6),
                  PPButton('Add a card', kind: PPButtonKind.secondary, icon: PPIcons.plus, height: 48, onTap: () => showAddCardSheet(context, local)),
                  const SizedBox(height: 12),
                ],
              ),
            ),
            PPEnter(index: 3, child: const PPSectionHeader('Receipts')),
            PPEnter(
              index: 4,
              child: RowsCard(
                children: [
                  if (local.payments.isEmpty) const PPEmpty('No payments yet.'),
                  for (final (i, p) in local.payments.indexed)
                    PPListRow(
                      divider: i > 0,
                      leading: PPIconBox(PPIcons.receipt, background: c.tanSoft, color: c.tanText, size: 36, radius: 11, iconSize: 18),
                      title: p.title,
                      subtitle: '${Fmt.date(p.date, withYear: p.date.year != now.year)} · ${p.sub}',
                      trailing: Text(Fmt.money(p.amount, p.currency), style: PPText.number(16, color: p.amount < 0 ? c.leaf : c.ink)),
                      onTap: () => _receipt(context, local, p),
                    ),
                ],
              ),
            ),
            const FootNote('Demo: payments are simulated. No money moves.'),
          ],
        );
      },
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => PPCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: PPText.caption.copyWith(color: context.pp.muted)),
        const SizedBox(height: 4),
        Text(value, style: PPText.number(24, color: context.pp.ink)),
      ],
    ),
  );
}
