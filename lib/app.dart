import 'package:material_ui/material_ui.dart';

import 'core/avatar/look_target.dart';
import 'core/routes.dart';
import 'core/theme/colors.dart';
import 'core/theme/theme.dart';
import 'data/app_services.dart';
import 'features/account/account_routes.dart';
import 'features/ai/ai_routes.dart';
import 'features/community/community_routes.dart';
import 'features/health/health_routes.dart';
import 'features/money/money_routes.dart';
import 'shell/main_shell.dart';

/// Root widget: theme (light/dark from Settings), named routes from every feature, and the gate
/// that shows Welcome → onboarding → the five-tab app.
class PawPilotApp extends StatelessWidget {
  const PawPilotApp({super.key, required this.services});
  final AppServices services;

  static final Map<String, WidgetBuilder> routes = {
    ...accountRoutes,
    ...healthRoutes,
    ...moneyRoutes,
    ...communityRoutes,
    ...aiRoutes,
  };

  @override
  Widget build(BuildContext context) {
    return AppScope(
      services: services,
      child: Builder(builder: (context) {
        final theme = context.app.account.theme;
        return MaterialApp(
          title: 'PawPilot',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(PPColors.light),
          darkTheme: buildTheme(PPColors.dark),
          themeMode: theme == 'dark' ? ThemeMode.dark : theme == 'light' ? ThemeMode.light : ThemeMode.system,
          home: const AppGate(),
          builder: (context, child) => LookTracker(child: child ?? const SizedBox.shrink()), // avatars' eyes follow the pointer
          onGenerateRoute: (settings) {
            final b = routes[settings.name];
            return b == null ? null : MaterialPageRoute(builder: b, settings: settings);
          },
        );
      }),
    );
  }
}

/// Not signed in → Log in. Signed in without pets → add your first pet. Otherwise → tabs.
class AppGate extends StatelessWidget {
  const AppGate({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.app;
    if (!app.signedIn) return accountRoutes[Routes.login]!(context);
    if (!app.pets.hasPets) return accountRoutes[Routes.petBasics]!(context);
    return const MainShell();
  }
}
