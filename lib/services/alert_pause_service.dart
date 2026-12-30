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

typedef SavedPause = ({DateTime start, DateTime end});

// Leaves out the athans and reminders until a chosen time. The choices for each alert stay as they are.
class AlertPauseService {
  // Milliseconds since epoch. AthanAlarmScheduler reads them as well.
  static const String pausedFromKey = "alertsPausedFrom";
  static const String pausedUntilKey = "alertsPausedUntil";

  // How far the clock of the device can be set back during a pause without ending it. The same as in AlertPause.java.
  static const Duration _clockTolerance = Duration(minutes: 10);

  // The saved pause for AlertPauseBuilder, null if there is none. May be over. Only follows it after load was called.
  static final ValueNotifier<SavedPause?> saved = ValueNotifier<SavedPause?>(null);

  // The end of a pause that counts now, otherwise null. One that starts in the future was set while the clock of the device
  // was wrong. It mustn't silence the alerts, neither now nor for longer than chosen once that time comes.
  static DateTime? endAt(SavedPause? pause, DateTime now) =>
      pause != null && !now.isBefore(pause.start.subtract(_clockTolerance)) && now.isBefore(pause.end) ? pause.end : null;

  static SavedPause? read(SharedPreferences prefs) {
    int? start = prefs.getInt(pausedFromKey);
    int? end = prefs.getInt(pausedUntilKey);
    return start == null || end == null ? null : (start: _fromMilliseconds(start), end: _fromMilliseconds(end));
  }

  static DateTime _fromMilliseconds(int time) => tz.TZDateTime.fromMillisecondsSinceEpoch(KelownaTimezone.location, time);

  static Future<void> load() async => saved.value = read(await SharedPreferences.getInstance());

  static Future<void> pause(AlertPause pause) async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    DateTime now = PrayerAlertSchedulerService.currentTime();
    await prefs.setInt(pausedFromKey, now.millisecondsSinceEpoch);
    await prefs.setInt(pausedUntilKey, pause.endFrom(now).millisecondsSinceEpoch);
    await _apply();
  }

  static Future<void> resume() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove(pausedUntilKey);
    await prefs.remove(pausedFromKey);
    await _apply();
  }

  static Future<void> _apply() async {
    await load();
    unawaited(PrayerAlertSchedulerService.reconcileSchedules(force: true));
  }
}
