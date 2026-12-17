/// Every screen's route name, so features can open each other without importing each other.
///   Navigator.pushNamed(context, Routes.bodyMap);
///   Navigator.pushNamed(context, Routes.guide, arguments: 'choke');
/// Each feature registers its screens in features/<area>/<area>_routes.dart.
/// Arguments (when noted) are read with `ModalRoute.of(context)!.settings.arguments`.
class Routes {
  Routes._();

  // ---------------------------------------------------------------- account (features/account)
  static const login = '/login'; // first screen when signed out
  static const signUp = '/signup';
  static const forgotPassword = '/forgot-password'; // args: String? email
  static const petBasics = '/pet-basics'; // args: String? petId (null = add a new pet)
  static const studio = '/studio'; // args: String petId (or null during onboarding = draft pet)
  static const reveal = '/reveal'; // args: String petId
  static const settings = '/settings';
  static const family = '/settings/family';
  static const notifications = '/settings/notifications';
  static const aiSettings = '/settings/ai';
  static const companion = '/settings/companion'; // the walking companion: on / off and which one
  static const region = '/settings/region';
  static const privacy = '/settings/privacy';
  static const legal = '/legal'; // args: 'terms' | 'privacy'
  static const search = '/search';
  static const inbox = '/inbox';

  // ---------------------------------------------------------------- health (features/health)
  static const medicine = '/health/medicine'; // args: String? medicineId (null = add)
  static const vaccine = '/health/vaccine'; // args: String? vaccineId
  static const document = '/health/document'; // args: String? documentId
  static const reminders = '/health/reminders';
  static const reminder = '/health/reminder'; // args: String reminderId
  static const careTasks = '/health/care'; // edit the daily care checklist
  static const healthLog = '/health/log'; // history of daily check-ins
  static const weight = '/health/weight'; // weight history + add weight

  // ---------------------------------------------------------------- money (features/money)
  static const expense = '/money/expense'; // args: String? expenseId (null = add)
  static const fund = '/money/fund'; // emergency fund: add / withdraw / goal
  static const budget = '/money/budget';
  static const bill = '/money/bill'; // explain a clinic bill (photo, PDF or pasted text)

  // ---------------------------------------------------------------- community (features/community)
  static const lostDetail = '/community/lost'; // args: String lostId
  static const reportLost = '/community/report-lost'; // args: 'lost' | 'found'
  static const lostMap = '/community/lost-map'; // the big Lost & found map
  static const adoptDetail = '/community/adopt'; // args: String adoptId
  static const breedDetail = '/community/breed'; // args: String breedListingId
  static const messages = '/messages';
  static const thread = '/messages/thread'; // a local adoption chat, args: String threadId
  static const tag = '/tag'; // lost-pet QR tag, args: String petId
  static const tagFinder = '/tag/finder'; // what a finder sees, args: String petId

  // ---------------------------------------------------------------- admin portal (features/admin), admins only
  static const admin = '/admin'; // the portal home
  static const adminPeople = '/admin/people'; // args: String filter ('all', 'reported', 'suspended', 'admins'), optional
  static const adminPerson = '/admin/person'; // args: String userId
  static const adminCommunities = '/admin/communities';
  static const adminCommunity = '/admin/community'; // args: AdminCommunity
  static const adminPosts = '/admin/posts';
  static const adminPost = '/admin/post'; // args: (String kind 'lost' | 'breed', String id)
  static const adminTeam = '/admin/team'; // the admins
  static const adminActivity = '/admin/activity';

  // ---------------------------------------------------------------- chats (features/chat)
  static const reviewReports = '/reports-review'; // the Petlee team: reports to decide on
  static const conversation = '/chat'; // a group or direct chat, args: String chatId
  static const communityHome = '/communities/home'; // args: String communityId
  static const communityMembers = '/communities/members'; // args: String communityId
  static const communityAdd = '/communities/add'; // add people and join requests, args: String communityId
  static const communitySettings = '/communities/settings'; // args: String communityId
  static const newCommunity = '/communities/new';
  static const findCommunities = '/communities/find';
  static const joinCommunity = '/communities/join'; // args: JoinArgs

  // ---------------------------------------------------------------- AI (features/ai)
  static const chat = '/ai/chat'; // args: String? first question
  static const bodyMap = '/ai/bodymap';
  static const triage = '/ai/triage'; // args: TriageResult or String savedCheckId
  static const firstAid = '/ai/first-aid';
  static const guide = '/ai/guide'; // args: String guideId
  static const sos = '/ai/sos';
  static const aiHistory = '/ai/history';
}
