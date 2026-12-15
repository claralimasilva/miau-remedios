/// Uses the device time zone for every alarm. Before this, the app was fixed
/// to America/Fortaleza and alarms drifted for anyone outside UTC−3.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

bool _databaseLoaded = false;

/// Resolves an IANA name to a location; unknown names fall back to UTC.
tz.Location resolveLocation(String? name) {
  if (!_databaseLoaded) {
    tzdata.initializeTimeZones();
    _databaseLoaded = true;
  }
  if (name != null && name.isNotEmpty) {
    try {
      return tz.getLocation(name);
    } catch (_) {
      debugPrint('Fuso horário do aparelho desconhecido; usando UTC.');
    }
  }
  return tz.UTC;
}

/// Available even before the platform plugin is initialized (including tests).
tz.Location get localAlarmLocation {
  resolveLocation(null);
  return tz.local;
}

/// Sets `tz.local` from the device and returns its IANA name.
Future<String> configureLocalTimezone() async {
  String? name;
  try {
    name = (await FlutterTimezone.getLocalTimezone()).identifier;
  } catch (_) {
    debugPrint('Não foi possível ler o fuso horário do aparelho.');
  }
  final location = resolveLocation(name);
  tz.setLocalLocation(location);
  return location.name;
}

/// Identifies the clock state that alarms were planned for. A change in zone
/// name or UTC offset (travel, manual change, DST rules) requires replanning.
String timezoneSignature(String zoneName, DateTime now) =>
    '$zoneName|${now.timeZoneOffset.inMinutes}';
