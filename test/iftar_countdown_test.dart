import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:intl/date_symbol_data_local.dart";
import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:kelowna_islamic_center/sections/prayer/iftar_countdown.dart";
import "package:kelowna_islamic_center/sections/prayer/prayer_view.dart";
import "package:kelowna_islamic_center/sections/prayer/times_warning.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_prayer_times.dart";
import "package:kelowna_islamic_center/structs/prayer_item.dart";
import "package:shared_preferences/shared_preferences.dart";

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Map<String, dynamic> result(DateTime? day, {bool isOtherMethod = false, bool isMissing = false}) {
    List<PrayerItem> items = [
      for ((String, String) prayer in const [("fajr", "05:52 AM"), ("Maghrib", "05:26 PM"), ("Isha", "06:56 PM")])
        PrayerItem(id: prayer.$1, startTime: isMissing ? "No Internet" : prayer.$2, iqamahTime: isMissing ? "No Internet" : prayer.$2)
    ];
    return {"timeStampDiff": 0, "day": day, "isOtherMethod": isOtherMethod, "data": items, "dataForNextDay": items};
  }

  group("Iftar countdown", () {
    Map<String, PrayerMinutes> times = WallClockPrayerTimes.fromItems(result(null)["data"]);
    int? left(DateTime now, {IftarCountdown setting = IftarCountdown.ramadan, int correction = 0}) =>
        setting.getMinutesLeft(times, now, hijriCorrection: correction);

    test("runs from Fajr until Maghrib", () {
      for ((int, int, int?) step in const [
        (0, 0, null), (5, 51, null), (5, 52, 694), (12, 0, 326), (17, 25, 1), (17, 26, null), (23, 59, null),
      ]) {
        for (IftarCountdown setting in const [IftarCountdown.ramadan, IftarCountdown.always]) {
          expect(left(DateTime(2027, 2, 10, step.$1, step.$2, 59), setting: setting), step.$3, reason: "$step $setting");
        }
      }
    });

    test("is only for Ramadan unless chosen otherwise, with the correction", () {
      // 1 Ramadan 1448 is February 8, 1 Shawwal is March 9 or 10
      DateTime day(int month, int day) => DateTime(2027, month, day, 12);
      expect(left(day(2, 7)), isNull);
      expect(left(day(2, 8)), isNotNull);
      expect(left(day(2, 7), correction: 1), isNotNull);
      expect(left(day(2, 8), correction: -1), isNull);
      expect(left(day(2, 9), correction: -1), isNotNull);
      expect(left(day(3, 8)), isNotNull);
      expect(left(day(3, 11)), isNull);
      expect(left(day(6, 1), setting: IftarCountdown.always), isNotNull);
      expect(left(day(2, 10), setting: IftarCountdown.off), isNull);
    });

    test("needs both times", () {
      expect(IftarCountdown.always.getMinutesLeft(const {}, DateTime(2027, 2, 10, 12), hijriCorrection: 0), isNull);
    });

    test("is off, on or unknown as saved", () async {
      for ((String?, IftarCountdown) step in const [
        (null, IftarCountdown.ramadan), ("?", IftarCountdown.ramadan), ("off", IftarCountdown.off), ("always", IftarCountdown.always),
      ]) {
        SharedPreferences.setMockInitialValues({if (step.$1 != null) IftarCountdown.settingKey: step.$1!});
        expect(IftarCountdown.fromPrefs(await SharedPreferences.getInstance()), step.$2);
      }
    });
  });

  test("The warning says what is wrong with the times", () async {
    await initializeDateFormatting();
    DateTime now = DateTime(2026, 12, 30, 12);
    for ((Map<String, dynamic>?, String?, String?) step in [
      (result(DateTime(2026, 12, 30)), null, null),
      (result(DateTime(2026, 12, 28)), "Times from Dec 28.", "مواقيت 28 ديسمبر."),
      // The device's clock was set back
      (result(DateTime(2026, 12, 31)), "Times from Dec 31.", "مواقيت 31 ديسمبر."),
      (result(null), "These times may be old.", "قد تكون هذه المواقيت قديمة."),
      (result(DateTime(2026, 12, 30), isOtherMethod: true), "Times of another calculation method.", "مواقيت بطريقة حساب أخرى."),
      (result(null, isMissing: true), "No prayer times.", "لا توجد مواقيت."),
      (null, "No prayer times.", "لا توجد مواقيت."),
    ]) {
      TimesWarning? warning = TimesWarning.check(step.$1, now);
      expect(warning?.getText(lookupAppLocalizations(const Locale("en"))), step.$2 == null ? null : "${step.$2} Connect to the internet.");
      expect(warning?.getText(lookupAppLocalizations(const Locale("ar"))), step.$3 == null ? null : "${step.$3} اتصل بالإنترنت.");
    }
  });

  group("Prayer screen", () {
    late DateTime now;
    late Map<String, dynamic> answer;

    setUp(() {
      now = DateTime(2027, 2, 10, 15, 16);
      SharedPreferences.setMockInitialValues({});
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel("flutter_timezone"), (call) async => {"identifier": "America/Toronto"});
    });

    Future<void> pumpView(WidgetTester tester, {required Size size, Locale locale = const Locale("en"), double textScale = 1}) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: locale,
          builder: (context, child) =>
              MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)), child: child!),
          home: Scaffold(body: PrayerView(key: UniqueKey(), now: () => now, fetchPrayerTimes: () async => answer))));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
    }

    testWidgets("shows both without scrolling", (tester) async {
      answer = result(DateTime(2027, 2, 8));
      for (Size size in const [Size(360, 660), Size(360, 400), Size(740, 300), Size(1280, 744)]) {
        for (Locale locale in AppLocalizations.supportedLocales) {
          for (double textScale in const [1, 1.5]) {
            await pumpView(tester, size: size, locale: locale, textScale: textScale);
            AppLocalizations l10n = lookupAppLocalizations(locale);
            String reason = "$size $locale $textScale";
            expect(tester.takeException(), isNull, reason: reason);
            // Below the time, which fills a small window alone with large text
            if (size.height > 400 || textScale == 1) {
              expect(find.text(IftarCountdown.format(l10n, 130)).hitTestable(), findsOneWidget, reason: reason);
            }
            Finder warning = find.text(TimesWarning.check(answer, now)!.getText(l10n)).hitTestable();
            expect(warning, findsOneWidget, reason: reason);
            expect(tester.getRect(warning).bottom, lessThan(size.height), reason: reason);
          }
        }
      }
    });

    testWidgets("changes by itself while it stays open", (tester) async {
      answer = result(DateTime(2027, 2, 10));
      now = DateTime(2027, 2, 10, 17, 25, 59);
      await pumpView(tester, size: const Size(360, 740));
      expect(find.text("Iftar in 1 m"), findsOneWidget);
      expect(find.textContaining("Connect"), findsNothing);
      now = DateTime(2027, 2, 10, 17, 26);
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining("Iftar"), findsNothing);

      // A new day without an update, then with one
      now = DateTime(2027, 2, 11, 0, 1);
      answer = {...answer, "timeStampDiff": 1};
      await tester.pump(const Duration(seconds: 20));
      await tester.pump();
      await tester.pump();
      expect(find.text("Times from Feb 10. Connect to the internet."), findsOneWidget);
      now = DateTime(2027, 2, 11, 5, 52);
      answer = result(DateTime(2027, 2, 11));
      await tester.pump(const Duration(seconds: 20));
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining("Connect"), findsNothing);
      expect(find.text("Iftar in 11 h 34 m"), findsOneWidget);
    });
  });
}
