import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'data/app_services.dart';
import 'data/cloud.dart';
import 'data/content.dart';
import 'features/chat/invite_links.dart';
import 'services/reminder_alerts.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppContent.load(); // assets/data/content.json
  final cloud = await Cloud.start(); // online accounts and sync (our server)
  final services = AppServices(cloud: cloud);
  await services.init(); // saved data for the signed-in account
  ReminderAlerts(services).start(); // phone notifications for medicines, reminders and check-ins
  InviteLinks.instance.start(); // community invite links tapped on this phone
  runApp(PetleeApp(services: services));
}
