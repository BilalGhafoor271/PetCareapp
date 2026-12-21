import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/widgets.dart';
import '../../../data/content.dart';

/// Terms of use or privacy notice (design 62, 63) from content.json LEGAL. Arguments: 'terms' | 'privacy'.
class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key});

  static const updated = 'Last updated Nov 30, 2026';

  /// Older lines are rewritten to the current copy.
  static String _localise(String line) {
    if (line.contains('AI provider') || line.contains('Ollama')) {
      return "Ask Petlee and symptom checks send your question and your pet's record (profile, health logs, check-ins, past checks) to our AI service (Z.ai GLM 5.3 Flash, with DeepSeek as a backup, through OpenRouter) to answer. They are not used to train AI. Photos are not sent.";
    }
    if (line.startsWith('We keep your email') && !line.contains('on this phone')) return 'We keep your email, pets, health logs, bills, chats, reminders and settings — on this phone only.';
    if (line.contains('browser') || line == 'Everything is saved only on this phone.') return 'Nothing is sold or shared. There is nothing on a server to sell.';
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
      gap: 0,
      children: [
        Text(title, style: PPText.d2.copyWith(color: c.ink)),
        const SizedBox(height: 8),
        Text(updated, style: PPText.xs.copyWith(color: c.muted)),
        const SizedBox(height: 16),
        for (final (i, l) in lines.indexed)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 24,
                height: 24,
                margin: const EdgeInsets.only(top: 0),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: c.soft, borderRadius: BorderRadius.circular(8)),
                child: Text('${i + 1}', style: PPText.text(12, weight: 700, color: c.ink)),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(l, style: PPText.text(15, height: 22.5, color: c.ink))),
            ]),
          ),
        const SizedBox(height: 20),
        Text('Petlee gives general guidance. It does not diagnose.', style: PPText.xs.copyWith(color: c.muted), textAlign: TextAlign.center),
      ],
    );
  }
}
