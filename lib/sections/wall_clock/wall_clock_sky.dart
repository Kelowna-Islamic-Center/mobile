import "dart:math";

import "package:flutter/material.dart";
import "package:hijri/hijri_calendar.dart";

import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:kelowna_islamic_center/sections/wall_clock/moon_phase.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_settings.dart";

typedef HijriDate = ({int year, int month, int day});

// The moon and the Hijri date below or above the prayer times of the wall clock. All sizes are multiples of [unit].
class WallClockSky extends StatelessWidget {
  static const double _minMoonUnits = 5;
  static const double _dateUnits = 2.8;
  static const double _nameUnits = 2;
  // Between the prayer times and this
  static const double marginUnits = 1;

  // Null hides either of them
  final MoonPhase? moonPhase;
  final HijriDate? hijriDate;
  final WallClockMoonSize moonSize;
  final double unit;
  // What the prayer times can spare. The moon shrinks to fit, then its name and the moon itself are left out.
  final double maxHeight;
  // Above the prayer times, their title brings the space between them
  final bool isAbove;

  const WallClockSky({
    super.key,
    required this.moonPhase,
    required this.hijriDate,
    required this.unit,
    required this.maxHeight,
    this.moonSize = WallClockMoonSize.large,
    this.isAbove = false,
  });

  // The date in the Umm al-Qura calendar, moved by the user's correction. The next day begins at Maghrib, given in minutes since
  // midnight, or at midnight if that is unknown. Null outside the years the calendar covers, e.g. when the device's clock is wrong.
  static HijriDate? getHijriDate(DateTime now, {required int? maghrib, int correction = 0}) {
    bool isAfterMaghrib = maghrib != null && now.hour * 60 + now.minute >= maghrib;
    DateTime day = DateTime.utc(now.year, now.month, now.day + correction + (isAfterMaghrib ? 1 : 0));
    try {
      HijriCalendar date = HijriCalendar.fromDate(day);
      return (year: date.hYear, month: date.hMonth, day: date.hDay);
    } catch (_) {
      return null;
    }
  }

  Widget _buildText(String text, {required double units, required double fontUnits, Color? color, FontWeight? fontWeight}) => SizedBox(
      height: unit * units,
      child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(text, maxLines: 1, style: TextStyle(fontSize: unit * fontUnits, color: color, fontWeight: fontWeight))));

  @override
  Widget build(BuildContext context) {
    AppLocalizations l10n = AppLocalizations.of(context)!;
    double dateUnits = _dateUnits * moonSize.textScale;
    double nameUnits = _nameUnits * moonSize.textScale;
    double available = maxHeight / unit - marginUnits;
    bool showDate = hijriDate != null && available >= dateUnits;
    double moonSpace = available - (showDate ? dateUnits : 0);
    bool showMoon = moonPhase != null && moonSpace >= _minMoonUnits;
    bool showName = showMoon && moonSpace >= _minMoonUnits + nameUnits;
    if (!showDate && !showMoon) {
      return const SizedBox();
    }

    return Padding(
        padding: EdgeInsets.only(top: isAbove ? 0 : unit * marginUnits),
        child: MergeSemantics(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (showMoon)
            Semantics(
                // Read out here, so that it isn't lost along with the text
                label: moonPhase!.getName(l10n),
                child: MoonPicture(
                    phase: moonPhase!, size: unit * min(moonSize.units, moonSpace - (showName ? nameUnits : 0)))),
          if (showDate)
            _buildText(l10n.hijriDate(hijriDate!.day.toString(), l10n.hijriMonth(hijriDate!.month.toString()), hijriDate!.year.toString()),
                units: dateUnits, fontUnits: 1.9 * moonSize.textScale, fontWeight: FontWeight.w600),
          if (showName)
            ExcludeSemantics(
                child: _buildText(moonPhase!.getName(l10n), units: nameUnits, fontUnits: 1.35 * moonSize.textScale, color: const Color(0xFFA3A3A3))),
        ])));
  }
}
