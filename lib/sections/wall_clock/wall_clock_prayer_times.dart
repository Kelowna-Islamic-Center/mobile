import "dart:math";

import "package:flutter/material.dart";

import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:kelowna_islamic_center/sections/prayer/prayer_alert_icons.dart";
import "package:kelowna_islamic_center/sections/prayer/times_warning.dart";
import "package:kelowna_islamic_center/sections/wall_clock/moon_phase.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_settings.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_sky.dart";
import "package:kelowna_islamic_center/services/prayer_alert_scheduler_service.dart";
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
  // Why the times aren't right, null if they are
  final String? warning;
  final double unit;
  final bool showIqamah;
  // Shown below or above the prayers if there is room, null hides them
  final MoonPhase? moonPhase;
  final HijriDate? hijriDate;
  final WallClockMoonSize moonSize;
  final bool isSkyAbove;
  // Side of the screen, for the margin
  final bool isOnLeft;
  final WallClockAccent accent;
  final WallClockTextColor textColor;
  // In percent
  final int transparency;
  final VoidCallback? onTitleTap;
  final VoidCallback? onNextPrayerTap;
  final VoidCallback? onSkyTap;
  // Shows the icons to turn the athan and the reminder of each prayer on or off, if set. Called after a change.
  final VoidCallback? onAlertChanged;

  const WallClockPrayerTimes({
    super.key,
    required this.times,
    required this.nextPrayerId,
    required this.is24Hour,
    this.warning,
    required this.unit,
    this.showIqamah = true,
    this.moonPhase,
    this.hijriDate,
    this.moonSize = WallClockMoonSize.large,
    this.isSkyAbove = false,
    this.isOnLeft = true,
    this.accent = WallClockAccent.green,
    this.textColor = WallClockTextColor.gray,
    this.transparency = 0,
    this.onTitleTap,
    this.onNextPrayerTap,
    this.onSkyTap,
    this.onAlertChanged,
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

  // Without a callback, a tap goes on to the screen behind
  Widget _addTap(VoidCallback? onTap, {required String hint, required Widget child}) => onTap == null
      ? child
      : MergeSemantics(
          child: Semantics(
              button: true,
              onTap: onTap,
              onTapHint: hint,
              child: GestureDetector(
                  behavior: HitTestBehavior.opaque, excludeFromSemantics: true, onTap: onTap, child: child)));

  Widget _buildRow(String name, String athan, String iqamah, {TextDirection? timeDirection, Widget? leading}) => Padding(
      padding: EdgeInsets.symmetric(horizontal: unit * 0.8),
      child: Row(spacing: unit * 0.5, children: [
        leading == null
            ? _buildCell(name, flex: 5)
            : Expanded(flex: 5, child: Align(alignment: AlignmentDirectional.centerStart, child: leading)),
        _buildCell(athan, flex: 4, textDirection: timeDirection),
        if (showIqamah) _buildCell(iqamah, flex: 4, textDirection: timeDirection),
      ]));

  // The largest moon gets some of the space between the prayers
  bool get _isCompact => moonSize == WallClockMoonSize.extraLarge && (moonPhase != null || hijriDate != null);

  // Height of a prayer's text when its icons are below it, a bit more than the text without the iqamah needs
  double get _lineHeight => unit * (_isCompact ? 2.55 : 3);

  // Height a prayer needs to have its icons on a second line
  double get _twoLineHeight => _lineHeight + 40;

  // The least that a prayer gets without the icons
  double get _rowHeight => unit * (_isCompact ? 2.9 : 3.4);

  // The icons go below the times, or in their place where the row is too low for a second line
  Widget _addAlertIcons(String id, String name, Widget row) => LayoutBuilder(builder: (context, constraints) {
        double iconSize = max(22, unit * 1.9);
        bool hasSecondLine = constraints.maxHeight >= _twoLineHeight;
        Widget icons = PrayerAlertIcons(
          prayerId: id,
          color: DefaultTextStyle.of(context).style.color,
          iconSize: iconSize,
          height: min(hasSecondLine ? constraints.maxHeight - _lineHeight : constraints.maxHeight, max(48, iconSize + 16)),
          onChanged: onAlertChanged,
        );

        return hasSecondLine
            ? Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [row, icons])
            : Padding(
                padding: EdgeInsetsDirectional.only(start: unit * 0.8),
                child: Row(children: [_buildCell(name, flex: 5), icons]));
      });

  double get _opacity => 1 - transparency / 100;

  Widget _buildPrayer(AppLocalizations l10n, String id) {
    bool isNext = id == nextPrayerId;
    VoidCallback? onTap = isNext ? onNextPrayerTap : null;
    String name = _getName(l10n, id);
    Widget row = MergeSemantics(
        child: Semantics(
            selected: isNext ? true : null,
            button: onTap != null ? true : null,
            onTap: onTap,
            onTapHint: onTap != null ? l10n.wallClockChange : null,
            child: _buildRow(name, _formatTime(times[id]?.athan), _formatTime(times[id]?.iqamah),
                timeDirection: TextDirection.ltr)));
    if (onAlertChanged != null && PrayerAlertSchedulerService.reminderPrayerIds.contains(id)) {
      row = _addAlertIcons(id, name, row);
    }

    return Expanded(
        child: Opacity(
            opacity: _opacity,
            child: !isNext
                ? DefaultTextStyle.merge(style: TextStyle(color: textColor.color), child: row)
                : GestureDetector(
                    // Over the whole row. The icons are in front, and have their own.
                    behavior: onTap != null ? HitTestBehavior.opaque : null,
                    excludeFromSemantics: true,
                    onTap: onTap,
                    child: DecoratedBox(
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(unit * 0.8), gradient: accent.gradient),
                        child: DefaultTextStyle.merge(
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold), child: row)))));
  }

  // What the prayers can spare for the moon and the date
  double _getSkyHeight(double height) {
    // The title row, and the warning with up to three lines
    double prayersHeight = height - unit * (warning != null ? 9.2 : 2.2);
    // Always leaves room for the icons on a large tablet, so that the moon doesn't change its size when they appear.
    // Smaller screens only do so while the icons are shown. One more than needed, against rounding.
    double spareHeight = prayersHeight - (_twoLineHeight + 1) * prayerIds.length;
    return spareHeight >= unit * (_isCompact ? 18 : 14) || onAlertChanged != null ? spareHeight : prayersHeight - _rowHeight * prayerIds.length;
  }

  // "Athan" and "Iqamah". Can be tapped up to the edge of the screen, or up to the moon.
  Widget _buildTitle(AppLocalizations l10n, {required TextStyle style, required double top}) => _addTap(onTitleTap,
      hint: l10n.wallClockChange,
      child: Padding(
          padding: EdgeInsets.only(top: top, bottom: unit * 0.6),
          child: Opacity(
              opacity: _opacity,
              child: DefaultTextStyle.merge(
                  style: style,
                  child: _buildRow("", l10n.athan, l10n.wallClockIqamah,
                      // Comes with the menu, as a sign that there is more behind the title
                      leading: onTitleTap != null && onAlertChanged != null
                          ? Icon(Icons.tune_rounded, size: unit * 1.45, color: style.color)
                          : null)))));

  Widget _buildWarning(String text) => Container(
      margin: EdgeInsets.only(top: unit * 0.6),
      padding: EdgeInsets.symmetric(horizontal: unit * 0.8, vertical: unit * 0.6),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(unit * 0.8), color: TimesWarning.color),
      child: Row(spacing: unit * 0.8, children: [
        Icon(Icons.wifi_off_rounded, size: unit * 2, color: const Color(0xDD000000)),
        Expanded(
            child: Text(text,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: unit * 1.45, height: 1.2, color: const Color(0xDD000000), fontWeight: FontWeight.w600))),
      ]));

  @override
  Widget build(BuildContext context) {
    AppLocalizations l10n = AppLocalizations.of(context)!;
    bool hasSkyAbove = isSkyAbove && (moonPhase != null || hijriDate != null);
    double margin = unit * 2.2;
    TextStyle smallStyle = TextStyle(fontSize: unit * 1.35, color: const Color(0xFFA3A3A3));

    return DefaultTextStyle.merge(
        style: TextStyle(
            // Without the iqamah there is room for larger text
            fontSize: unit * (showIqamah ? 1.8 : 2.3),
            height: 1.1,
            fontFeatures: const [FontFeature.tabularFigures()]),
        child: Padding(
            padding: EdgeInsets.only(left: isOnLeft ? unit * 1.6 : 0, right: isOnLeft ? 0 : unit * 1.6, bottom: margin),
            child: LayoutBuilder(builder: (context, constraints) {
              Widget sky = _addTap(onSkyTap,
                  hint: l10n.wallClockChange,
                  child: WallClockSky(
                      moonPhase: moonPhase,
                      hijriDate: hijriDate,
                      moonSize: moonSize,
                      unit: unit,
                      isAbove: hasSkyAbove,
                      maxHeight: _getSkyHeight(constraints.maxHeight - margin)));

              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (hasSkyAbove) ...[SizedBox(height: margin), sky],
                _buildTitle(l10n, style: smallStyle.copyWith(color: textColor.dimmed), top: hasSkyAbove ? unit * WallClockSky.marginUnits : margin),
                for (String id in prayerIds) _buildPrayer(l10n, id),
                if (warning != null) _buildWarning(warning!),
                if (!hasSkyAbove) sky,
              ]);
            })));
  }
}
