import 'repo.dart';

/// The signed-in person, app preferences, region/units, PawPilot Plus and AI settings.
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
  bool notifyCommunity = true;

  // privacy
  bool shareWithFamily = true;
  bool analytics = false;
  bool marketing = false;

  // PawPilot Plus
  String plusStatus = 'none'; // 'none' | 'active' | 'cancelled'
  DateTime? plusUntil;
  double plusPrice = 6.99;

  // AI runs fully on the device (no network APIs).
  bool aiMemory = true; // remember facts from chats
  bool aiPhotos = true;

  // gamification shown on Home
  int bondLevel = 1;

  bool get plus => plusStatus == 'active' || (plusUntil != null && plusUntil!.isAfter(DateTime.now()));
  String get firstName => name.trim().isEmpty ? 'there' : name.trim().split(' ').first;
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
    notifyReminders = notifyDailyCheckIn = notifyCommunity = true;
    checkInTime = '19:00';
    shareWithFamily = true;
    analytics = marketing = false;
    plusStatus = 'none';
    plusUntil = null;
    aiMemory = aiPhotos = true;
    bondLevel = 1;
  }

  @override
  Map<String, dynamic> toJson() => {
        'email': email, 'name': name, 'phone': phone, 'createdAt': createdAt?.toIso8601String(),
        'region': region, 'weightUnit': weightUnit, 'theme': theme,
        'notifyReminders': notifyReminders, 'notifyDailyCheckIn': notifyDailyCheckIn, 'checkInTime': checkInTime, 'notifyCommunity': notifyCommunity,
        'shareWithFamily': shareWithFamily, 'analytics': analytics, 'marketing': marketing,
        'plusStatus': plusStatus, 'plusUntil': plusUntil?.toIso8601String(), 'plusPrice': plusPrice,
        'aiMemory': aiMemory, 'aiPhotos': aiPhotos,
        'bondLevel': bondLevel,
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
    notifyCommunity = j['notifyCommunity'] ?? true;
    shareWithFamily = j['shareWithFamily'] ?? true;
    analytics = j['analytics'] ?? false;
    marketing = j['marketing'] ?? false;
    plusStatus = j['plusStatus'] ?? 'none';
    plusUntil = j['plusUntil'] == null ? null : DateTime.tryParse(j['plusUntil']);
    plusPrice = (j['plusPrice'] as num?)?.toDouble() ?? 6.99;
    aiMemory = j['aiMemory'] ?? true;
    aiPhotos = j['aiPhotos'] ?? true;
    bondLevel = j['bondLevel'] ?? 1;
  }

  @override
  void seedDemo(Object services) {
    name = 'Sara';
    email = 'sara@example.com';
    phone = '(555) 010-7788';
    createdAt = DateTime.now().subtract(const Duration(days: 400));
    plusStatus = 'active';
    plusUntil = DateTime.now().add(const Duration(days: 20));
    bondLevel = 7;
    save();
  }
}
