import 'package:flutter/widgets.dart';

import '../../core/routes.dart';
import 'screens/body_map_screen.dart';
import 'screens/care_plan_screen.dart';
import 'screens/chat_screen.dart';
import 'screens/condition_screen.dart';
import 'screens/first_aid_screens.dart';
import 'screens/food_screen.dart';
import 'screens/history_screen.dart';
import 'screens/photo_scan_screen.dart';
import 'screens/symptom_check_screen.dart';
import 'screens/triage_screen.dart';

/// AI screens by route name (see core/routes.dart). Everything runs offline on the device.
final Map<String, WidgetBuilder> aiRoutes = {
  Routes.chat: (_) => const ChatScreen(),
  Routes.bodyMap: (_) => const BodyMapScreen(),
  Routes.symptomCheck: (_) => const SymptomCheckScreen(),
  Routes.triage: (_) => const TriageScreen(),
  Routes.condition: (_) => const ConditionScreen(),
  Routes.firstAid: (_) => const FirstAidScreen(),
  Routes.guide: (_) => const GuideScreen(),
  Routes.sos: (_) => const SosScreen(),
  Routes.food: (_) => const FoodScreen(),
  Routes.photoScan: (_) => const PhotoScanScreen(),
  Routes.carePlan: (_) => const CarePlanScreen(),
  Routes.aiHistory: (_) => const AiHistoryScreen(),
};
