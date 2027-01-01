import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:intl/date_symbol_data_local.dart";
import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:kelowna_islamic_center/sections/alert_pause.dart";
import "package:kelowna_islamic_center/sections/prayer/iftar_countdown.dart";
import "package:kelowna_islamic_center/sections/prayer/prayer_view.dart";
import "package:kelowna_islamic_center/sections/wall_clock/flip_card.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_settings.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_view.dart";
import "package:kelowna_islamic_center/services/alert_pause_service.dart";
import "package:kelowna_islamic_center/services/kelowna_timezone.dart";
import "package:kelowna_islamic_center/services/prayer_alert_scheduler_service.dart";
import "package:kelowna_islamic_center/structs/prayer_item.dart";
import "package:shared_preferences/shared_preferences.dart";
import "package:timezone/timezone.dart" as tz;

// The warning about the times, the pause of the alerts, the iftar countdown and the other time zone together
void main() {
  // In Ramadan
  tz.TZDateTime now = tz.TZDateTime(KelownaTimezone.location, 2027, 2, 10, 15, 16);

  setUpAll(() async {
    await initializeDateFormatting();
    // The letters of the test font are about twice as wide as real ones
    await (FontLoader("Roboto")..addFont(rootBundle.load("assets/fonts/inter.ttf"))).load();
  });
  setUp(() => PrayerAlertSchedulerService.currentTime = () => now);
  tearDown(() {
    PrayerAlertSchedulerService.currentTime = KelownaTimezone.now;
    AlertPauseService.saved.value = null;
  });

  Future<Map<String, dynamic>> fetch({required bool isOld}) async => {
        "timeStampDiff": 0,
        "day": DateTime(2027, 2, isOld ? 8 : 10),
        "isOtherMethod": false,
        "data": [
          for ((String, String) prayer in const [
            ("fajr", "5:50 AM"), ("shurooq", "7:20 AM"), ("duhr", "12:15 PM"), ("asr", "2:50 PM"),
            ("maghrib", "5:26 PM"), ("isha", "6:50 PM"), ("Jumuah", "12:30 PM"),
          ])
            PrayerItem(id: prayer.$1, startTime: prayer.$2, iqamahTime: prayer.$2)
        ],
      };

  Future<void> pump(WidgetTester tester, Widget page,
      {required Size size, required Locale locale, double textScale = 1, bool isPaused = true, String timezone = "America/Toronto"}) async {
    SharedPreferences.setMockInitialValues({
      if (isPaused) ...{
        AlertPauseService.pausedFromKey: now.millisecondsSinceEpoch,
        AlertPauseService.pausedUntilKey: now.add(const Duration(days: 7)).millisecondsSinceEpoch,
      },
    });
    AlertPauseService.saved.value = null;
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel("flutter_timezone"), (call) async => {"identifier": timezone});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        key: UniqueKey(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        builder: (context, child) =>
            MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)), child: child!),
        home: Scaffold(body: page)));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
  }

  void expectApart(WidgetTester tester, Map<String, Finder> finders, {required Rect within, required String reason}) {
    Map<String, Rect> rects = {for (MapEntry<String, Finder> entry in finders.entries) entry.key: tester.getRect(entry.value)};
    for (MapEntry<String, Rect> a in rects.entries) {
      expect(within.contains(a.value.topLeft) && within.contains(a.value.bottomRight), isTrue, reason: "${a.key} ${a.value} $reason");
      for (MapEntry<String, Rect> b in rects.entries) {
        expect(a.key != b.key && a.value.overlaps(b.value), isFalse, reason: "${a.key} ${b.key} $reason");
      }
    }
  }

  testWidgets("all fit on the prayer screen, the warning first and then the pause", (tester) async {
    for (Locale locale in AppLocalizations.supportedLocales) {
      AppLocalizations l10n = lookupAppLocalizations(locale);
      for (Size size in const [Size(320, 640), Size(360, 740), Size(360, 900), Size(640, 320), Size(740, 360), Size(1280, 744)]) {
        for (double textScale in const [1, 1.5]) {
          String reason = "$locale $size $textScale";
          await pump(tester, PrayerView(now: () => now, fetchPrayerTimes: () => fetch(isOld: true)),
              size: size, locale: locale, textScale: textScale);
          expect(tester.takeException(), isNull, reason: reason);

          Finder warning = find.byIcon(Icons.wifi_off_rounded);
          Finder pause = find.byIcon(Icons.notifications_paused_rounded);
          Finder iftar = find.text(IftarCountdown.format(l10n, 130));
          expect(warning.hitTestable(), findsOneWidget, reason: reason);
          expect(tester.getRect(warning).bottom, lessThan(tester.getRect(pause).top), reason: reason);
          expectApart(tester, {
            "warning": warning,
            "pause": pause,
            "iftar": iftar,
            "time zone": find.text(l10n.kelownaTimezoneWarning),
            "day": find.text(l10n.prayerTimesFor),
          }, within: const Rect.fromLTRB(0, 0, 1280, 3000), reason: reason);
          // The lists always keep some room
          expect(tester.getSize(find.byType(TabBarView)).height, greaterThanOrEqualTo(120), reason: reason);
        }
      }
    }
  });

  testWidgets("all fit on the wall clock, which gets smaller only without room for them", (tester) async {
    for (Size size in const [Size(740, 360), Size(1480, 924), Size(1280, 800), Size(640, 300), Size(560, 300), Size(900, 220)]) {
      for (Locale locale in AppLocalizations.supportedLocales) {
        AppLocalizations l10n = lookupAppLocalizations(locale);
        for (WallClockSize clockSize in WallClockSize.values) {
          double? alone;
          for ((bool, bool, bool) shown in const [
            (false, false, false), (true, false, false), (false, true, false), (false, false, true), (true, true, true),
          ]) {
            String reason = "$size $locale $clockSize $shown";
            await pump(
                tester,
                WallClockView(
                    settings: WallClockSettings(
                        size: clockSize, iftarCountdown: shown.$2 ? IftarCountdown.always : IftarCountdown.off),
                    now: () => now,
                    fetchPrayerTimes: () => fetch(isOld: shown.$1)),
                size: size,
                locale: locale,
                isPaused: shown.$3);
            expect(tester.takeException(), isNull, reason: reason);

            Finder cards = find.byType(FlipCard);
            Finder pause = find.byType(WallClockPauseLine);
            Finder iftar = find.text(IftarCountdown.format(l10n, 130));
            Finder warning = find.byIcon(Icons.wifi_off_rounded);
            expect((warning.evaluate().length, iftar.evaluate().length, pause.evaluate().length),
                (shown.$1 ? 1 : 0, shown.$2 ? 1 : 0, shown.$3 ? 1 : 0),
                reason: reason);
            expectApart(tester, {
              "hour": cards.first,
              "minute": cards.last,
              if (shown.$1) "warning": warning,
              if (shown.$2) "iftar": iftar,
              if (shown.$3) "pause": find.descendant(of: pause, matching: find.byType(Row)),
            }, within: Offset.zero & size, reason: reason);

            Rect card = tester.getRect(cards.first);
            alone ??= card.width;
            expect(card.width, lessThanOrEqualTo(alone), reason: reason);
            // Both lines take 9 units, a unit is one percent of the width
            if (!(shown.$2 || shown.$3) || (size.height - alone * FlipCard.heightUnits / FlipCard.widthUnits) / size.width > 0.15) {
              expect(card.width, alone, reason: reason);
            }
          }
        }
      }
    }
  });
}
