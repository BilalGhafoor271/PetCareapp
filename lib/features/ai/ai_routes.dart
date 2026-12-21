import 'package:flutter/widgets.dart';

import '../../core/routes.dart';
import 'screens/body_map_screen.dart';
import 'screens/chat_screen.dart';
import 'screens/first_aid_screens.dart';
import 'screens/history_screen.dart';
import 'screens/triage_screen.dart';

/// AI screens by route name (see core/routes.dart). Ask Petlee (the AI, online) is the one assistant; the body map feeds it; First aid and SOS work offline.
final Map<String, WidgetBuilder> aiRoutes = {
  Routes.chat: (_) => const ChatScreen(),
  Routes.bodyMap: (_) => const BodyMapScreen(),
  Routes.triage: (_) => const TriageScreen(),
  Routes.firstAid: (_) => const FirstAidScreen(),
  Routes.guide: (_) => const GuideScreen(),
  Routes.sos: (_) => const SosScreen(),
  Routes.aiHistory: (_) => const AiHistoryScreen(),
};
