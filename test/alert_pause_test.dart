import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:intl/date_symbol_data_local.dart";
import "package:intl/intl.dart";
import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:kelowna_islamic_center/sections/alert_pause.dart";
import "package:kelowna_islamic_center/sections/home_screen_view.dart";
import "package:kelowna_islamic_center/sections/prayer/prayer_view.dart";
import "package:kelowna_islamic_center/sections/wall_clock/flip_card.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_settings.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_view.dart";
import "package:kelowna_islamic_center/services/alert_pause_service.dart";
import "package:kelowna_islamic_center/services/kelowna_timezone.dart";
import "package:kelowna_islamic_center/services/prayer_alert_scheduler_service.dart";
import "package:shared_preferences/shared_preferences.dart";
import "package:timezone/timezone.dart" as tz;

void main() {
  tz.TZDateTime time(int day, int hour, [int minute = 0]) => tz.TZDateTime(KelownaTimezone.location, 2035, 12, day, hour, minute);

  setUpAll(() => initializeDateFormatting());
  tearDown(() {
    PrayerAlertSchedulerService.currentTime = KelownaTimezone.now;
    AlertPauseService.saved.value = null;
  });

  // The clock of the scheduler passes together with the time of the test
  Future<void> pump(
    WidgetTester tester,
    Widget page, {
    required tz.TZDateTime now,
    tz.TZDateTime? pausedUntil,
    tz.TZDateTime? pausedFrom,
    Size size = const Size(360, 740),
    Locale locale = const Locale("en"),
    double textScale = 1,
  }) async {
    DateTime start = tester.binding.clock.now();
    PrayerAlertSchedulerService.currentTime = () => now.add(tester.binding.clock.now().difference(start));
    // Times cached today, so that nothing is requested from the network
    List<String> times = [
      for (String id in ["fajr", "shurooq", "duhr", "asr", "maghrib", "isha", "jumuah"])
        '{"id":"$id", "start":"1:00 PM", "iqamah":"1:15 PM"}'
    ];
    SharedPreferences.setMockInitialValues({
      "prayerTimeStamp": DateFormat("yyyy-MM-dd").format(KelownaTimezone.now()),
      "prayerTimes": times,
      "prayerTimesNextDay": times,
      "launchDefaultIndex": 0,
      if (pausedUntil != null) ...{
        AlertPauseService.pausedFromKey: (pausedFrom ?? now).millisecondsSinceEpoch,
        AlertPauseService.pausedUntilKey: pausedUntil.millisecondsSinceEpoch,
      },
    });
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel("flutter_timezone"), (call) async => {"identifier": "America/Vancouver"});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      key: UniqueKey(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: locale,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: page,
    ));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
  }

  Finder text(String text) => find.byWidgetPredicate(
      (widget) => widget is Text && (widget.data ?? "").replaceAll(RegExp("[\u202f\u00a0]"), " ") == text);

  testWidgets("the notice says until when, and goes away by itself", (tester) async {
    Future<void> show(tz.TZDateTime now, tz.TZDateTime? end, {tz.TZDateTime? start}) =>
        pump(tester, const Scaffold(body: AlertPauseNotice()), now: now, pausedUntil: end, pausedFrom: start);

    await show(time(11, 5), null);
    expect(find.byType(Card), findsNothing);
    await show(time(11, 5), time(11, 4, 59));
    expect(find.byType(Card), findsNothing);
    await show(time(11, 5), time(12, 0));
    expect(text("Alerts paused until midnight"), findsOneWidget);
    await show(time(11, 5), time(14, 5));
    expect(text("Alerts paused until Fri, Dec 14, 5:00 AM"), findsOneWidget);
    // Set while the clock was wrong
    await show(time(11, 5), time(11, 6), start: time(11, 5, 11));
    expect(find.byType(Card), findsNothing);
    // Its time comes while the page is open
    await tester.pump(const Duration(minutes: 1));
    await tester.pump();
    expect(find.byType(Card), findsOneWidget);
    // Not the midnight that comes next
    await show(time(11, 0), time(14, 0));
    expect(text("Alerts paused until Fri, Dec 14, 12:00 AM"), findsOneWidget);

    await show(time(11, 14), time(11, 15));
    expect(text("Alerts paused until 3:00 PM"), findsOneWidget);
    await tester.pump(const Duration(minutes: 59, seconds: 50));
    expect(find.byType(Card), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    await tester.pump();
    expect(find.byType(Card), findsNothing);
  });

  testWidgets("can be started and ended, and shows everywhere at once", (tester) async {
    await pump(tester, const Scaffold(body: Column(children: [AlertPauseNotice(), AlertPauseChoices()])), now: time(11, 14, 20).add(const Duration(seconds: 42)));
    SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(find.text("Resume now"), findsNothing);

    await tester.tap(find.text("1 hour"));
    await tester.pump();
    await tester.pump();
    expect(prefs.getInt(AlertPauseService.pausedFromKey), closeTo(time(11, 14, 20).millisecondsSinceEpoch + 42000, 2000));
    expect(prefs.getInt(AlertPauseService.pausedUntilKey), time(11, 15, 20).millisecondsSinceEpoch);
    expect(text("Alerts paused until 3:20 PM"), findsNWidgets(2));

    // Another choice replaces it
    await tester.tap(find.text("Until tomorrow"));
    await tester.pump();
    await tester.pump();
    expect(text("Alerts paused until midnight"), findsNWidgets(2));

    await tester.tap(find.widgetWithText(TextButton, "Resume now"));
    await tester.pump();
    await tester.pump();
    expect(prefs.getInt(AlertPauseService.pausedUntilKey), isNull);
    expect(prefs.getInt(AlertPauseService.pausedFromKey), isNull);
    expect(find.textContaining("Alerts paused"), findsNothing);
  });

  testWidgets("shows on the main screen without scrolling, in every layout", (tester) async {
    for (Locale locale in AppLocalizations.supportedLocales) {
      // The letters of the test font are about twice as wide as real ones, so this stands for a larger text
      for ((Size, double) layout in const [
        (Size(320, 640), 1), (Size(360, 740), 1.3), (Size(740, 360), 1.3), (Size(360, 300), 1), (Size(1280, 800), 1.3),
      ]) {
        await pump(tester, const PrayerView(),
            now: time(11, 14), pausedUntil: time(18, 14), size: layout.$1, locale: locale, textScale: layout.$2);
        expect(find.byIcon(Icons.notifications_paused_rounded).hitTestable(), findsOneWidget, reason: "$locale $layout");
        expect(find.byType(TabBarView), findsOneWidget);
        expect(tester.takeException(), isNull, reason: "$locale $layout");
      }
    }
  });

  testWidgets("shows below the clock on the wall, without covering it", (tester) async {
    for (Locale locale in AppLocalizations.supportedLocales) {
      for (Size size in const [Size(560, 300), Size(740, 360), Size(1280, 800), Size(1480, 924)]) {
        Widget clock(tz.TZDateTime now) => WallClockView(
              settings: const WallClockSettings(size: WallClockSize.large, timeFormat: WallClockTimeFormat.h24),
              now: () => now,
              fetchPrayerTimes: () async => {"timeStampDiff": 0, "daysOld": 0, "data": const []},
            );

        await pump(tester, clock(time(11, 14)), now: time(11, 14), size: size, locale: locale);
        await pump(tester, clock(time(11, 14)), now: time(11, 14), pausedUntil: time(11, 15), size: size, locale: locale);
        Rect icon = tester.getRect(find.byIcon(Icons.notifications_paused_rounded));
        expect(icon.bottom, lessThan(size.height));
        for (Element card in find.byType(FlipCard).evaluate()) {
          expect(tester.getRect(find.byWidget(card.widget)).bottom, lessThanOrEqualTo(icon.top), reason: "$locale $size");
        }
        // The time as on the clock
        expect(find.textContaining("15:00"), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets("the menu of the wall clock doesn't cover the line", (tester) async {
    for (Locale locale in AppLocalizations.supportedLocales) {
      for (Size size in const [Size(740, 360), Size(1280, 800)]) {
        for (bool isPaused in const [false, true]) {
          await pump(tester,
              WallClockScreen(
                  settings: const WallClockSettings(isEnabled: true, size: WallClockSize.large), onTabSelected: (_) {}, onSettingsChanged: () {}),
              now: time(11, 14), pausedUntil: isPaused ? time(14, 14) : null, size: size, locale: locale);
          Rect clock = tester.getRect(find.byType(FlipCard).first);
          await tester.tapAt(Offset(size.width * 0.6, size.height - 2));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));

          Rect menu = tester.getRect(
              find.ancestor(of: find.text(lookupAppLocalizations(locale).pauseAlerts), matching: find.byType(Material)).first);
          expect(menu.bottom, size.height);
          if (isPaused) {
            Rect line = tester.getRect(find.descendant(of: find.byType(WallClockPauseLine), matching: find.byType(Row)));
            expect(line.bottom, lessThanOrEqualTo(menu.top), reason: "$locale $size");
            expect(line.top, greaterThan(tester.getRect(find.byType(FlipCard).first).bottom), reason: "$locale $size");
          } else {
            expect(tester.getRect(find.byType(FlipCard).first), clock, reason: "$locale $size");
          }
          expect(tester.takeException(), isNull);
        }
      }
    }
  });

  testWidgets("can be started from the menu of the wall clock", (tester) async {
    await pump(tester,
        WallClockScreen(settings: const WallClockSettings(isEnabled: true), onTabSelected: (_) => fail("no tab"), onSettingsChanged: () {}),
        now: time(11, 14), size: const Size(1280, 800));
    await tester.tapAt(const Offset(760, 790));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text("Pause alerts"));
    await tester.pump();
    await tester.tap(find.text("3 days"));
    await tester.pump();
    await tester.pump();
    expect(find.byType(AlertPauseChoices), findsNothing);
    expect(text("Alerts paused until Fri, Dec 14, 14:00"), findsNothing);
    expect(find.textContaining("Alerts paused until Fri, Dec 14"), findsOneWidget);
  });
}
