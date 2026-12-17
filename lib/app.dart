import 'package:material_ui/material_ui.dart';

import 'core/avatar/look_target.dart';
import 'core/avatar/roaming_pet.dart';
import 'core/routes.dart';
import 'core/theme/colors.dart';
import 'core/theme/theme.dart';
import 'data/app_services.dart';
import 'services/reminder_alerts.dart';
import 'features/account/account_routes.dart';
import 'features/account/screens/sign_up_screen.dart';
import 'features/admin/admin_routes.dart';
import 'features/ai/ai_routes.dart';
import 'features/chat/chat_routes.dart';
import 'features/chat/invite_links.dart';
import 'features/community/community_routes.dart';
import 'features/health/health_routes.dart';
import 'features/money/money_routes.dart';
import 'shell/main_shell.dart';

/// Root widget: theme (light/dark from Settings), named routes from every feature, and the gate
/// that shows Welcome → onboarding → the five-tab app.
class PetleeApp extends StatelessWidget {
  const PetleeApp({super.key, required this.services});
  final AppServices services;

  static final Map<String, WidgetBuilder> routes = {
    ...accountRoutes,
    ...healthRoutes,
    ...moneyRoutes,
    ...communityRoutes,
    ...chatRoutes,
    ...adminRoutes,
    ...aiRoutes,
  };

  @override
  Widget build(BuildContext context) {
    return AppScope(
      services: services,
      child: Builder(builder: (context) {
        final theme = context.app.account.theme;
        return MaterialApp(
          title: 'Petlee',
          scaffoldMessengerKey: petleeMessenger,
          navigatorKey: petleeNavigator,
          debugShowCheckedModeBanner: false,
          theme: buildTheme(PPColors.light),
          darkTheme: buildTheme(PPColors.dark),
          themeMode: theme == 'dark' ? ThemeMode.dark : theme == 'light' ? ThemeMode.light : ThemeMode.system,
          home: const AppGate(),
          // Tap anywhere outside a text field to close the keyboard (iPhone number pads have no Done key).
          // Avatars' eyes follow the pointer (LookTracker).
          builder: (context, child) => GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
            child: LookTracker(
              // the pet's little avatar roams over every screen
              child: Stack(children: [child ?? const SizedBox.shrink(), const Positioned.fill(child: RoamingPet())]),
            ),
          ),
          // Scrolling a page also closes the keyboard.
          scrollBehavior: const _CloseKeyboardOnScroll(),
          onGenerateRoute: (settings) {
            final b = routes[settings.name];
            return b == null ? null : MaterialPageRoute(builder: b, settings: settings);
          },
        );
      }),
    );
  }
}

/// Not signed in (or still opening the account) → Log in. Signed in without pets → add your first
/// pet. Otherwise → tabs.
class AppGate extends StatelessWidget {
  const AppGate({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.app;
    if (!app.signedIn || app.opening.value) return accountRoutes[Routes.login]!(context);
    // online accounts need a @username (log in and finding people); older ones choose it now
    if (app.cloud != null && app.chats.myUsernameLoaded && app.chats.myUsername == null) return const ChooseUsernameScreen();
    // admins may skip this (see "Skip for now" there) and go straight to the app and the admin portal
    if (!app.mayUseWithoutPet) return accountRoutes[Routes.petBasics]!(context);
    return const InviteLinkOpener(child: MainShell());
  }
}

/// Closes the keyboard when the person starts scrolling.
class _CloseKeyboardOnScroll extends MaterialScrollBehavior {
  const _CloseKeyboardOnScroll();
  @override
  Widget buildScrollbar(BuildContext context, Widget child, ScrollableDetails details) {
    return NotificationListener<ScrollStartNotification>(
      onNotification: (n) {
        if (n.dragDetails != null) FocusManager.instance.primaryFocus?.unfocus();
        return false;
      },
      child: super.buildScrollbar(context, child, details),
    );
  }
}
