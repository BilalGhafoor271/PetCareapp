import 'package:material_ui/material_ui.dart';

import '../../core/routes.dart';
import 'screens/family_screen.dart';
import 'screens/inbox_screen.dart';
import 'screens/legal_screen.dart';
import 'screens/payments_screen.dart';
import 'screens/pet_basics_screen.dart';
import 'screens/plus_screen.dart';
import 'screens/prefs_screens.dart';
import 'screens/reveal_screen.dart';
import 'screens/search_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/sign_up_screen.dart';
import 'screens/studio_screen.dart';
import 'screens/welcome_screen.dart';

/// Account screens by route name. Welcome and petBasics also work as AppGate's root widget.
final Map<String, WidgetBuilder> accountRoutes = {
  Routes.welcome: (_) => const WelcomeScreen(),
  Routes.signUp: (_) => const SignUpScreen(),
  Routes.petBasics: (_) => const PetBasicsScreen(),
  Routes.studio: (_) => const StudioScreen(),
  Routes.reveal: (_) => const RevealScreen(),
  Routes.settings: (_) => const SettingsScreen(),
  Routes.family: (_) => const FamilyScreen(),
  Routes.notifications: (_) => const NotificationsScreen(),
  Routes.aiSettings: (_) => const AiSettingsScreen(),
  Routes.region: (_) => const RegionScreen(),
  Routes.privacy: (_) => const PrivacyScreen(),
  Routes.plus: (_) => const PlusScreen(),
  Routes.payments: (_) => const PaymentsScreen(),
  Routes.legal: (_) => const LegalScreen(),
  Routes.search: (_) => const SearchScreen(),
  Routes.inbox: (_) => const InboxScreen(),
};
