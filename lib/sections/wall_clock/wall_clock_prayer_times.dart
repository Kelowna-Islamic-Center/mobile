import "package:flutter/material.dart";

import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:kelowna_islamic_center/structs/prayer_item.dart";

// Athan and iqamah of one prayer in minutes since midnight, null when unknown
typedef PrayerMinutes = ({int? athan, int? iqamah});

// The prayer times column of the wall clock. All sizes are multiples of [unit].
class WallClockPrayerTimes extends StatelessWidget {
  // Also the order of the rows
  static const List<String> prayerIds = [
    "fajr", "shurooq", "duhr", "asr", "maghrib", "isha", "jumuah",
  ];

  static final RegExp _timePattern = RegExp(
      r"^(\d{1,2}):(\d{2})(?::\d{2})?\s*(?:([ap])\.?\s*m\.?)?$",
      caseSensitive: false);

  final Map<String, PrayerMinutes> times;
  final String? nextPrayerId;
  final bool is24Hour;
  final int daysOld;
  final double unit;

  const WallClockPrayerTimes({
    super.key,
    required this.times,
    required this.nextPrayerId,
    required this.is24Hour,
    required this.daysOld,
    required this.unit,
  });

  // Reads times such as "7:05 AM", null for anything else such as "No Internet"
  static int? parseTime(String time) {
    RegExpMatch? match = _timePattern.firstMatch(time.trim());
    if (match == null) {
      return null;
    }

    int hour = int.parse(match[1]!);
    int minute = int.parse(match[2]!);
    String? period = match[3]?.toLowerCase();
    if (minute > 59 || hour > 23 || (period != null && (hour < 1 || hour > 12))) {
      return null;
    }
    if (period != null) {
      hour = hour % 12 + (period == "p" ? 12 : 0);
    }
    return hour * 60 + minute;
  }

  // Times by prayer id, empty if there isn't a single usable athan time
  static Map<String, PrayerMinutes> fromItems(List<PrayerItem> items) {
    Map<String, PrayerMinutes> times = {
      for (PrayerItem item in items)
        item.id.toLowerCase(): (
          athan: parseTime(item.startTime),
          // There is no iqamah at sunrise
          iqamah: item.id.toLowerCase() == "shurooq" ? null : parseTime(item.iqamahTime),
        ),
    };
    return prayerIds.any((id) => times[id]?.athan != null) ? times : const {};
  }

  // The next prayer by athan time, Fajr once all of today's are over
  static String? findNextPrayer(Map<String, PrayerMinutes> times, DateTime now) {
    if (times.isEmpty) {
      return null;
    }

    String skippedId = now.weekday == DateTime.friday ? "duhr" : "jumuah";
    int nowMinutes = now.hour * 60 + now.minute;
    String nextId = "fajr";
    int? nextMinutes;
    for (String id in prayerIds) {
      int? athan = times[id]?.athan;
      if (id == "shurooq" || id == skippedId || athan == null || athan <= nowMinutes) {
        continue;
      }
      if (nextMinutes == null || athan < nextMinutes) {
        nextId = id;
        nextMinutes = athan;
      }
    }
    return nextId;
  }

  // Name in the app's language only, English names are "Fajr - الفجر"
  static String _getName(AppLocalizations l10n, String id) {
    String name = switch (id) {
      "fajr" => l10n.fajr,
      "shurooq" => l10n.shurooq,
      "duhr" => l10n.duhr,
      "asr" => l10n.asr,
      "maghrib" => l10n.maghrib,
      "isha" => l10n.isha,
      "jumuah" => l10n.jumuah,
      _ => l10n.unknownPrayer,
    };
    return name.split(" - ").first;
  }

  String _formatTime(int? minutes) {
    if (minutes == null) {
      return "–";
    }
    int hour = minutes ~/ 60;
    String hourText = is24Hour ? hour.toString().padLeft(2, "0") : "${(hour + 11) % 12 + 1}";
    return "$hourText:${(minutes % 60).toString().padLeft(2, "0")}";
  }

  // Shrinks rather than wraps, in case a fallback font is wider
  Widget _buildCell(String text, {required int flex, TextDirection? textDirection}) => Expanded(
      flex: flex,
      child: text.isEmpty
          ? const SizedBox()
          : FittedBox(
              fit: BoxFit.scaleDown,
              alignment: flex == 5
                  ? AlignmentDirectional.centerStart
                  : AlignmentDirectional.centerEnd,
              child: Text(text, maxLines: 1, textDirection: textDirection)));

  Widget _buildRow(String name, String athan, String iqamah, {TextDirection? timeDirection}) => Padding(
      padding: EdgeInsets.symmetric(horizontal: unit * 0.8),
      child: Row(spacing: unit * 0.5, children: [
        _buildCell(name, flex: 5),
        _buildCell(athan, flex: 4, textDirection: timeDirection),
        _buildCell(iqamah, flex: 4, textDirection: timeDirection),
      ]));

  Widget _buildPrayer(AppLocalizations l10n, String id) {
    bool isNext = id == nextPrayerId;
    Widget row = _buildRow(_getName(l10n, id), _formatTime(times[id]?.athan), _formatTime(times[id]?.iqamah),
        timeDirection: TextDirection.ltr);

    return Expanded(
        child: MergeSemantics(child: Semantics(
            selected: isNext ? true : null,
            child: DecoratedBox(
                decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(unit * 0.8),
                    gradient: isNext
                        ? const LinearGradient(colors: [
                            Color.fromARGB(255, 20, 128, 60),
                            Color.fromARGB(255, 6, 122, 111),
                          ])
                        : null),
                child: isNext
                    ? DefaultTextStyle.merge(
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                        child: row)
                    : row))));
  }

  @override
  Widget build(BuildContext context) {
    AppLocalizations l10n = AppLocalizations.of(context)!;
    TextStyle smallStyle = TextStyle(fontSize: unit * 1.35, color: const Color(0xFFA3A3A3));

    return DefaultTextStyle.merge(
        style: TextStyle(
            fontSize: unit * 1.8,
            height: 1.1,
            fontFeatures: const [FontFeature.tabularFigures()]),
        child: Padding(
            padding: EdgeInsetsDirectional.fromSTEB(unit * 1.6, unit * 2.2, 0, unit * 2.2),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                  padding: EdgeInsets.only(bottom: unit * 0.6),
                  child: DefaultTextStyle.merge(
                      style: smallStyle,
                      child: _buildRow("", l10n.athan, l10n.wallClockIqamah))),
              for (String id in prayerIds) _buildPrayer(l10n, id),
              if (daysOld > 0)
                Padding(
                    padding: EdgeInsets.fromLTRB(unit * 0.8, unit * 0.6, unit * 0.8, 0),
                    child: Text(l10n.timesOutdatedWarning(daysOld),
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: smallStyle.copyWith(color: const Color(0xFFD9B26A)))),
            ])));
  }
}
