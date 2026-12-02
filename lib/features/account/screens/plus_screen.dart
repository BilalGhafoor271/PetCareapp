import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/content.dart';
import '../../../data/repo.dart';
import '../account_local.dart';
import '../widgets/account_widgets.dart';
import 'payments_screen.dart';

/// Monthly Plus price in the user's region (US 6.99, UK 5.99, else converted and rounded like shops do).
double plusPriceFor(AppServices app) {
  final r = app.region;
  final base = app.account.plusPrice;
  if (r.code == 'US') return base;
  if (r.code == 'UK') return 5.99;
  if (r.factor == 1) return base;
  if (r.factor < 2) return math.max(.99, (base * r.factor).roundToDouble() - .01);
  return math.max(r.step, (base * r.factor / r.step).roundToDouble() * r.step);
}

/// PawPilot Plus upsell and membership (demo: local state on AccountStore, nothing is charged).
class PlusScreen extends StatelessWidget {
  const PlusScreen({super.key});

  List<List<String>> get _perks => ((AppContent.instance.raw['PLUS_PERKS'] as List?) ?? const []).map((e) => (e as List).cast<String>()).toList();

  Future<void> _join(BuildContext context) async {
    final app = context.appRead;
    final a = app.account;
    final local = AccountLocal.of(app);
    if (a.plusStatus == 'cancelled' && a.plusUntil != null && a.plusUntil!.isAfter(DateTime.now())) {
      a.set((x) => x.plusStatus = 'active');
      toastPP(context, 'Plus renews on ${Fmt.date(a.plusUntil!)}');
      return;
    }
    var card = local.defaultCard;
    card ??= await showAddCardSheet(context, local);
    if (card == null || !context.mounted) return;
    final price = plusPriceFor(app);
    a.set((x) {
      x.plusStatus = 'active';
      x.plusUntil = DateTime.now().add(const Duration(days: 30));
    });
    local.addPayment(Payment(id: newId('pay_'), title: 'PawPilot Plus · 1 month', sub: 'Monthly membership', amount: price, currency: app.currency, date: DateTime.now(), cardId: card.id));
    toastPP(context, 'Welcome to Plus!');
  }

  Future<void> _cancel(BuildContext context) async {
    final a = context.appRead.account;
    final until = a.plusUntil == null ? 'the end of this month' : Fmt.date(a.plusUntil!);
    final ok = await confirmPP(context, title: 'Cancel Plus?', message: "Your benefits stay on until $until and you won't be charged again.", confirm: 'Cancel Plus', danger: true);
    if (!ok || !context.mounted) return;
    a.set((x) => x.plusStatus = 'cancelled');
    toastPP(context, 'Plus cancelled. Benefits last until $until');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final a = app.account;
    final local = AccountLocal.of(app);
    final on = a.plus;
    final active = a.plusStatus == 'active';
    final price = Fmt.money(plusPriceFor(app), app.currency);
    return ListenableBuilder(
      listenable: local,
      builder: (context, _) {
        final card = local.defaultCard;
        return PPSubPage(
          title: 'PawPilot Plus',
          children: [
            PPEnter(
              child: Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(color: const Color(0xFF1F3A2E), borderRadius: BorderRadius.circular(28)),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      right: -30,
                      top: -40,
                      child: Container(
                        width: 150,
                        height: 150,
                        decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFFFF8A3D).withValues(alpha: .22)),
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        PPBadge('PawPilot Plus', background: const Color(0x33FF8A3D), color: const Color(0xFFFFB98A), icon: PPIcons.star),
                        const SizedBox(height: 14),
                        Text(on ? "You're a Plus member" : 'Do more for your pets', style: PPText.display(30, spacing: -.6, color: Colors.white)),
                        const SizedBox(height: 8),
                        Text(
                          on
                              ? (active
                                    ? 'Renews on ${a.plusUntil == null ? '-' : Fmt.date(a.plusUntil!)} for $price.'
                                    : 'Cancelled. Your benefits last until ${a.plusUntil == null ? '-' : Fmt.date(a.plusUntil!)}.')
                              : '$price a month. Cancel any time, no fees.',
                          style: PPText.text(16, height: 23, color: const Color(0xFFCFE0D4)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            PPEnter(
              index: 1,
              child: RowsCard(
                children: [
                  for (final (i, p) in _perks.indexed)
                    PPListRow(
                      divider: i > 0,
                      leading: Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: c.tanSoft, borderRadius: BorderRadius.circular(13)),
                        child: Text(p[0], style: const TextStyle(fontSize: 20)),
                      ),
                      title: p.length > 1 ? p[1] : '',
                      subtitle: p.length > 2 ? p[2] : null,
                    ),
                ],
              ),
            ),
            if (on && active)
              PPEnter(
                index: 2,
                child: PPCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Your membership', style: PPText.section.copyWith(color: c.ink)),
                      const SizedBox(height: 8),
                      _kv(context, 'Plan', 'Monthly'),
                      _kv(context, 'Next payment', '${a.plusUntil == null ? '-' : Fmt.date(a.plusUntil!)} · $price'),
                      _kv(context, 'Card', card?.label ?? 'No card'),
                      const SizedBox(height: 12),
                      PPButton('Cancel Plus', kind: PPButtonKind.danger, height: 50, onTap: () => _cancel(context)),
                    ],
                  ),
                ),
              )
            else
              PPEnter(
                index: 2,
                child: PPCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _kv(context, 'Price', '$price / month'),
                      _kv(context, 'Pay with', card?.label ?? 'Add a card first'),
                      const SizedBox(height: 12),
                      PPButton(on ? 'Keep Plus (turn renewal back on)' : 'Join Plus for $price a month', onTap: () => _join(context)),
                    ],
                  ),
                ),
              ),
            const FootNote('Demo: nothing is charged. You can cancel in one tap.'),
          ],
        );
      },
    );
  }

  Widget _kv(BuildContext context, String k, String v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Expanded(
          child: Text(k, style: PPText.text(15, color: context.pp.ink2)),
        ),
        Text(v, style: PPText.text(15, weight: 700, color: context.pp.ink)),
      ],
    ),
  );
}
