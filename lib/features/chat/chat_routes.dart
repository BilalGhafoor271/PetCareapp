import 'package:flutter/widgets.dart';

import '../../core/routes.dart';
import 'screens/chat_screen.dart';
import 'screens/chats_screens.dart';
import 'screens/community_screens.dart';
import 'screens/reports_review_screen.dart';

/// Chat and community screens by route name (see core/routes.dart for argument types).
final Map<String, WidgetBuilder> chatRoutes = {
  Routes.messages: (_) => const DirectMessagesScreen(),
  Routes.conversation: (_) => const ChatScreen(),
  Routes.communityHome: (_) => const CommunityScreen(),
  Routes.communityMembers: (_) => const MembersScreen(),
  Routes.communityAdd: (_) => const AddPeopleScreen(),
  Routes.communitySettings: (_) => const CommunitySettingsScreen(),
  Routes.newCommunity: (_) => const NewCommunityScreen(),
  Routes.findCommunities: (_) => const FindCommunitiesScreen(),
  Routes.joinCommunity: (_) => const JoinCommunityScreen(),
  Routes.reviewReports: (_) => const ReportsReviewScreen(),
};
