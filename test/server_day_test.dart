import "dart:convert";

import "package:flutter/material.dart";
import "package:flutter_test/flutter_test.dart";
import "package:http/http.dart" as http;
import "package:http/testing.dart";
import "package:intl/date_symbol_data_local.dart";
import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:kelowna_islamic_center/sections/prayer/prayer_controller.dart";
import "package:kelowna_islamic_center/sections/prayer/prayer_list.dart";
import "package:kelowna_islamic_center/sections/prayer/times_warning.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_settings.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_view.dart";
import "package:kelowna_islamic_center/services/api_fetch_service.dart";
import "package:kelowna_islamic_center/services/kelowna_timezone.dart";
import "package:kelowna_islamic_center/services/prayer_alert_scheduler_service.dart";
import "package:kelowna_islamic_center/structs/prayer_item.dart";
import "package:shared_preferences/shared_preferences.dart";
import "package:timezone/timezone.dart" as tz;

// In winter the day of the server starts at 1:00 AM in Kelowna
void main() {
  late tz.TZDateTime now;
  late List<Uri> requests;

  setUpAll(() => initializeDateFormatting());
  setUp(() {
    requests = [];
    SharedPreferences.setMockInitialValues({});
  });

  tz.TZDateTime at(int month, int day, int hour, [int minute = 0, int second = 0]) =>
      tz.TZDateTime(KelownaTimezone.location, 2027, month, day, hour, minute, second);

  // Fajr on the 14th is at 5:14 AM
  List<Map<String, String>> timesOf(int day) => [
        for (String id in ["fajr", "shurooq", "Duhr", "Asr", "Maghrib", "Isha", "Jumuah"])
          {"id": id, "start": id == "fajr" ? "5:$day AM" : "1:00 PM", "iqamah": "1:15 PM"}
      ];

  // The server of January and July
  Future<T> withServer<T>(Future<T> Function() body, {void Function()? onRequest}) => http.runWithClient(
      body,
      () => MockClient((request) async {
            requests.add(request.url);
            int day = now.subtract(Duration(hours: now.month == DateTime.january ? 1 : 0)).day;
            onRequest?.call();
            return http.Response(jsonEncode(timesOf(request.url.queryParameters["day"] == "tomorrow" ? day + 1 : day)), 200);
          }));

  Future<Map<String, dynamic>> fetch() => PrayerController.fetchPrayerTimes(now: () => now);
  String fajrOf(Map<String, dynamic> result) => (result["data"] as List<PrayerItem>).first.startTime;
  Future<String?> readStamp() async => (await SharedPreferences.getInstance()).getString("prayerTimeStamp");

  // Whether the alerts use the times of this day for today
  Future<int> getAlertDay() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    List<PrayerItem> read(String key) =>
        [for (String item in prefs.getStringList(key)!) PrayerItem(id: "", startTime: jsonDecode(item)["start"], iqamahTime: "")];
    List<PrayerItem> today = PrayerAlertSchedulerService.resolveCachedDays(
        todayItems: read("prayerTimes"), nextDayItems: read("prayerTimesNextDay"),
        timeStamp: prefs.getString("prayerTimeStamp"), now: now).today;
    return int.parse(today.first.startTime.substring(2, 4));
  }

  // Time, requests so far, saved date. The times are always those of the 14th after midnight.
  const Map<int, List<(int, int, int, String)>> nights = {
    DateTime.january: [(0, 1, 2, "2027-01-13"), (0, 30, 2, "2027-01-13"), (1, 0, 4, "2027-01-14"), (1, 1, 4, "2027-01-14")],
    DateTime.july: [(0, 1, 4, "2027-07-14"), (0, 30, 4, "2027-07-14"), (1, 0, 4, "2027-07-14"), (1, 1, 4, "2027-07-14")],
  };

  for (int month in nights.keys) {
    test("the times are always those of the day in Kelowna, month $month", () async {
      await withServer(() async {
        now = at(month, 13, 12);
        await fetch();
        for ((int, int, int, String) step in nights[month]!) {
          now = at(month, 14, step.$1, step.$2);
          Map<String, dynamic> result = await fetch();
          expect((fajrOf(result), result["day"], result["timeStampDiff"]), ("5:14 AM", DateTime(2027, month, 14), 0), reason: "$step");
          expect(TimesWarning.check(result, now), isNull, reason: "$step");
          expect((requests.length, await readStamp()), (step.$3, step.$4), reason: "$step");
          expect(await getAlertDay(), 14, reason: "$step");
        }
      });
    });

    test("the background task saves the date of the server, month $month", () async {
      await withServer(() async {
        now = at(month, 14, 0, 1);
        await ApiFetchService.updatePrayerTimes(now: () => now);
      });
      expect(await readStamp(), month == DateTime.january ? "2027-01-13" : "2027-07-14");
      expect(await getAlertDay(), 14);
    });
  }

  test("with nothing saved or another calculation method they are requested in that hour as well", () async {
    now = at(1, 14, 0, 30);
    await withServer(() async {
      expect(fajrOf(await fetch()), "5:14 AM");
      expect(requests, hasLength(2));
      await (await SharedPreferences.getInstance()).setString("calculationMethod", "hanbali");
      Map<String, dynamic> result = await fetch();
      expect((fajrOf(result), TimesWarning.check(result, now)), ("5:14 AM", null));
      expect(requests, hasLength(4));
      await fetch();
      expect(requests, hasLength(4));
    });
  });

  test("a request across 1:00 AM is repeated, one across midnight isn't", () async {
    now = at(1, 14, 0, 59, 59);
    await withServer(() async {
      expect(fajrOf(await fetch()), "5:14 AM");
    }, onRequest: () => now = at(1, 14, 1));
    expect((requests.length, await readStamp()), (4, "2027-01-14"));

    SharedPreferences.setMockInitialValues({});
    requests.clear();
    now = at(1, 13, 23, 59, 59);
    await withServer(() async {
      expect(fajrOf(await fetch()), "5:14 AM");
    }, onRequest: () => now = at(1, 14, 0));
    expect((requests.length, await readStamp()), (2, "2027-01-13"));
  });

  for (bool isWallClock in const [true, false]) {
    testWidgets("${isWallClock ? "the wall clock" : "the list"} changes to the new day by itself", (tester) async {
      for (int month in nights.keys) {
        SharedPreferences.setMockInitialValues({});
        requests.clear();
        DateTime testStart = tester.binding.clock.now();
        tz.TZDateTime start = at(month, 13, 23, 50);
        await withServer(() async {
          void setNow() => now = start.add(tester.binding.clock.now().difference(testStart));
          setNow();
          DateTime readNow() {
            setNow();
            return now;
          }
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = const Size(1280, 800);
          addTearDown(tester.view.reset);
          await tester.pumpWidget(MaterialApp(
            key: UniqueKey(),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: isWallClock
                ? WallClockView(
                    settings: const WallClockSettings(timeFormat: WallClockTimeFormat.h24), now: readNow, fetchPrayerTimes: fetch)
                : Scaffold(body: PrayerList(isAthanTimesActive: true, isTodayActive: true, now: readNow, fetchPrayerTimes: fetch)),
          ));
          Future<void> goTo(int hour, int minute) async {
            // In small steps, so that every tick runs
            while (now.isBefore(at(month, 14, hour, minute, 25))) {
              await tester.pump(const Duration(seconds: 5));
              setNow();
            }
            await tester.pump();
          }

          Finder fajr(int day) => find.text(isWallClock ? "05:$day" : "5:$day AM");
          await tester.pump();
          await tester.pump();
          expect(fajr(13), findsOneWidget);

          for ((int, int, int, String) step in nights[month]!) {
            await goTo(step.$1, step.$2);
            expect(fajr(14), findsOneWidget, reason: "$step");
            expect(find.byIcon(Icons.wifi_off_rounded), findsNothing);
            // Not in the first minute of the server
            expect(requests, hasLength(step.$1 == 1 && step.$2 == 0 && month == DateTime.january ? 2 : step.$3), reason: "$step");
          }
          expect(await readStamp(), "2027-0$month-14");
        });
        await tester.pumpWidget(const SizedBox());
      }
    });
  }
}
