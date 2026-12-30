import "dart:async";
import "dart:math";
import "dart:ui" show Tristate;

import "package:flutter/material.dart";
import "package:flutter_test/flutter_test.dart";
import "package:intl/date_symbol_data_local.dart";
import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:kelowna_islamic_center/sections/wall_clock/flip_card.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_prayer_times.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_settings.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_view.dart";
import "package:kelowna_islamic_center/structs/prayer_item.dart";

void main() {
  const Map<String, (String, String)> sampleTimes = {
    "fajr": ("7:05 AM", "7:30 AM"),
    "shurooq": ("8:55 AM", "8:55 AM"),
    "Duhr": ("1:03 PM", "1:30 PM"),
    "Asr": ("3:15 PM", "3:45 PM"),
    "Maghrib": ("5:05 PM", "5:10 PM"),
    "Isha": ("6:50 PM", "7:15 PM"),
    "Jumuah": ("1:03 PM", "1:15 PM"),
  };

  Map<String, dynamic> result({int daysOld = 0, Map<String, (String, String)> times = sampleTimes}) => {
        "timeStampDiff": daysOld,
        "daysOld": max(0, daysOld),
        "data": [
          for (MapEntry<String, (String, String)> entry in times.entries)
            PrayerItem(id: entry.key, startTime: entry.value.$1, iqamahTime: entry.value.$2)
        ],
      };

  setUpAll(() => initializeDateFormatting());

  // Shows the wall clock at the given time, which passes together with the time of the test
  Future<void> pumpClock(
    WidgetTester tester, {
    required DateTime start,
    Size size = const Size(740, 360),
    Locale locale = const Locale("en"),
    WallClockSettings settings = const WallClockSettings(timeFormat: WallClockTimeFormat.h24),
    Future<Map<String, dynamic>> Function()? fetch,
    MediaQueryData Function(MediaQueryData data)? media,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    DateTime testStart = tester.binding.clock.now();

    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: locale,
      builder: (context, child) => MediaQuery(
          data: media == null ? MediaQuery.of(context) : media(MediaQuery.of(context)), child: child!),
      home: WallClockView(
        settings: settings,
        now: () => start.add(tester.binding.clock.now().difference(testStart)),
        fetchPrayerTimes: fetch ?? () async => result(),
      ),
    ));
    await tester.pump();
  }

  Finder flaps() => find.byKey(const ValueKey("flap"));
  FlipCard card(WidgetTester tester, int index) =>
      tester.widget<FlipCard>(find.byType(FlipCard).at(index));

  group("Flip", () {
    testWidgets("only the card that changed flips, in two stages", (tester) async {
      await pumpClock(tester, start: DateTime(2026, 12, 29, 21, 16, 57));
      expect(flaps(), findsNothing);

      // Seconds don't flip
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.text("58"), findsOneWidget);
      expect(flaps(), findsNothing);

      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 150));
      expect(card(tester, 0).value, "21");
      expect(card(tester, 1).value, "17");
      expect(find.descendant(of: find.byType(FlipCard).at(1), matching: flaps()), findsOneWidget);
      expect(flaps(), findsOneWidget);
      expect(find.descendant(of: flaps(), matching: find.text("16")), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 300));
      expect(find.descendant(of: flaps(), matching: find.text("17")), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 200));
      expect(flaps(), findsNothing);
      expect(find.text("16"), findsNothing);
    });

    testWidgets("nothing flips when the time format changes or animations are off", (tester) async {
      DateTime start = DateTime(2026, 12, 29, 21, 59, 58);
      await pumpClock(tester, start: start);
      await pumpClock(tester,
          start: start, settings: const WallClockSettings(timeFormat: WallClockTimeFormat.h12));
      expect(card(tester, 0).value, "9");
      expect(find.text("PM"), findsOneWidget);
      expect(flaps(), findsNothing);

      await pumpClock(tester, start: start, media: (data) => data.copyWith(disableAnimations: true));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 100));
      expect(card(tester, 0).value, "22");
      expect(flaps(), findsNothing);
    });

    testWidgets("the right time is shown at once after the background", (tester) async {
      await pumpClock(tester, start: DateTime(2026, 12, 29, 21, 16, 30));
      for (AppLifecycleState state in const [
        AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump(const Duration(minutes: 90));
      for (AppLifecycleState state in const [
        AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump();

      expect(card(tester, 0).value, "22");
      expect(card(tester, 1).value, "46");
      expect(flaps(), findsNothing);
    });
  });

  testWidgets("runs while visible without focus, such as in split screen", (tester) async {
    await pumpClock(tester, start: DateTime(2026, 12, 29, 21, 16, 30));
    for (AppLifecycleState state in const [
      AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump(const Duration(minutes: 5));
    for (AppLifecycleState state in const [AppLifecycleState.hidden, AppLifecycleState.inactive]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    expect(card(tester, 1).value, "21");

    await tester.pump(const Duration(minutes: 1));
    expect(card(tester, 1).value, "22");
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  group("Next prayer", () {
    Map<String, PrayerMinutes> times = WallClockPrayerTimes.fromItems(result()["data"]);
    String? nextAt(int day, int hour, [int minute = 0]) =>
        WallClockPrayerTimes.findNextPrayer(times, DateTime(2026, 12, day, hour, minute));

    test("is the next one, not the nearest", () {
      expect(nextAt(29, 3), "fajr");
      expect(nextAt(29, 7, 5), "duhr"); // Fajr has just begun, Shurooq is skipped
      expect(nextAt(29, 13, 2), "duhr");
      expect(nextAt(29, 13, 4), "asr");
      expect(nextAt(29, 18, 49), "isha");
      expect(nextAt(29, 18, 50), "fajr"); // After Isha
    });

    test("is Jumuah instead of Duhr on Fridays", () {
      expect(DateTime(2026, 12, 25).weekday, DateTime.friday);
      expect(nextAt(25, 9), "jumuah");
      expect(nextAt(25, 14), "asr");
      expect(nextAt(24, 9), "duhr");
    });
  });

  test("Bad times are unknown", () {
    expect(WallClockPrayerTimes.parseTime("12:00 AM"), 0);
    expect(WallClockPrayerTimes.parseTime("12:30 p.m."), 750);
    expect(WallClockPrayerTimes.parseTime("7:05\u202fPM"), 1145);
    expect(WallClockPrayerTimes.parseTime("19:05"), 1145);
    for (String time in const ["", "No Internet", "7", "7:5 AM", "25:00", "13:00 PM", "7:61 AM", "null"]) {
      expect(WallClockPrayerTimes.parseTime(time), isNull, reason: time);
    }
  });

  group("Prayer times", () {
    testWidgets("missing times are dashes and are fetched again later", (tester) async {
      int fetches = 0;
      bool isOnline = false;
      await pumpClock(tester, start: DateTime(2026, 12, 29, 21, 0), fetch: () async {
        fetches++;
        return isOnline
            ? result()
            : result(daysOld: -1, times: {for (String id in sampleTimes.keys) id: ("No Internet", "No Internet")});
      });
      expect(find.text("Fajr"), findsOneWidget);
      expect(find.text("–"), findsNWidgets(14));

      isOnline = true;
      await tester.pump(const Duration(minutes: 14));
      expect(fetches, 1);
      await tester.pump(const Duration(minutes: 1));
      await tester.pump();
      expect(fetches, 2);
      expect(find.text("07:05"), findsOneWidget);
      // Shurooq has no iqamah
      expect(find.text("–"), findsOneWidget);
      await tester.pump(const Duration(hours: 1));
      expect(fetches, 2);
    });

    testWidgets("a new day is fetched, failures keep the last times and say so", (tester) async {
      int fetches = 0;
      bool isOnline = true;
      await pumpClock(tester, start: DateTime(2026, 12, 29, 23, 58), fetch: () async {
        fetches++;
        return isOnline ? result() : throw Exception("offline");
      });
      expect(fetches, 1);

      isOnline = false;
      await tester.pump(const Duration(minutes: 4));
      await tester.pump();
      expect(fetches, 2);
      expect(find.text("07:05"), findsOneWidget);
      expect(find.textContaining("1 days old"), findsOneWidget);

      isOnline = true;
      await tester.pump(const Duration(minutes: 16));
      await tester.pump();
      expect(fetches, 3);
      expect(find.textContaining("days old"), findsNothing);
    });

    testWidgets("the saved times for a new day are retried without a warning", (tester) async {
      int fetches = 0;
      await pumpClock(tester, start: DateTime(2026, 12, 29, 12), fetch: () async {
        fetches++;
        return {...result(daysOld: 1), "daysOld": 0};
      });
      expect(find.text("07:05"), findsOneWidget);
      expect(find.textContaining("days old"), findsNothing);
      await tester.pump(const Duration(minutes: 15));
      expect(fetches, 2);
    });

    testWidgets("a late answer from the day before is ignored", (tester) async {
      List<Completer<Map<String, dynamic>>> requests = [];
      await pumpClock(tester, start: DateTime(2026, 12, 29, 23, 59, 30), fetch: () {
        requests.add(Completer());
        return requests.last.future;
      });
      await tester.pump(const Duration(minutes: 2));
      expect(requests.length, 2);

      requests[1].complete(result());
      await tester.pump();
      requests[0].complete(result(times: {...sampleTimes, "fajr": ("7:04 AM", "7:30 AM")}));
      await tester.pump();
      expect(find.text("07:05"), findsOneWidget);
      expect(find.text("07:04"), findsNothing);
    });
  });

  testWidgets("fits every screen in both languages without stretching the cards", (tester) async {
    for (Size size in const [Size(740, 360), Size(915, 412), Size(1280, 800), Size(640, 300), Size(900, 220)]) {
      for (Locale locale in AppLocalizations.supportedLocales) {
        for (WallClockSize clockSize in WallClockSize.values) {
          for (EdgeInsets padding in const [EdgeInsets.zero, EdgeInsets.only(left: 40)]) {
            String reason = "$size $locale $clockSize $padding";
            await pumpClock(tester,
                start: DateTime(2026, 12, 30, 22, 28),
                size: size,
                locale: locale,
                settings: WallClockSettings(size: clockSize, timeFormat: WallClockTimeFormat.h12),
                fetch: () async => result(daysOld: 3),
                media: (data) => data.copyWith(padding: padding, textScaler: const TextScaler.linear(2)));
            expect(tester.takeException(), isNull, reason: reason);

            Rect safeArea = padding.deflateRect(Offset.zero & size);
            Rect hours = tester.getRect(find.byType(FlipCard).at(0));
            Rect minutes = tester.getRect(find.byType(FlipCard).at(1));
            expect(hours.width / hours.height, closeTo(34.3 / 44.2, 0.001), reason: reason);
            expect(hours.right, lessThan(minutes.left), reason: reason);

            // Nothing reaches the edges, also when moved against burn-in
            for (int i = 0; i < 40; i += 4) {
              Rect cards = tester.getRect(find.byType(FlipCard).at(0))
                  .expandToInclude(tester.getRect(find.byType(FlipCard).at(1)));
              expect(safeArea.intersect(cards), cards, reason: reason);
              for (Element text in find.byType(Text).evaluate()) {
                Rect rect = tester.getRect(find.byElementPredicate((element) => element == text));
                expect(safeArea.inflate(0.01).intersect(rect), rect, reason: "$reason ${text.widget}");
              }
              await tester.pump(const Duration(minutes: 4));
            }

            Rect fajr = tester.getRect(find.text(locale.languageCode == "ar" ? "الفجر" : "Fajr"));
            expect(locale.languageCode == "ar" ? fajr.left > minutes.right : fajr.right < hours.left, isTrue,
                reason: reason);
          }
        }
      }
    }
  });

  testWidgets("a tablet shows bigger cards, the size setting scales them", (tester) async {
    Future<double> cardWidth(Size size, WallClockSize clockSize) async {
      await pumpClock(tester,
          start: DateTime(2026, 12, 29, 21, 16), size: size, settings: WallClockSettings(size: clockSize));
      return tester.getSize(find.byType(FlipCard).first).width;
    }

    expect(await cardWidth(const Size(1280, 800), WallClockSize.large), closeTo(12.8 * 34.3, 0.01));
    expect(await cardWidth(const Size(1280, 800), WallClockSize.medium), closeTo(12.8 * 34.3 * 0.78, 0.01));
    // Limited by the height
    expect(await cardWidth(const Size(915, 412), WallClockSize.large),
        closeTo((412 - 9.15 * 4.4) * 34.3 / 44.2, 0.01));
  });

  testWidgets("the iqamah times can be hidden, which leaves room for larger text", (tester) async {
    for (Size size in const [Size(1480, 924), Size(740, 360), Size(640, 300)]) {
      for (Locale locale in AppLocalizations.supportedLocales) {
        String iqamah = locale.languageCode == "ar" ? "الإقامة" : "Iqamah";
        Finder fajr = find.text(locale.languageCode == "ar" ? "الفجر" : "Fajr");
        await pumpClock(tester, start: DateTime(2026, 12, 29, 21, 16), size: size, locale: locale);
        expect(find.text(iqamah), findsOneWidget);
        double height = tester.getSize(fajr).height;

        await pumpClock(tester,
            start: DateTime(2026, 12, 29, 21, 16),
            size: size,
            locale: locale,
            settings: const WallClockSettings(timeFormat: WallClockTimeFormat.h24, showIqamah: false),
            fetch: () async => result(daysOld: 3));
        expect(find.text(iqamah), findsNothing);
        expect(tester.getSize(fajr).height, greaterThan(height * 1.2));
        expect(tester.takeException(), isNull, reason: "$size $locale");
      }
    }
  });

  testWidgets("the time is one label and the extras can be hidden", (tester) async {
    SemanticsHandle handle = tester.ensureSemantics();
    DateTime start = DateTime(2026, 12, 29, 21, 16, 46);
    await pumpClock(tester, start: start);
    expect(find.bySemanticsLabel("21:16, Tuesday, December 29"), findsOneWidget);
    expect(tester.getSemantics(find.text("Fajr")).flagsCollection.isSelected, Tristate.isTrue);
    expect(tester.getSemantics(find.text("Isha")).flagsCollection.isSelected, Tristate.none);
    expect(find.text("46"), findsOneWidget);

    await pumpClock(tester,
        start: start,
        settings: const WallClockSettings(
            timeFormat: WallClockTimeFormat.h24, showSeconds: false, showDate: false));
    expect(find.bySemanticsLabel("21:16"), findsOneWidget);
    expect(find.text("46"), findsNothing);
    expect(find.text("Tuesday"), findsNothing);
    handle.dispose();
  });
}
