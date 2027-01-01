import "package:flutter/material.dart";
import "package:intl/intl.dart" show DateFormat;

import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_prayer_times.dart";

// Why the prayer times on the screen aren't those of the server for today
class TimesWarning {
  static const Color color = Color(0xFFFFC94D);

  final bool isMissing;
  final bool isOtherMethod;
  // The day that the times are for, null if unknown
  final DateTime? day;

  const TimesWarning({this.isMissing = false, this.isOtherMethod = false, this.day});

  // Null if the result of PrayerController.fetchPrayerTimes is right for today
  static TimesWarning? check(Map<String, dynamic>? result, DateTime now) {
    if (result == null || WallClockPrayerTimes.fromItems(result["data"]).isEmpty) {
      return const TimesWarning(isMissing: true);
    }
    TimesWarning warning = TimesWarning(isOtherMethod: result["isOtherMethod"], day: result["day"]);
    return !warning.isOtherMethod && DateUtils.isSameDay(warning.day, now) ? null : warning;
  }

  String getText(AppLocalizations l10n) {
    if (isMissing) {
      return l10n.timesMissing;
    }
    if (isOtherMethod) {
      return l10n.timesOfOtherMethod;
    }
    return day == null
        ? l10n.timesOfUnknownDay
        : l10n.timesOfOtherDay((DateFormat.MMMd(l10n.localeName)..useNativeDigits = false).format(day!));
  }
}
