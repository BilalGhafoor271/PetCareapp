import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Talks to the phone's own walk check (Swift in AppDelegate, Kotlin in MainActivity).
///
/// The phone watches a circle around home. When you leave and come back 8 minutes to 4 hours
/// later, it checks the phone's motion data (iPhone) or step counter (Android) for walking, and
/// if you walked it shows "Back from a walk?" with a button that logs the walk.
/// Everything stays on the phone: no internet, no server, no location history is kept.
class WalkWatch {
  static const _ch = MethodChannel('petlee/walk');

  /// Called with a notification payload when a walk notification is tapped (Android path;
  /// iPhone taps arrive through flutter_local_notifications).
  static void Function(String payload)? onAction;
  static bool _listening = false;

  static void listen() {
    if (_listening) return;
    _listening = true;
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'walkAction' && call.arguments is String) onAction?.call(call.arguments as String);
      return null;
    });
  }

  /// The phone's current position, to save as home. Null when location is off or not allowed.
  /// [always] asks for location all the time (walk check); the map passes false ("while using").
  static Future<({double lat, double lng})?> here({bool always = true}) async {
    try {
      final r = await _ch.invokeMapMethod<String, dynamic>('here', {'always': always});
      if (r == null || r['lat'] == null) return null;
      return (lat: (r['lat'] as num).toDouble(), lng: (r['lng'] as num).toDouble());
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// Start watching home. Returns 'ok', 'denied' (location not allowed all the time) or 'unsupported'.
  /// [minAway] (minutes away before it counts as a walk) is only changed by the device tests.
  static Future<String> enable({required double lat, required double lng, required String petName, int minAway = 8}) async {
    try {
      return await _ch.invokeMethod<String>('enable', {'lat': lat, 'lng': lng, 'pet': petName, 'minAway': minAway}) ?? 'unsupported';
    } on MissingPluginException {
      return 'unsupported';
    } on PlatformException catch (e) {
      debugPrint('Walk check: ${e.code} ${e.message}');
      return 'unsupported';
    }
  }

  static Future<void> disable() async {
    try {
      await _ch.invokeMethod('disable');
    } on MissingPluginException {
      // not on this platform
    } on PlatformException {
      // ignore
    }
  }

  /// A walk notification tap that launched the app (Android), if any.
  static Future<String?> launchAction() async {
    try {
      return await _ch.invokeMethod<String>('launchAction');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}

/// A walk notification payload: `walk|<minutes>|<start, ms since epoch>`.
({int minutes, DateTime start})? parseWalkPayload(String p) {
  final parts = p.split('|');
  if (parts.length < 3 || parts[0] != 'walk') return null;
  final m = int.tryParse(parts[1]);
  final s = int.tryParse(parts[2]);
  if (m == null || s == null) return null;
  return (minutes: m, start: DateTime.fromMillisecondsSinceEpoch(s));
}
