import "dart:async";

import "package:flutter/foundation.dart";
import "package:shared_preferences/shared_preferences.dart";
import "package:timezone/timezone.dart" as tz;

import "package:kelowna_islamic_center/services/kelowna_timezone.dart";
import "package:kelowna_islamic_center/services/prayer_alert_scheduler_service.dart";

enum AlertPause {
  oneHour, untilTomorrow, threeDays, oneWeek;

  // For a time in Kelowna. At a whole minute, so that the alerts come back at exactly the time that the screen shows.
  DateTime endFrom(DateTime now) {
    DateTime start = tz.TZDateTime(KelownaTimezone.location, now.year, now.month, now.day, now.hour, now.minute);
    return switch (this) {
      oneHour => start.add(const Duration(hours: 1)),
      untilTomorrow => tz.TZDateTime(KelownaTimezone.location, now.year, now.month, now.day + 1),
      threeDays => start.add(const Duration(days: 3)),
      oneWeek => start.add(const Duration(days: 7)),
    };
  }
}

// Leaves out the athans and reminders until a chosen time. The choices for each alert stay as they are.
class AlertPauseService {
  // Milliseconds since epoch. AthanAlarmReceiver reads it as well.
  static const String pausedUntilKey = "alertsPausedUntil";

  // The same limit as in AthanAlarmScheduler
  static const Duration _longestPause = Duration(days: 8);

  // The saved end of the pause for AlertPauseBuilder, null if there is none. Only follows it after load was called.
  static final ValueNotifier<DateTime?> pausedUntil = ValueNotifier<DateTime?>(null);

  // An end that is too far away was set while the clock of the device was wrong, and must not keep the alerts silent
  static DateTime? ignoreTooFar(DateTime? end, DateTime now) =>
      end != null && end.isAfter(now.add(_longestPause)) ? null : end;

  // End of the pause, null if there is none. May have passed.
  static DateTime? readEnd(SharedPreferences prefs, DateTime now) => ignoreTooFar(_readSavedEnd(prefs), now);

  static DateTime? _readSavedEnd(SharedPreferences prefs) {
    int? end = prefs.getInt(pausedUntilKey);
    return end == null ? null : tz.TZDateTime.fromMillisecondsSinceEpoch(KelownaTimezone.location, end);
  }

  static Future<void> load() async => pausedUntil.value = _readSavedEnd(await SharedPreferences.getInstance());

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
