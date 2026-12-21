import 'repo.dart';

/// The signed-in person, app preferences, region/units and AI settings.
/// (Lives under the account key like every store; the *current* account email is kept by AppServices.)
class AccountStore extends Repo {
  @override
  String get storeKey => 'account';

  String email = '';
  String name = '';
  String phone = '';
  DateTime? createdAt;

  // region & units
  String region = 'US'; // key into content.json REGIONS (currency, locale, helplines)
  String weightUnit = 'kg'; // 'kg' | 'lb'
  String theme = 'system'; // 'system' | 'light' | 'dark'

  // notifications
  bool notifyReminders = true;
  bool notifyDailyCheckIn = true;
  String checkInTime = '19:00';
  String reminderTime = '09:00'; // reminders, vaccines and medicines without a set time
  bool quietHours = true; // no notifications in this window (medicine doses still come)
  String quietFrom = '22:00', quietTo = '07:00';
  bool notifyCommunity = true;
  bool notifyCare = true; // at each time on the daily care list, ask if it's done
  // walk check: when you come home after a walk, ask if the dog came too (location + motion, on this phone only)
  bool walkCheck = false;
  double? homeLat, homeLng;

  // privacy
  bool shareWithFamily = true;
  List<String> helpers = []; // first names of family and helpers on this phone
  String loggedBy = ''; // who is doing check-ins right now (owner when empty)
  bool analytics = false;
  bool marketing = false;

  // AI runs fully on the device (no network APIs).
  bool aiMemory = true; // remember facts from chats

  // gamification shown on Home
  int bondLevel = 1;

  // the walking companion: a pet that walks and plays around the app (off until you turn it on)
  bool companion = false;
  String companionId = ''; // the avatar whose walking version it is ('' = the best match for the active pet)

  String get firstName => name.trim().isEmpty ? 'there' : name.trim().split(' ').first;

  /// The name saved on check-ins: the chosen helper, or the owner.
  String get logger => loggedBy.isNotEmpty && helpers.contains(loggedBy) ? loggedBy : firstName;

  String get initial => name.trim().isEmpty ? (email.isEmpty ? '?' : email[0].toUpperCase()) : name.trim()[0].toUpperCase();

  void set(void Function(AccountStore a) change) {
    change(this);
    save();
  }

  @override
  void clear() {
    email = name = phone = '';
    createdAt = null;
    region = 'US';
    weightUnit = 'kg';
    theme = 'system';
    notifyReminders = notifyDailyCheckIn = notifyCommunity = notifyCare = true;
    walkCheck = false;
    homeLat = homeLng = null;
    checkInTime = '19:00';
    reminderTime = '09:00';
    quietHours = true;
    quietFrom = '22:00';
    quietTo = '07:00';
    shareWithFamily = true;
    helpers = [];
    loggedBy = '';
    analytics = marketing = false;
    aiMemory = true;
    bondLevel = 1;
    companion = false;
    companionId = '';
  }

  @override
  Map<String, dynamic> toJson() => {
    'email': email,
    'name': name,
    'phone': phone,
    'createdAt': createdAt?.toIso8601String(),
    'region': region,
    'weightUnit': weightUnit,
    'theme': theme,
    'notifyReminders': notifyReminders,
    'notifyDailyCheckIn': notifyDailyCheckIn,
    'checkInTime': checkInTime,
    'reminderTime': reminderTime,
    'quietHours': quietHours,
    'quietFrom': quietFrom,
    'quietTo': quietTo,
    'notifyCommunity': notifyCommunity,
    'notifyCare': notifyCare,
    'walkCheck': walkCheck,
    'homeLat': homeLat,
    'homeLng': homeLng,
    'shareWithFamily': shareWithFamily,
    'helpers': helpers,
    'loggedBy': loggedBy,
    'analytics': analytics,
    'marketing': marketing,
    'aiMemory': aiMemory,
    'bondLevel': bondLevel,
    'companion': companion,
    'companionId': companionId,
  };

  @override
  void fromJson(Map<String, dynamic> j) {
    email = j['email'] ?? '';
    name = j['name'] ?? '';
    phone = j['phone'] ?? '';
    createdAt = j['createdAt'] == null ? null : DateTime.tryParse(j['createdAt']);
    region = j['region'] ?? 'US';
    weightUnit = j['weightUnit'] ?? 'kg';
    theme = j['theme'] ?? 'system';
    notifyReminders = j['notifyReminders'] ?? true;
    notifyDailyCheckIn = j['notifyDailyCheckIn'] ?? true;
    checkInTime = j['checkInTime'] ?? '19:00';
    reminderTime = j['reminderTime'] ?? '09:00';
    quietHours = j['quietHours'] ?? true;
    quietFrom = j['quietFrom'] ?? '22:00';
    quietTo = j['quietTo'] ?? '07:00';
    notifyCommunity = j['notifyCommunity'] ?? true;
    notifyCare = j['notifyCare'] ?? true;
    walkCheck = j['walkCheck'] ?? false;
    homeLat = (j['homeLat'] as num?)?.toDouble();
    homeLng = (j['homeLng'] as num?)?.toDouble();
    shareWithFamily = j['shareWithFamily'] ?? true;
    helpers = ((j['helpers'] as List?) ?? const []).cast<String>().toList();
    loggedBy = j['loggedBy'] ?? '';
    analytics = j['analytics'] ?? false;
    marketing = j['marketing'] ?? false;
    aiMemory = j['aiMemory'] ?? true;
    bondLevel = j['bondLevel'] ?? 1;
    companion = j['companion'] ?? false;
    companionId = j['companionId'] ?? '';
  }

  @override
  void seedDemo(Object services) {
    name = 'Sara';
    helpers = ['Ali', 'Mom'];
    email = 'sara@example.com';
    phone = '(555) 010-7788';
    createdAt = DateTime.now().subtract(const Duration(days: 400));
    bondLevel = 7;
    save();
  }
}
