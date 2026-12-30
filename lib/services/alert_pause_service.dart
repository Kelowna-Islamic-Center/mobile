import "dart:async";

import "package:flutter/foundation.dart";
import "package:shared_preferences/shared_preferences.dart";
import "package:timezone/timezone.dart" as tz;

import "package:kelowna_islamic_center/services/kelowna_timezone.dart";
import "package:kelowna_islamic_center/services/prayer_alert_scheduler_service.dart";

enum AlertPause {
  oneHour, untilTomorrow, threeDays, oneWeek;

  DateTime endFrom(DateTime now) => switch (this) {
        oneHour => now.add(const Duration(hours: 1)),
        // Midnight in Kelowna
        untilTomorrow => tz.TZDateTime(KelownaTimezone.location, now.year, now.month, now.day + 1),
        threeDays => now.add(const Duration(days: 3)),
        oneWeek => now.add(const Duration(days: 7)),
      };
}

// Leaves out the athans and reminders until a chosen time. The choices for each alert stay as they are.
class AlertPauseService {
  // Milliseconds since epoch. AthanAlarmReceiver reads it as well.
  static const String pausedUntilKey = "alertsPausedUntil";

  // End of the pause for the screens, null if there is none. May have passed. Only follows it after load was called.
  static final ValueNotifier<DateTime?> pausedUntil = ValueNotifier<DateTime?>(null);

  static bool get isPaused => pausedUntil.value?.isAfter(PrayerAlertSchedulerService.currentTime()) ?? false;

  static DateTime? readEnd(SharedPreferences prefs) {
    int? end = prefs.getInt(pausedUntilKey);
    return end == null ? null : tz.TZDateTime.fromMillisecondsSinceEpoch(KelownaTimezone.location, end);
  }

  static Future<void> load() async => pausedUntil.value = readEnd(await SharedPreferences.getInstance());

  static Future<void> pause(AlertPause pause) async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setInt(pausedUntilKey, pause.endFrom(PrayerAlertSchedulerService.currentTime()).millisecondsSinceEpoch);
    await _apply();
  }

  static Future<void> resume() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove(pausedUntilKey);
    await _apply();
  }

  static Future<void> _apply() async {
    await load();
    unawaited(PrayerAlertSchedulerService.reconcileSchedules(force: true));
  }
}
