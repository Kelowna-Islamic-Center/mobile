import "dart:async";
import "dart:io";
import "dart:math";

import "package:flutter/material.dart";
import "package:intl/intl.dart" show DateFormat;

import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:kelowna_islamic_center/sections/alert_pause.dart";
import "package:kelowna_islamic_center/sections/prayer/iftar_countdown.dart";
import "package:kelowna_islamic_center/sections/prayer/prayer_controller.dart";
import "package:kelowna_islamic_center/sections/prayer/times_warning.dart";
import "package:kelowna_islamic_center/sections/wall_clock/flip_card.dart";
import "package:kelowna_islamic_center/sections/wall_clock/moon_phase.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_prayer_times.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_settings.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_sky.dart";
import "package:kelowna_islamic_center/services/kelowna_timezone.dart";

// Full screen flip clock with the prayer times beside it, made to be read from across a room.
class WallClockView extends StatefulWidget {
  final WallClockSettings settings;
  // Covered at the bottom of the screen, the lines below the clock stay above it
  final double menuHeight;
  // Shows the alert icons of each prayer, if set. Called after a change.
  final VoidCallback? onAlertChanged;
  // Each minute, and after the prayer times were loaded
  final ValueChanged<Map<String, PrayerMinutes>>? onTimesChanged;
  // Taps on the parts of the clock, all others go on to the screen behind
  final VoidCallback? onClockTap;
  final VoidCallback? onTitleTap;
  final VoidCallback? onNextPrayerTap;
  final VoidCallback? onSkyTap;

  // Replaced in tests
  final DateTime Function() now;
  final Future<Map<String, dynamic>> Function() fetchPrayerTimes;

  const WallClockView({
    super.key,
    required this.settings,
    this.menuHeight = 0,
    this.onAlertChanged,
    this.onTimesChanged,
    this.onClockTap,
    this.onTitleTap,
    this.onNextPrayerTap,
    this.onSkyTap,
    this.now = KelownaTimezone.now,
    this.fetchPrayerTimes = PrayerController.fetchPrayerTimes,
  });

  @override
  State<WallClockView> createState() => _WallClockViewState();
}

class _WallClockViewState extends State<WallClockView> with WidgetsBindingObserver {
  static const Duration _retryInterval = Duration(minutes: 15);
  // Height of the line below the clock, with the space between them
  static const double _iftarUnits = 5;

  Timer? _timer;

  // Changes every second, but only the seconds text listens to it. The rest is rebuilt each minute.
  late final ValueNotifier<DateTime> _time = ValueNotifier<DateTime>(widget.now());

  // Whether a changed hour or minute flips in the next build, only true for the passing of time
  bool _isFlipAllowed = false;

  Map<String, PrayerMinutes> _prayerTimes = const {};
  // The last one with usable times
  Map<String, dynamic>? _result;
  TimesWarning? _warning;
  int _requestCount = 0;
  bool _isRetryNeeded = true; // Until a request returns up to date times
  late DateTime _lastRequest;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scheduleTick();
    unawaited(_loadPrayerTimes());
  }

  @override
  void didUpdateWidget(WallClockView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _isFlipAllowed = false;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _isFlipAllowed = false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Show the right time at once, and try again soon as the connection may be back
      _tick(isFlipAllowed: false);
      _refreshPrayerTimes(retryInterval: const Duration(minutes: 1));
    } else if (state != AppLifecycleState.inactive) {
      _timer?.cancel();
    } else if (_timer?.isActive != true) {
      // Visible again, but not focused, such as in split screen
      _tick(isFlipAllowed: false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _time.dispose();
    super.dispose();
  }

  static DateTime _dayOf(DateTime time) => DateTime.utc(time.year, time.month, time.day);

  // Aims at the start of the next second each time, so that delays don't add up
  void _scheduleTick() {
    _timer?.cancel();
    _timer = Timer(Duration(milliseconds: 1000 - widget.now().millisecond), _tick);
  }

  void _tick({bool isFlipAllowed = true}) {
    DateTime now = widget.now();
    DateTime last = _time.value;
    _time.value = now;
    _scheduleTick();

    if (now.minute != last.minute || now.hour != last.hour || _dayOf(now) != _dayOf(last)) {
      setState(() => _isFlipAllowed = isFlipAllowed);
      widget.onTimesChanged?.call(_prayerTimes);
      _refreshPrayerTimes();
    }
  }

  // Loads the times again on a new day, or every now and then while they are missing or outdated
  void _refreshPrayerTimes({Duration retryInterval = _retryInterval}) {
    DateTime now = widget.now();
    if (KelownaTimezone.isServerMidnight(now)) {
      return;
    }

    bool isNewDay = KelownaTimezone.isNewDay(_lastRequest, now);
    if (isNewDay || (_isRetryNeeded && now.difference(_lastRequest).abs() >= retryInterval)) {
      unawaited(_loadPrayerTimes());
    }
  }

  Future<void> _loadPrayerTimes() async {
    int request = ++_requestCount;
    _lastRequest = widget.now();

    Map<String, PrayerMinutes> times = const {};
    Map<String, dynamic>? result;
    bool isUpToDate = false;
    try {
      result = await widget.fetchPrayerTimes();
      times = WallClockPrayerTimes.fromItems(result["data"]);
      isUpToDate = times.isNotEmpty && result["timeStampDiff"] == 0;
    } catch (_) {
      // Handled like missing times below
    }

    // Only the latest request counts, an older one may return the times of an earlier day
    if (!mounted || request != _requestCount) {
      return;
    }

    _isRetryNeeded = !isUpToDate;
    setState(() {
      if (times.isNotEmpty) {
        _prayerTimes = times;
        _result = result;
      }
      // The last good times stay, but may be those of an earlier day by now
      _warning = TimesWarning.check(_result, widget.now());
    });
    widget.onTimesChanged?.call(_prayerTimes);
  }

  // Moves the picture by a step each minute, through all places of a 5 by 5 grid, against burn-in
  Offset _getShift(DateTime now, double unit) {
    int minutes = now.millisecondsSinceEpoch ~/ Duration.millisecondsPerMinute;
    int wave(int step) => (step % 8 - 4).abs() - 2; // 2, 1, 0, -1, -2, -1, 0, 1
    // Always less than the margins around the content
    return Offset(wave(minutes).toDouble(), wave(minutes ~/ 4).toDouble()) * min(2, unit / 2);
  }

  static String _twoDigits(int number) => number.toString().padLeft(2, "0");

  // Always with Western digits, like the clock
  static String _format(DateFormat format, DateTime time) =>
      (format..useNativeDigits = false).format(time);

  Widget _buildCardText(String text, double size, {FontWeight? fontWeight}) => Text(text,
      maxLines: 1,
      // Of the language, unlike the order of the cards. Otherwise the day is on the wrong side in Arabic.
      textDirection: Directionality.of(context),
      softWrap: false,
      style: TextStyle(
          fontSize: size,
          height: 1,
          color: widget.settings.clockTextColor.color,
          fontWeight: fontWeight,
          fontFeatures: const [FontFeature.tabularFigures()]));

  Widget _buildCard({
    required String value,
    required double unit,
    required double scale,
    String? title,
    Widget? bottomLeft,
    Widget? bottomRight,
  }) {
    double cardUnit = unit * scale;
    return Stack(children: [
      FlipCard(
          value: value,
          width: cardUnit * FlipCard.widthUnits,
          color: widget.settings.cardColor.color.withValues(alpha: 1 - widget.settings.cardTransparency / 100),
          textColor: widget.settings.clockTextColor.forDigits,
          isAnimated: _isFlipAllowed && !MediaQuery.disableAnimationsOf(context)),
      if (title != null)
        Positioned(
            top: cardUnit * 1.7,
            left: 0,
            right: 0,
            child: Center(child: _buildCardText(title, max(unit * 1.6, cardUnit * 1.9)))),
      if (bottomLeft != null)
        Positioned(bottom: cardUnit * 1.8, left: cardUnit * 2.4, child: bottomLeft),
      if (bottomRight != null)
        Positioned(bottom: cardUnit * 1.8, right: cardUnit * 2.4, child: bottomRight),
    ]);
  }

  Widget _buildClock(DateTime now, {required bool is24Hour, required double unit, required double scale}) {
    String locale = Localizations.localeOf(context).toString();
    bool showDate = widget.settings.showDate;
    double cardUnit = unit * scale;
    String date = _format(DateFormat.MMMMd(locale), now);
    String weekday = _format(DateFormat.EEEE(locale), now);
    String time = _format(is24Hour ? DateFormat.Hm(locale) : DateFormat.jm(locale), now);

    return Semantics(
        container: true,
        excludeSemantics: true,
        label: showDate ? "$time, $weekday, $date" : time,
        button: widget.onClockTap != null ? true : null,
        onTap: widget.onClockTap,
        onTapHint: widget.onClockTap != null ? AppLocalizations.of(context)!.wallClockChange : null,
        child: GestureDetector(
          behavior: widget.onClockTap != null ? HitTestBehavior.opaque : null,
          onTap: widget.onClockTap,
          // The hour is on the left in every language
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Row(mainAxisSize: MainAxisSize.min, spacing: cardUnit * 2, children: [
              _buildCard(
                  value: is24Hour ? _twoDigits(now.hour) : "${(now.hour + 11) % 12 + 1}",
                  unit: unit,
                  scale: scale,
                  title: showDate ? date : null,
                  bottomLeft: is24Hour
                      ? null
                      : _buildCardText(_format(DateFormat("a", locale), now),
                          max(unit * 1.7, cardUnit * 2.2),
                          fontWeight: FontWeight.w600)),
              _buildCard(
                  value: _twoDigits(now.minute),
                  unit: unit,
                  scale: scale,
                  title: showDate ? weekday : null,
                  bottomRight: widget.settings.showSeconds
                      ? RepaintBoundary(
                          child: ValueListenableBuilder<DateTime>(
                              valueListenable: _time,
                              builder: (context, time, child) => _buildCardText(
                                  _twoDigits(time.second),
                                  max(unit * 1.9, cardUnit * 2.7),
                                  fontWeight: FontWeight.w600)))
                      : null),
            ]))));
  }

  Widget _buildIftar(int minutes, {required double unit}) => Container(
      height: unit * _iftarUnits,
      padding: EdgeInsets.only(top: unit * 1.4),
      child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(IftarCountdown.format(AppLocalizations.of(context)!, minutes),
              maxLines: 1,
              style: TextStyle(
                  fontSize: unit * 2.6,
                  color: widget.settings.clockTextColor.color,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()]))));

  Widget _buildContent(BuildContext context, BoxConstraints constraints) {
    DateTime now = _time.value;
    double width = constraints.maxWidth;
    double height = constraints.maxHeight;
    bool is24Hour = switch (widget.settings.timeFormat) {
      WallClockTimeFormat.h24 => true,
      WallClockTimeFormat.h12 => false,
      WallClockTimeFormat.phone => MediaQuery.alwaysUse24HourFormatOf(context),
    };

    // One percent of the width, less only in windows too low for the prayer times
    double unit = min(width / 100, height / 30);
    double margin = unit * 2.2;
    // The cards keep their shape, so either the width or the height limits them
    double fit = min((width * 0.75 - margin * 2) / (unit * (FlipCard.widthUnits * 2 + 2)),
        (height - margin * 2) / (unit * FlipCard.heightUnits));
    double scale = fit * widget.settings.size.scale;

    int? iftar = widget.settings.iftarCountdown.getMinutesLeft(_prayerTimes, now, hijriCorrection: widget.settings.hijriCorrection);

    bool isOnLeft = widget.settings.side.resolve(Directionality.of(context)) == WallClockSide.left;

    return Transform.translate(
        offset: _getShift(now, unit),
        child: Row(
            textDirection: isOnLeft ? TextDirection.ltr : TextDirection.rtl,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
          SizedBox(
              width: width * 0.25,
              child: WallClockPrayerTimes(
                  times: _prayerTimes,
                  nextPrayerId: WallClockPrayerTimes.findNextPrayer(_prayerTimes, now),
                  is24Hour: is24Hour,
                  warning: _warning?.getText(AppLocalizations.of(context)!),
                  unit: unit,
                  showIqamah: widget.settings.showIqamah,
                  moonPhase: widget.settings.showMoon ? MoonPhase.at(now) : null,
                  hijriDate: widget.settings.showHijriDate
                      ? WallClockSky.getHijriDate(now,
                          maghrib: _prayerTimes["maghrib"]?.athan, correction: widget.settings.hijriCorrection)
                      : null,
                  moonSize: widget.settings.moonSize,
                  isSkyAbove: widget.settings.skyPosition == WallClockSkyPosition.above,
                  isOnLeft: isOnLeft,
                  accent: widget.settings.accent,
                  textColor: widget.settings.textColor,
                  transparency: widget.settings.timesTransparency,
                  onTitleTap: widget.onTitleTap,
                  onNextPrayerTap: widget.onNextPrayerTap,
                  onSkyTap: widget.onSkyTap,
                  onAlertChanged: widget.onAlertChanged)),
          Expanded(
              child: AlertPauseBuilder(builder: (context, pauseEnd) {
            double linesHeight = (iftar != null ? _iftarUnits : 0) + (pauseEnd != null ? WallClockPauseLine.heightUnits : 0);
            double covered = linesHeight == 0 ? 0 : max(0, widget.menuHeight - MediaQuery.paddingOf(context).bottom);
            return Padding(
                padding: EdgeInsets.only(bottom: covered),
                child: Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
              _buildClock(now,
                  is24Hour: is24Hour,
                  unit: unit,
                  // Only a clock that would fill the height gets smaller for the lines below it
                  scale: linesHeight == 0 ? scale : min(scale, max(0.1, ((height - covered - margin * 2) / unit - linesHeight) / FlipCard.heightUnits))),
              if (iftar != null) _buildIftar(iftar, unit: unit),
              if (pauseEnd != null) WallClockPauseLine(end: pauseEnd, unit: unit, is24Hour: is24Hour),
            ])));
          })),
        ]));
  }

  Widget _buildBackground() {
    if (widget.settings.background == WallClockBackground.black) {
      return const ColoredBox(color: Colors.black);
    }

    const Widget defaultPicture = Image(
        image: AssetImage("assets/images/welcome_back.jpg"),
        fit: BoxFit.cover,
        alignment: Alignment(0, 0.2),
        excludeFromSemantics: true);
    bool isCustom = widget.settings.background == WallClockBackground.custom && widget.settings.imagePath.isNotEmpty;
    // Large enough for the screen either way up. A photo in full size would take a lot of memory.
    int size = (MediaQuery.sizeOf(context).longestSide * MediaQuery.devicePixelRatioOf(context)).ceil();

    return RepaintBoundary(
        child: DecoratedBox(
            position: DecorationPosition.foreground,
            // Dimmed to keep the times readable
            decoration: const BoxDecoration(color: Color(0xAA000000)),
            child: ColoredBox(
                color: Colors.black,
                child: !isCustom
                    ? defaultPicture
                    : Image(
                        image: ResizeImage(FileImage(File(widget.settings.imagePath)),
                            width: size, height: size, policy: ResizeImagePolicy.fit),
                        fit: BoxFit.cover,
                        excludeFromSemantics: true,
                        gaplessPlayback: true,
                        errorBuilder: (context, error, stackTrace) => defaultPicture))));
  }

  @override
  Widget build(BuildContext context) => MediaQuery(
      // The sizes come from the screen, so the text settings of the device don't apply
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling, boldText: false),
      child: DefaultTextStyle(
          style: Theme.of(context).textTheme.bodyMedium!.copyWith(
              color: const Color(0xFFD6D6D6),
              letterSpacing: 0,
              decoration: TextDecoration.none),
          child: Stack(fit: StackFit.expand, children: [
            _buildBackground(),
            Padding(
                padding: MediaQuery.paddingOf(context),
                child: LayoutBuilder(builder: _buildContent)),
          ])));
}
