import 'package:material_ui/material_ui.dart';

import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../ai_store.dart';
import '../widgets/ai_widgets.dart';

/// Past checks for the active pet (design 55). Tap to reopen; long-press to delete.
class AiHistoryScreen extends StatelessWidget {
  const AiHistoryScreen({super.key});

  Future<void> _delete(BuildContext context, AiCheck c) async {
    final ok = await confirmPP(context, title: 'Delete this check?', message: c.title, confirm: 'Delete', danger: true);
    if (ok && context.mounted) context.appRead.ai.removeCheck(c.id);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final pet = app.pets.active;
    final list = pet == null ? <AiCheck>[] : app.ai.history(pet.id);
    return PPSubPage(
      title: 'Past checks',
      subtitle: pet == null ? null : 'About ${pet.name}',
      bottom: PPButton('New symptom check', icon: PPIcons.plus, onTap: () => Navigator.pushNamed(context, Routes.symptomCheck)),
      children: [
        if (list.isEmpty)
          const PPCard(child: PPEmpty('No checks yet. Start a symptom check or ask Petlee AI.'))
        else
          PPGroup(inset: 14, children: [
            for (final x in list)
              GestureDetector(
                onLongPress: () => _delete(context, x),
                child: checkRow(context, x, onTap: () => openCheck(context, x, foodRoute: Routes.food, triageRoute: Routes.triage)),
              ),
          ]),
        AiDisclaimer(text: list.isEmpty ? 'Saved on your phone only.' : 'Long-press a check to delete it. Saved on your phone only.'),
      ],
    );
  }
}
