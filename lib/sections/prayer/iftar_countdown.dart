import "package:shared_preferences/shared_preferences.dart";

import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_prayer_times.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_sky.dart";

// When to show the time left until iftar, on the prayer screen and on the wall clock. Saved by name.
enum IftarCountdown {
  off, ramadan, always;

  static const String settingKey = "iftarCountdown";
  static const int _ramadan = 9;

  static IftarCountdown fromPrefs(SharedPreferences prefs) => values.asNameMap()[prefs.getString(settingKey)] ?? ramadan;

  // Minutes until today's Maghrib, counted from Fajr on. Null when there is nothing to show.
  int? getMinutesLeft(Map<String, PrayerMinutes> times, DateTime now, {required int hijriCorrection}) {
    int? fajr = times["fajr"]?.athan;
    int? maghrib = times["maghrib"]?.athan;
    int minutes = now.hour * 60 + now.minute;
    if (this == off || fajr == null || maghrib == null || minutes < fajr || minutes >= maghrib) {
      return null;
    }
    if (this == ramadan && WallClockSky.getHijriDate(now, maghrib: maghrib, correction: hijriCorrection)?.month != _ramadan) {
      return null;
    }
    return maghrib - minutes;
  }

  static String format(AppLocalizations l10n, int minutes) => l10n.iftarIn(minutes < 60
      ? l10n.countdownMinutes(minutes.toString())
      : l10n.countdownHours((minutes ~/ 60).toString(), (minutes % 60).toString()));
}
