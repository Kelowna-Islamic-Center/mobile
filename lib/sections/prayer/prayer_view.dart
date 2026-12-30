import "dart:async";
import "dart:math";

import "package:flutter/material.dart";
import "package:flutter_timezone/flutter_timezone.dart";
import "package:intl/intl.dart";

import "package:kelowna_islamic_center/sections/alert_pause.dart";
import "package:kelowna_islamic_center/sections/prayer/iftar_countdown.dart";
import "package:kelowna_islamic_center/sections/prayer/prayer_controller.dart";
import "package:kelowna_islamic_center/sections/prayer/prayer_list.dart";
import "package:kelowna_islamic_center/sections/prayer/times_warning.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_prayer_times.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_settings.dart";
import "package:kelowna_islamic_center/theme/theme.dart";
import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:kelowna_islamic_center/services/kelowna_timezone.dart";
import "package:shared_preferences/shared_preferences.dart";

class PrayerView extends StatefulWidget {
  // Replaced in tests
  final DateTime Function() now;
  final Future<Map<String, dynamic>> Function() fetchPrayerTimes;

  const PrayerView({super.key, this.now = KelownaTimezone.now, this.fetchPrayerTimes = PrayerController.fetchPrayerTimes});

  @override
  State<PrayerView> createState() => _PrayerWidgetState();
}

class _PrayerWidgetState extends State<PrayerView> {
  String selectedDay = "today";
  Timer? timer;
  String timeString = "";
  bool? isKelownaTimezone;
  late Future<int> preferredLaunchScreen;
  WallClockSettings settings = const WallClockSettings();
  Map<String, PrayerMinutes> prayerTimes = const {};
  TimesWarning? warning;

  // Lets the lists move between the stacked and side by side layouts without losing their state
  final GlobalKey prayerListsKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    preferredLaunchScreen = getPreferredLaunchScreen();
    _loadTimezoneMatch();
    timer = Timer.periodic(const Duration(seconds: 1), (Timer t) {
      // Off while hidden, e.g. behind the wall clock. Turning on again rebuilds this page.
      if (TickerMode.valuesOf(context).enabled) {
        updateTimeDisplay();
      }
    }); // Realtime Clock timer
  }

  @override
  void dispose() {
    super.dispose();
    timer!.cancel();
  }

  Future<void> _loadTimezoneMatch() async {
    try {
      var timezoneInfo = await FlutterTimezone.getLocalTimezone();
      if (!mounted) {
        return;
      }

      setState(() {
        isKelownaTimezone =
            KelownaTimezone.isBritishColumbiaOrYukon(timezoneInfo.identifier);
      });
    } catch (_) {
      if (!mounted) {
        return;
      }

      setState(() { isKelownaTimezone = null; });
    }
  }

  // Clock and highlight checker update
  void updateTimeDisplay() async {
    String myLocale = Localizations.localeOf(context).languageCode;
    String dateTime = DateFormat.jm(myLocale)
        .addPattern(" - EEE. d MMMM")
        .format(widget.now());
    setState(() {
      timeString = dateTime;
    });
  }

  // Get user preferred launch prayer times screen
  Future<int> getPreferredLaunchScreen() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    settings = WallClockSettings.fromPrefs(prefs); // For the iftar countdown and the correction of the Hijri date
    int launchDefaultIndex = prefs.getInt("launchDefaultIndex") ?? 0;
    return launchDefaultIndex;
  }

  void _onTimesLoaded(Map<String, dynamic>? result) => setState(() {
        prayerTimes = result == null ? const {} : WallClockPrayerTimes.fromItems(result["data"]);
        warning = TimesWarning.check(result, widget.now());
      });

  // The compact versions of the controls below are used beside the prayer list, where height is scarce

  // Top Time Area
  Widget buildTimeArea({bool isCompact = false}) {
    bool isLight = Theme.of(context).brightness == Brightness.light;
    int? iftar = _getIftarMinutes();

    return Container(
        width: double.infinity,
        padding: EdgeInsets.all(isCompact ? 12 : 35),
        decoration: BoxDecoration(
            gradient: isLight ? AppTheme.gradient : null,
            image: const DecorationImage(
                image: AssetImage("assets/images/pattern_bitmap.png"),
                repeat: ImageRepeat.repeat)),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(timeString,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: isCompact ? 18 : 24,
                color: isLight ? Colors.white : null,
              )),
          if (iftar != null)
            Padding(
                padding: EdgeInsets.only(top: isCompact ? 4 : 8),
                child: Text(IftarCountdown.format(AppLocalizations.of(context)!, iftar),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: isCompact ? 18 : 20,
                      fontWeight: FontWeight.bold,
                      color: isLight ? Colors.white : null,
                    ))),
        ]));
  }

  int? _getIftarMinutes() =>
      settings.iftarCountdown.getMinutesLeft(prayerTimes, widget.now(), hijriCorrection: settings.hijriCorrection);

  // Above everything that scrolls or takes a lot of room, so that it's seen at once
  Widget buildTimesWarning(AppLocalizations l10n, {bool isCompact = false}) => Container(
      width: double.infinity,
      margin: isCompact ? const EdgeInsets.all(8) : const EdgeInsets.fromLTRB(15, 15, 15, 0),
      padding: EdgeInsets.symmetric(horizontal: isCompact ? 12 : 15, vertical: isCompact ? 8 : 12),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), color: TimesWarning.color),
      child: Row(children: [
        const Icon(Icons.wifi_off_rounded, color: Colors.black87),
        const SizedBox(width: 12),
        Expanded(
            child: Text(warning!.getText(l10n),
                style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)))
      ]));

  Widget buildDaySelector(AppLocalizations l10n, {bool isCompact = false}) => ListTile(
      contentPadding: isCompact
          ? const EdgeInsetsDirectional.fromSTEB(16, 0, 8, 0)
          : null,
      horizontalTitleGap: isCompact ? 8 : null,
      visualDensity: isCompact ? VisualDensity.compact : null,
      leading: const Icon(Icons.calendar_month_rounded),
      title: Text(l10n.prayerTimesFor,
          style: TextStyle(
              fontWeight: FontWeight.normal, fontSize: isCompact ? 16 : 18)),
      trailing: DropdownButton<String>(
        value: selectedDay,
        onChanged: (String? value) {
          setState(() {
            selectedDay = value!;
          });
        },
        items: [
          DropdownMenuItem(
            value: "today",
            child: Text(l10n.today),
          ),
          DropdownMenuItem(
            value: "tomorrow",
            child: Text(l10n.tomorrow),
          )
        ],
      ));

  Widget buildTimezoneWarning(AppLocalizations l10n, {bool isCompact = false}) => Container(
      margin: EdgeInsets.symmetric(horizontal: isCompact ? 4 : 15),
      child: SizedBox(
          width: double.infinity,
          child: Card(
              color: Theme.of(context).colorScheme.tertiaryContainer,
              child: Container(
                  padding: isCompact
                      ? const EdgeInsets.all(8)
                      : const EdgeInsets.fromLTRB(15, 17, 15, 17),
                  child: Row(children: [
                    const Icon(Icons.warning_amber_rounded),
                    const SizedBox(width: 10),
                    Flexible(
                        child: Text(l10n.kelownaTimezoneWarning,
                            style: const TextStyle(
                                fontWeight: FontWeight.bold)))
                  ])))));

  Widget buildTabBar(AppLocalizations l10n, {bool isCompact = false}) => TabBar(
        tabs: <Widget>[
          Tab(
              icon: isCompact ? null : const Icon(Icons.record_voice_over_rounded),
              text: l10n.iqamahTimes),
          Tab(
            icon: isCompact ? null : const Icon(Icons.mosque_rounded),
            text: l10n.athanTimes,
          ),
        ],
      );

  Widget buildPrayerLists() => TabBarView(key: prayerListsKey, children: [
        PrayerList(
            isAthanTimesActive: false,
            isTodayActive: selectedDay == "today",
            now: widget.now,
            fetchPrayerTimes: widget.fetchPrayerTimes,
            onLoaded: _onTimesLoaded),
        PrayerList(
            isAthanTimesActive: true,
            isTodayActive: selectedDay == "today",
            now: widget.now,
            fetchPrayerTimes: widget.fetchPrayerTimes,
            onLoaded: _onTimesLoaded)
      ]);

  // Rounded sheet with the controls above the prayer list, overlaps the bottom of the time area
  Widget buildSheet(AppLocalizations l10n, {required Widget prayerLists, bool hasNotices = false}) => Container(
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(15), topRight: Radius.circular(15)),
      ),
      transform: Matrix4.translationValues(0, -15, 0),
      child: Column(children: [
        if (hasNotices) ...[
          if (warning != null) buildTimesWarning(l10n),
          const AlertPauseNotice(),
        ],
        Padding(
            padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
            child: buildDaySelector(l10n)),
        if (isKelownaTimezone == false) buildTimezoneWarning(l10n),
        buildTabBar(l10n),
        prayerLists,
      ]));

  // Controls above the prayer list
  Widget buildStackedLayout(AppLocalizations l10n) => Column(children: [
        buildTimeArea(),
        Expanded(
            child: buildSheet(l10n,
                hasNotices: true,
                prayerLists: Expanded(child: buildPrayerLists())))
      ]);

  // Same as the stacked layout, but the controls scroll away to make room for the prayer list.
  // The list is a little shorter than the screen, so the tabs stay visible and can be dragged to scroll back.
  Widget buildScrollingLayout(AppLocalizations l10n, double height) => SingleChildScrollView(
      primary: false,
      child: Column(children: [
        // On top, there may be no room for them below the time area
        if (warning != null) buildTimesWarning(l10n, isCompact: true),
        const AlertPauseNotice(),
        buildTimeArea(),
        buildSheet(l10n,
            prayerLists: SizedBox(
                height: max(120, height - 90), child: buildPrayerLists()))
      ]));

  // Controls beside the prayer list, the tabs always stay visible
  Widget buildSideBySideLayout(AppLocalizations l10n, double width) => Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
                width: (width * 0.42).clamp(280.0, 400.0),
                child: Column(children: [
                  Flexible(
                      child: SingleChildScrollView(
                          primary: false,
                          child: Column(children: [
                            if (warning != null) buildTimesWarning(l10n, isCompact: true),
                            const AlertPauseNotice(),
                            buildTimeArea(isCompact: true),
                            buildDaySelector(l10n, isCompact: true),
                            if (isKelownaTimezone == false)
                              buildTimezoneWarning(l10n, isCompact: true),
                          ]))),
                  buildTabBar(l10n, isCompact: true),
                ])),
            const VerticalDivider(width: 1),
            Expanded(child: buildPrayerLists())
          ]);

  @override
  Widget build(BuildContext context) {
    AppLocalizations l10n = AppLocalizations.of(context)!;

    updateTimeDisplay();

    return Scaffold(
        body: AlertPauseBuilder(builder: (context, pauseEnd) => FutureBuilder<int>(
            future: preferredLaunchScreen,
            builder: (context, snapshot) {
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              return DefaultTabController(
                  initialIndex: snapshot.data!,
                  length: 2,
                  child: LayoutBuilder(builder: (context, constraints) {
                    // Chosen by available space instead of orientation so that split screen works
                    if (constraints.maxWidth >= 560 &&
                        constraints.maxWidth > constraints.maxHeight) {
                      return buildSideBySideLayout(l10n, constraints.maxWidth);
                    }

                    // Height below which the fixed controls would leave too little of the list
                    double textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
                    double minStackedHeight = (480 +
                            (isKelownaTimezone == false ? 80 : 0) +
                            (warning != null ? 80 : 0) +
                            (pauseEnd != null ? 100 : 0) +
                            (_getIftarMinutes() != null ? 32 : 0)) *
                        textScale;

                    return constraints.maxHeight < minStackedHeight
                        ? buildScrollingLayout(l10n, constraints.maxHeight)
                        : buildStackedLayout(l10n);
                  }));
            })));
  }
}
