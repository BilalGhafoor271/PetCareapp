import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/widgets.dart';
import '../../../data/content.dart';
import '../widgets/account_widgets.dart';

/// Terms of use or privacy notice from content.json LEGAL. Arguments: 'terms' | 'privacy'.
class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key});

  /// The app is fully on-device, so lines written for the old web app are rewritten.
  static String _localise(String line) {
    if (line.contains('AI provider') || line.contains('Ollama')) return 'PawPilot AI runs fully on your phone. Your questions and photos are never sent anywhere.';
    if (line.contains('browser')) return 'Everything is saved only on this phone.';
    return line;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final arg = ModalRoute.of(context)?.settings.arguments;
    final key = arg == 'privacy' ? 'privacy' : 'terms';
    final legal = (AppContent.instance.raw['LEGAL'] as Map?)?[key] as List?;
    final title = legal?.first as String? ?? (key == 'privacy' ? 'Privacy notice' : 'Terms of use');
    final lines = ((legal?.length ?? 0) > 1 ? (legal![1] as List).cast<String>() : const <String>[]).map(_localise).toList();
    return PPSubPage(
      title: title,
      children: [
        PPEnter(
          child: Text(title, style: PPText.screenTitle.copyWith(color: c.ink)),
        ),
        PPEnter(
          index: 1,
          child: PPCard(
            child: Column(
              children: [
                for (final (i, l) in lines.indexed)
                  Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 0 : 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 26,
                          height: 26,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: c.soft, shape: BoxShape.circle),
                          child: Text('${i + 1}', style: PPText.number(13, color: c.ink)),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(l, style: PPText.body.copyWith(color: c.ink)),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        const FootNote('PawPilot gives general guidance. It does not diagnose.'),
      ],
    );
  }
}
