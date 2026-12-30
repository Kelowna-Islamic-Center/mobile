import "package:flutter/material.dart";
import "package:flutter_test/flutter_test.dart";
import "package:intl/date_symbol_data_local.dart";
import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:kelowna_islamic_center/l10n/app_localizations_en.dart";
import "package:kelowna_islamic_center/sections/wall_clock/moon_phase.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_settings.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_sky.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_view.dart";
import "package:kelowna_islamic_center/structs/prayer_item.dart";

void main() {
  setUpAll(() => initializeDateFormatting());

  test("the moon phase matches the published times", () {
    // UTC times of the main phases
    for ((DateTime, double, String) phase in [
      (DateTime.utc(2024, 1, 11, 11, 57), 0, "New moon"),
      (DateTime.utc(2024, 1, 18, 3, 53), 90, "First quarter"),
      (DateTime.utc(2024, 1, 25, 17, 54), 180, "Full moon"),
      (DateTime.utc(2024, 2, 2, 23, 18), 270, "Last quarter"),
      (DateTime.utc(2024, 4, 8, 18, 21), 0, "New moon"),
      (DateTime.utc(2025, 3, 14, 6, 55), 180, "Full moon"),
    ]) {
      MoonPhase moon = MoonPhase.at(phase.$1);
      double difference = (moon.degrees - phase.$2 + 180) % 360 - 180;
      expect(difference.abs(), lessThan(1), reason: "${phase.$1}: ${moon.degrees}");
      expect(moon.getName(AppLocalizationsEn()), phase.$3);
    }

    List<String> names = [for (double degrees in const [45, 135, 225, 315, 355]) MoonPhase(degrees).getName(AppLocalizationsEn())];
    expect(names, ["Waxing crescent", "Waxing gibbous", "Waning gibbous", "Waning crescent", "New moon"]);
    expect(const MoonPhase(90).illumination, closeTo(0.5, 0.001));
  });

  test("the Hijri date changes at Maghrib and can be corrected", () {
    // First days of Ramadan and of the year in the Umm al-Qura calendar
    expect(WallClockSky.getHijriDate(DateTime(2024, 3, 11), maghrib: 1140), (year: 1445, month: 9, day: 1));
    expect(WallClockSky.getHijriDate(DateTime(2025, 6, 26), maghrib: 1140), (year: 1447, month: 1, day: 1));

    expect(WallClockSky.getHijriDate(DateTime(2024, 3, 10, 18, 59), maghrib: 1140), (year: 1445, month: 8, day: 29));
    expect(WallClockSky.getHijriDate(DateTime(2024, 3, 10, 19), maghrib: 1140), (year: 1445, month: 9, day: 1));
    // Without prayer times, the day changes at midnight
    expect(WallClockSky.getHijriDate(DateTime(2024, 3, 10, 23, 59), maghrib: null), (year: 1445, month: 8, day: 29));

    expect(WallClockSky.getHijriDate(DateTime(2024, 3, 11), maghrib: null, correction: -1), (year: 1445, month: 8, day: 29));
    expect(WallClockSky.getHijriDate(DateTime(2024, 3, 11), maghrib: null, correction: 1), (year: 1445, month: 9, day: 2));
    // A device with a wrong clock
    expect(WallClockSky.getHijriDate(DateTime(1930), maghrib: null), isNull);
  });

  group("On the wall clock", () {
    Future<void> pumpClock(WidgetTester tester, Size size, {
      WallClockSettings settings = const WallClockSettings(),
      Locale locale = const Locale("en"),
      bool showIcons = false,
      int daysOld = 0,
    }) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        home: WallClockView(
          settings: settings,
          onAlertChanged: showIcons ? () {} : null,
          now: () => DateTime(2024, 3, 20, 12),
          fetchPrayerTimes: () async => {
            "timeStampDiff": daysOld,
            "day": DateTime(2024, 3, 20 - daysOld),
            "isOtherMethod": false,
            "data": [
              for (String id in const ["fajr", "shurooq", "duhr", "asr", "maghrib", "isha", "jumuah"])
                PrayerItem(id: id, startTime: "7:00 PM", iqamahTime: "7:10 PM")
            ],
          },
        ),
      ));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: "$size $locale");
    }

    testWidgets("the date is below a large moon, and both below the prayers", (tester) async {
      for (Size size in const [Size(1480, 924), Size(1280, 800), Size(915, 412), Size(740, 360)]) {
        await pumpClock(tester, size);
        Rect moon = tester.getRect(find.byType(MoonPicture));
        Rect date = tester.getRect(find.text("10 Ramadan 1445"));
        expect(moon.top, greaterThan(tester.getRect(find.text("Jumuah")).bottom), reason: "$size");
        expect(date.top, greaterThanOrEqualTo(moon.bottom), reason: "$size");
        expect(date.center.dx, closeTo(moon.center.dx, 1));
        expect(tester.getRect(find.text("Waxing gibbous")).top, greaterThanOrEqualTo(date.bottom - 1));
        expect(moon.width, greaterThan(size.width * 0.08), reason: "$size");
      }
    });

    testWidgets("each can be hidden", (tester) async {
      const Size size = Size(1480, 924);
      await pumpClock(tester, size, settings: const WallClockSettings(showMoon: false));
      expect(find.byType(MoonPicture), findsNothing);
      expect(find.text("Waxing gibbous"), findsNothing);
      expect(find.text("10 Ramadan 1445"), findsOneWidget);

      await pumpClock(tester, size, settings: const WallClockSettings(showHijriDate: false));
      expect(find.byType(MoonPicture), findsOneWidget);
      expect(find.text("10 Ramadan 1445"), findsNothing);

      await pumpClock(tester, size, settings: const WallClockSettings(hijriCorrection: 1));
      expect(find.text("11 Ramadan 1445"), findsOneWidget);
      await pumpClock(tester, size, locale: const Locale("ar"));
      expect(find.text("10 رمضان 1445"), findsOneWidget);
    });

    testWidgets("the extra large size is larger on every screen", (tester) async {
      for (Size size in const [Size(1480, 924), Size(1280, 800), Size(1024, 768), Size(915, 412), Size(740, 360)]) {
        for (bool showIqamah in const [false, true]) {
          List<double> sizes = [];
          for (WallClockMoonSize moonSize in const [WallClockMoonSize.large, WallClockMoonSize.extraLarge]) {
            await pumpClock(tester, size, settings: WallClockSettings(moonSize: moonSize, showIqamah: showIqamah));
            sizes.add(tester.getSize(find.byType(MoonPicture)).width);
          }
          expect(sizes[1] / sizes[0], inInclusiveRange(1.15, 1.31), reason: "$size");
        }
      }
    });

    testWidgets("the prayers and their icons keep enough room", (tester) async {
      for (Size size in const [Size(1480, 924), Size(915, 412), Size(740, 360), Size(640, 300), Size(900, 220)]) {
        for (bool showIcons in const [false, true]) {
          for (int daysOld in const [0, 3]) {
            await pumpClock(tester, size, showIcons: showIcons, daysOld: daysOld);
            for (bool showIqamah in const [false, true]) {
              await pumpClock(tester, size,
                  settings: WallClockSettings(moonSize: WallClockMoonSize.extraLarge, showIqamah: showIqamah),
                  showIcons: showIcons,
                  daysOld: daysOld);
            }
          }
        }
      }
      // The moon doesn't jump on a tablet when the icons appear, a phone needs its place
      const Size tablet = Size(1480, 924);
      await pumpClock(tester, tablet);
      double moonSize = tester.getSize(find.byType(MoonPicture)).width;
      await pumpClock(tester, tablet, showIcons: true);
      expect(tester.getSize(find.byType(MoonPicture)).width, moonSize);
      await pumpClock(tester, const Size(740, 360), showIcons: true);
      expect(find.byType(MoonPicture), findsNothing);
    });
  });
}
