import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'data/app_services.dart';
import 'data/content.dart';
import 'engine/symptom_engine.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final content = await AppContent.load(); // assets/data/content.json
  await SymptomEngine.load(content.raw); // assets/data/model.json + conditions.json (offline AI)
  final services = AppServices();
  await services.init(); // saved data for the signed-in account
  runApp(PawPilotApp(services: services));
}
