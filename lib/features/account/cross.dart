import '../../data/app_services.dart';

/// A reminder from the Health feature, flattened so the account screens only depend on these few fields.
class UpcomingItem {
  const UpcomingItem({required this.id, required this.title, required this.due, required this.icon});
  final String id;
  final String title;
  final DateTime due;
  final String icon;
}

/// The only places the account feature reads other features' stores (public cross-feature API only).
extension AccountCross on AppServices {
  List<UpcomingItem> upcomingFor(String petId, {int limit = 3}) => [for (final r in health.upcoming(petId, limit: limit)) UpcomingItem(id: r.id, title: r.title, due: r.due, icon: r.icon)];

  /// Unread chat messages (communities, groups, direct) plus local adoption threads.
  int get unreadMessageCount => chats.unread + community.unreadMessages;

  /// Clears everything the on-device AI remembered (checks and chat memory).
  Future<void> clearAiHistory() => ai.wipe();
}
