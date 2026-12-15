import 'package:flutter/widgets.dart';

import '../../core/routes.dart';
import 'screens/adopt_messages.dart';
import 'screens/breeding.dart';
import 'screens/lost.dart';
import 'screens/rooms.dart';
import 'screens/tag.dart';

/// Community screens by route name (see core/routes.dart for argument types).
final Map<String, WidgetBuilder> communityRoutes = {
  Routes.room: (_) => const RoomScreen(),
  Routes.newPost: (_) => const NewPostScreen(),
  Routes.lostDetail: (_) => const LostDetailScreen(),
  Routes.reportLost: (_) => const ReportLostScreen(),
  Routes.lostMap: (_) => const LostMapScreen(),
  Routes.adoptDetail: (_) => const AdoptDetailScreen(),
  Routes.breedDetail: (_) => const BreedDetailScreen(),
  Routes.messages: (_) => const MessagesScreen(),
  Routes.thread: (_) => const ThreadScreen(),
  Routes.tag: (_) => const TagScreen(),
  Routes.tagFinder: (_) => const TagFinderScreen(),
};
