import 'package:flutter/widgets.dart';

import '../../core/routes.dart';
import 'screens/care_tasks_screen.dart';
import 'screens/document_screen.dart';
import 'screens/health_log_screen.dart';
import 'screens/medicine_screen.dart';
import 'screens/reminders_screen.dart';
import 'screens/vaccine_screen.dart';
import 'screens/weight_screen.dart';

/// Health screens by route name (see core/routes.dart).
final Map<String, WidgetBuilder> healthRoutes = {
  Routes.medicine: (_) => const MedicineScreen(),
  Routes.vaccine: (_) => const VaccineScreen(),
  Routes.document: (_) => const DocumentScreen(),
  Routes.reminders: (_) => const RemindersScreen(),
  Routes.reminder: (_) => const ReminderScreen(),
  Routes.careTasks: (_) => const CareTasksScreen(),
  Routes.healthLog: (_) => const HealthLogScreen(),
  Routes.weight: (_) => const WeightScreen(),
};
