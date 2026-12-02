import 'dart:convert';

import '../engine/no_vet.dart';

import 'package:flutter/services.dart' show rootBundle;

/// Read-only app content migrated from the old web app (assets/data/content.json):
/// regions, first-aid guides, food checker list, vaccines, reminder explanations, care tasks,
/// emergency rules, symptom chips and more. Load once at startup with [AppContent.load].
class AppContent {
  AppContent._(this.raw);
  final Map<String, dynamic> raw;

  static late AppContent instance;

  static Future<AppContent> load() async {
    final s = await rootBundle.loadString('assets/data/content.json');
    return instance = AppContent._(jsonDecode(s) as Map<String, dynamic>);
  }

  dynamic operator [](String key) => raw[key];

  /// Region info for currency, locale, distance unit and poison helplines.
  Region region(String code) => Region(
    code,
    ((raw['REGIONS'] as Map)[code] ?? (raw['REGIONS'] as Map)['US'])
        as Map<String, dynamic>,
  );
  List<Region> get regions => (raw['REGIONS'] as Map).entries
      .map((e) => Region(e.key as String, e.value as Map<String, dynamic>))
      .toList();

  /// First-aid guides: id, t (title), sev (Emergency/Urgent/Watch), steps, dont.
  List<Map<String, dynamic>> get guides => (raw['GUIDES'] as List)
      .cast<Map<String, dynamic>>()
      .map(cleanGuide)
      .toList();
  Map<String, dynamic>? guide(String id) =>
      guides.where((g) => g['id'] == id).firstOrNull;

  /// Food checker rows: [name, aliases, perSpeciesLevels("ssccss": s=safe c=caution t=toxic), note].
  List<List<dynamic>> get foods => (raw['FOODS'] as List).cast<List<dynamic>>();
  List<String> get foodSpecies => (raw['FOOD_SP'] as List).cast<String>();
}

class Region {
  Region(this.code, this.m);
  final String code;
  final Map<String, dynamic> m;
  String get name => m['n'] ?? code;
  String get flag => m['flag'] ?? '';
  String get currency => m['cur'] ?? 'USD';
  String get locale => m['loc'] ?? 'en-US';

  /// Price factor vs USD (used to localise demo price ranges) and rounding step.
  double get factor => (m['f'] as num?)?.toDouble() ?? 1;
  double get step => (m['step'] as num?)?.toDouble() ?? 1;
  String get distanceUnit => m['d'] ?? 'km';

  /// Poison helplines: [name, phone, note].
  List<List<dynamic>> get helplines =>
      ((m['help'] as List?) ?? []).cast<List<dynamic>>();
}
