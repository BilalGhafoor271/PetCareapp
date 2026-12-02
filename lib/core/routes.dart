/// Every screen's route name, so features can open each other without importing each other.
///   Navigator.pushNamed(context, Routes.bodyMap);
///   Navigator.pushNamed(context, Routes.condition, arguments: 'fleas');
/// Each feature registers its screens in features/<area>/<area>_routes.dart.
/// Arguments (when noted) are read with `ModalRoute.of(context)!.settings.arguments`.
class Routes {
  Routes._();

  // ---------------------------------------------------------------- account (features/account)
  static const welcome = '/welcome';
  static const signUp = '/signup';
  static const petBasics = '/pet-basics'; // args: String? petId (null = add a new pet)
  static const studio = '/studio'; // args: String petId (or null during onboarding = draft pet)
  static const reveal = '/reveal'; // args: String petId
  static const settings = '/settings';
  static const family = '/settings/family';
  static const notifications = '/settings/notifications';
  static const aiSettings = '/settings/ai';
  static const region = '/settings/region';
  static const privacy = '/settings/privacy';
  static const plus = '/plus';
  static const payments = '/payments';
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

  // ---------------------------------------------------------------- community (features/community)
  static const room = '/community/room'; // args: String roomId
  static const newPost = '/community/post'; // args: String roomId
  static const lostDetail = '/community/lost'; // args: String lostId
  static const reportLost = '/community/report-lost'; // args: 'lost' | 'found'
  static const adoptDetail = '/community/adopt'; // args: String adoptId
  static const messages = '/messages';
  static const thread = '/messages/thread'; // args: String threadId
  static const sitters = '/sitters';
  static const sitter = '/sitters/profile'; // args: String sitterId
  static const sitterBook = '/sitters/book'; // args: String sitterId
  static const sitterJob = '/sitters/job'; // args: String jobId
  static const sitterApply = '/sitters/apply';
  static const tag = '/tag'; // lost-pet QR tag, args: String petId
  static const tagFinder = '/tag/finder'; // what a finder sees, args: String petId

  // ---------------------------------------------------------------- AI (features/ai)
  static const chat = '/ai/chat'; // args: String? first question
  static const bodyMap = '/ai/bodymap';
  static const symptomCheck = '/ai/symptoms'; // type / tap symptoms (args: List<String>? preselected chips)
  static const triage = '/ai/triage'; // args: TriageResult or String savedCheckId
  static const condition = '/ai/condition'; // args: String conditionId
  static const firstAid = '/ai/first-aid';
  static const guide = '/ai/guide'; // args: String guideId
  static const sos = '/ai/sos';
  static const food = '/ai/food'; // food safety checker
  static const photoScan = '/ai/photo';
  static const carePlan = '/ai/care-plan';
  static const aiHistory = '/ai/history';
}
