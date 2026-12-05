import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../ai_store.dart';
import '../widgets/ai_widgets.dart';

/// Saved past checks for the active pet. Tap to reopen; long-press to delete.
class AiHistoryScreen extends StatelessWidget {
  const AiHistoryScreen({super.key});

  void _open(BuildContext context, AiCheck c) {
    if (c.kind == 'food') {
      Navigator.pushNamed(context, Routes.food);
    } else if (context.appRead.ai.savedResult(c.id) != null) {
      Navigator.pushNamed(context, Routes.triage, arguments: c.id);
    } else {
      toastPP(context, 'Details for this check were not saved.');
    }
  }

  Future<void> _delete(BuildContext context, AiCheck c) async {
    final ok = await confirmPP(context, title: 'Delete this check?', message: c.title, confirm: 'Delete', danger: true);
    if (ok && context.mounted) context.appRead.ai.removeCheck(c.id);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final c = context.pp;
    final pet = app.pets.active;
    final list = pet == null ? <AiCheck>[] : app.ai.history(pet.id);
    return PPSubPage(
      title: 'Past checks',
      subtitle: pet == null ? null : 'About ${pet.name}',
      bottom: PPButton('New symptom check', onTap: () => Navigator.pushNamed(context, Routes.symptomCheck)),
      children: [
        if (list.isEmpty)
          const PPCard(child: PPEmpty('No checks yet. Start a symptom check or ask the AI.'))
        else
          PPCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(children: [
              for (final (i, x) in list.indexed)
                GestureDetector(
                  onLongPress: () => _delete(context, x),
                  child: PPListRow(
                    divider: i > 0,
                    leading: UrgencyDot(x.urgency),
                    title: x.title,
                    subtitle: '${x.kindLabel} · ${x.kind == 'symptom' ? urgencyLabel(x.urgency) : x.summary} · ${Fmt.dayLabel(x.date)}',
                    chevron: true,
                    onTap: () => _open(context, x),
                  ),
                ),
            ]),
          ),
        if (list.isNotEmpty) Text('Long-press a check to delete it.', textAlign: TextAlign.center, style: PPText.caption.copyWith(color: c.muted)),
        const AiDisclaimer(text: 'Saved on your phone only.'),
      ],
    );
  }
}
