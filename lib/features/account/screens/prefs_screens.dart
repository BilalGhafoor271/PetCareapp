import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/format.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../account_local.dart';
import '../cross.dart';
import '../widgets/account_widgets.dart';
import 'settings_screen.dart';

// ---------------------------------------------------------------- notifications
class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  Future<void> _pickTime(BuildContext context) async {
    final a = context.appRead.account;
    final p = a.checkInTime.split(':');
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: int.tryParse(p.first) ?? 19, minute: p.length > 1 ? int.tryParse(p[1]) ?? 0 : 0),
      helpText: 'Daily check-in time',
    );
    if (t != null) a.set((x) => x.checkInTime = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final a = context.app.account;
    final p = a.checkInTime.split(':');
    final time = Fmt.time(DateTime(2000, 1, 1, int.tryParse(p.first) ?? 19, p.length > 1 ? int.tryParse(p[1]) ?? 0 : 0));
    return PPSubPage(
      title: 'Reminders and notifications',
      gap: 12,
      children: [
        PPEnter(
          child: Text('Choose what PawPilot reminds you about.', style: PPText.body.copyWith(color: c.ink2)),
        ),
        PPEnter(
          index: 1,
          child: PPSwitchRow(label: 'Medicines and vaccines', subtitle: 'On the day they are due', value: a.notifyReminders, onChanged: (v) => a.set((x) => x.notifyReminders = v)),
        ),
        PPEnter(
          index: 2,
          child: PPSwitchRow(label: 'Daily check-in', subtitle: 'A 30-second health check every day', value: a.notifyDailyCheckIn, onChanged: (v) => a.set((x) => x.notifyDailyCheckIn = v)),
        ),
        if (a.notifyDailyCheckIn)
          PPEnter(
            index: 3,
            child: RowsCard(
              children: [
                PPListRow(
                  divider: false,
                  title: 'Check-in time',
                  subtitle: 'We nudge you at this time',
                  trailing: PPPillButton(time, icon: PPIcons.clock, onTap: () => _pickTime(context)),
                ),
              ],
            ),
          ),
        PPEnter(
          index: 4,
          child: PPSwitchRow(label: 'Community', subtitle: 'Lost pets nearby and replies to you', value: a.notifyCommunity, onChanged: (v) => a.set((x) => x.notifyCommunity = v)),
        ),
        const SizedBox(height: 4),
        const FootNote('Reminders are made on this phone. Nothing is sent to a server.'),
      ],
    );
  }
}

// ---------------------------------------------------------------- AI (on-device only)
class AiSettingsScreen extends StatelessWidget {
  const AiSettingsScreen({super.key});

  Future<void> _clear(BuildContext context) async {
    final ok = await confirmPP(context, title: 'Clear AI history?', message: 'Past symptom checks and what the AI remembered are removed from this phone.', confirm: 'Clear history', danger: true);
    if (!ok || !context.mounted) return;
    await context.appRead.clearAiHistory();
    if (context.mounted) toastPP(context, 'AI history cleared');
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app.account;
    return PPSubPage(
      title: 'PawPilot AI',
      gap: 12,
      children: [
        PPEnter(
          child: PPAiNote(
            title: 'RUNS ON YOUR PHONE',
            child: const Text('Everything the AI does happens on this phone. Your questions, photos and pet details are never sent anywhere. It even works offline.'),
          ),
        ),
        PPEnter(
          index: 1,
          child: PPSwitchRow(label: 'AI memory', subtitle: 'Remember facts from chats, like allergies', value: a.aiMemory, onChanged: (v) => a.set((x) => x.aiMemory = v)),
        ),
        PPEnter(
          index: 2,
          child: PPSwitchRow(label: 'Photo analysis', subtitle: 'Let the AI look at photos you choose', value: a.aiPhotos, onChanged: (v) => a.set((x) => x.aiPhotos = v)),
        ),
        const SizedBox(height: 6),
        PPEnter(
          index: 3,
          child: PPButton('Clear AI history', kind: PPButtonKind.danger, icon: PPIcons.trash, height: 52, onTap: () => _clear(context)),
        ),
        const SizedBox(height: 4),
        const FootNote('AI guidance is not a diagnosis. If something looks serious, the AI will tell you.'),
      ],
    );
  }
}

// ---------------------------------------------------------------- region and units
class RegionScreen extends StatelessWidget {
  const RegionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final a = app.account;
    final regions = app.content.regions;
    return PPSubPage(
      title: 'Units and region',
      children: [
        PPEnter(
          child: PPCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Weight unit', style: PPText.label.copyWith(color: c.ink)),
                const SizedBox(height: 8),
                PPSegmented<String>(options: const [('kg', 'Kilograms (kg)'), ('lb', 'Pounds (lb)')], value: a.weightUnit, onChanged: (v) => a.set((x) => x.weightUnit = v)),
              ],
            ),
          ),
        ),
        PPEnter(
          index: 1,
          child: Text('Region sets your currency, prices and poison helplines.', style: PPText.body.copyWith(color: c.ink2)),
        ),
        PPEnter(
          index: 2,
          child: RowsCard(
            children: [
              for (final (i, r) in regions.indexed)
                PPListRow(
                  divider: i > 0,
                  leading: SizedBox(width: 32, child: Text(r.flag, style: const TextStyle(fontSize: 24))),
                  title: r.name,
                  subtitle: '${r.currency} · ${Fmt.currencySymbol(r.currency).trim()} · distances in ${r.distanceUnit}',
                  trailing: a.region == r.code ? PPIconBox(PPIcons.check, background: c.leafSoft, color: c.leaf, size: 28, radius: 14, iconSize: 14) : null,
                  onTap: () => a.set((x) => x.region = r.code),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- privacy and data
class PrivacyScreen extends StatefulWidget {
  const PrivacyScreen({super.key});
  @override
  State<PrivacyScreen> createState() => _PrivacyScreenState();
}

class _PrivacyScreenState extends State<PrivacyScreen> {
  bool _exporting = false;

  Future<void> _export() async {
    setState(() => _exporting = true);
    final app = context.appRead;
    final data = <String, dynamic>{
      'app': 'PawPilot',
      'exported': DateTime.now().toIso8601String(),
      'account': app.currentAccount,
      for (final s in app.stores) s.storeKey: s.toJson(),
      'accountExtras': AccountLocal.of(app).toJson(),
    };
    final json = const JsonEncoder.withIndent('  ').convert(data);
    try {
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/pawpilot-data-${DateTime.now().millisecondsSinceEpoch}.json');
      await f.writeAsString(json);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(f.path, mimeType: 'application/json')],
          subject: 'My PawPilot data',
          title: 'My PawPilot data',
        ),
      );
    } catch (_) {
      await SharePlus.instance.share(ShareParams(text: json, subject: 'My PawPilot data'));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final a = context.app.account;
    return PPSubPage(
      title: 'Privacy and data',
      gap: 12,
      children: [
        PPEnter(
          child: PPCard(
            color: c.leafSoft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PPIcon(PPIcons.lock, size: 20, color: c.leaf),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('Your data lives on this phone. PawPilot has no servers and never sells or shares it.', style: PPText.text(15, weight: 600, height: 21, color: c.ink)),
                ),
              ],
            ),
          ),
        ),
        PPEnter(
          index: 1,
          child: PPSwitchRow(label: 'Share with family', subtitle: 'People you invite see your pets', value: a.shareWithFamily, onChanged: (v) => a.set((x) => x.shareWithFamily = v)),
        ),
        PPEnter(
          index: 2,
          child: PPSwitchRow(label: 'Usage stats', subtitle: 'Anonymous counts to improve the app', value: a.analytics, onChanged: (v) => a.set((x) => x.analytics = v)),
        ),
        PPEnter(
          index: 3,
          child: PPSwitchRow(label: 'Tips and offers', subtitle: 'Occasional pet care tips', value: a.marketing, onChanged: (v) => a.set((x) => x.marketing = v)),
        ),
        const SizedBox(height: 6),
        PPEnter(
          index: 4,
          child: PPButton(_exporting ? 'Preparing…' : 'Export my data', kind: PPButtonKind.outline, icon: PPIcons.download, height: 52, onTap: _exporting ? null : _export),
        ),
        const FootNote('A JSON file with your pets, logs, bills and settings.'),
        const SizedBox(height: 6),
        PPEnter(
          index: 5,
          child: PPButton('Delete account', kind: PPButtonKind.danger, icon: PPIcons.trash, height: 52, onTap: () => deleteAccountFlow(context)),
        ),
      ],
    );
  }
}
