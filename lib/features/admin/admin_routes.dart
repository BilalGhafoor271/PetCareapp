import 'package:flutter/widgets.dart';

import '../../core/routes.dart';
import 'screens/admin_communities_screens.dart';
import 'screens/admin_home_screen.dart';
import 'screens/admin_people_screens.dart';
import 'screens/admin_posts_screen.dart';
import 'screens/admin_team_screens.dart';

/// The admin portal's screens by route name. The server refuses everything for non-admins, so
/// opening a route by hand shows nothing useful.
final Map<String, WidgetBuilder> adminRoutes = {
  Routes.admin: (_) => const AdminHomeScreen(),
  Routes.adminPeople: (_) => const AdminPeopleScreen(),
  Routes.adminPerson: (_) => const AdminPersonScreen(),
  Routes.adminCommunities: (_) => const AdminCommunitiesScreen(),
  Routes.adminCommunity: (_) => const AdminCommunityScreen(),
  Routes.adminPosts: (_) => const AdminPostsScreen(),
  Routes.adminPost: (_) => const AdminPostScreen(),
  Routes.adminTeam: (_) => const AdminTeamScreen(),
  Routes.adminActivity: (_) => const AdminActivityScreen(),
};
