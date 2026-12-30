import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:kelowna_islamic_center/sections/prayer/prayer_list.dart";
import "package:kelowna_islamic_center/services/prayer_alert_scheduler_service.dart";
import "package:kelowna_islamic_center/structs/prayer_item.dart";
import "package:shared_preferences/shared_preferences.dart";

void main() {
  const List<String> ids = ["fajr", "shurooq", "duhr", "asr", "maghrib", "isha", "jumuah"];

  Future<SharedPreferences> pumpList(WidgetTester tester, {
    Map<String, Object> preferences = const {},
    bool isAthanTimesActive = true,
    String language = "en",
    double textScale = 1,
    Size size = const Size(400, 900),
  }) async {
    SharedPreferences.setMockInitialValues(preferences);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel("flutter.baseflow.com/permissions/methods"), (call) async => 1);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);

    List<PrayerItem> items = [
      for (String id in ids) PrayerItem(id: id, name: "Maghrib - المغرب", startTime: "05:05 PM", iqamahTime: "05:05 PM")
    ];
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: Locale(language),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: PrayerList(
          isAthanTimesActive: isAthanTimesActive,
          isTodayActive: true,
          fetchPrayerTimes: () async => {"timeStampDiff": 0, "daysOld": 0, "data": items, "dataForNextDay": items},
        ),
      ),
    ));
    for (int i = 0; i < 4; i++) {
      await tester.pump();
    }
    return SharedPreferences.getInstance();
  }

  List<String> prayersOn(SharedPreferences prefs, String alertKey) =>
      ids.where((id) => id != "shurooq" && id != "jumuah" && PrayerAlertSchedulerService.isPrayerAlertOn(prefs, alertKey, id)).toList();

  testWidgets("each prayer with an athan has two icons and Jumuah one, on the athan tab only", (tester) async {
    await pumpList(tester);
    // The athan is on by default, the reminder is off
    expect(find.byIcon(Icons.volume_up_rounded), findsNWidgets(5));
    expect(find.byIcon(Icons.notifications_off_outlined), findsNWidgets(6));
    // Below the ones of the other prayers
    expect({for (Element icon in find.byIcon(Icons.notifications_off_outlined).evaluate()) tester.getCenter(find.byWidget(icon.widget)).dx}, hasLength(1));

    await pumpList(tester, isAthanTimesActive: false);
    expect(find.byIcon(Icons.volume_up_rounded), findsNothing);
  });

  testWidgets("a tap changes only that prayer", (tester) async {
    SharedPreferences prefs = await pumpList(tester);
    await tester.tap(find.byIcon(Icons.volume_up_rounded).first);
    await tester.pump();
    await tester.pump();
    expect(prayersOn(prefs, "athanTimeAlert"), ["duhr", "asr", "maghrib", "isha"]);
    expect(find.byIcon(Icons.volume_off_rounded), findsOneWidget);

    // The reminder is off for all, so this turns it on for the second prayer alone
    await tester.tap(find.byIcon(Icons.notifications_off_outlined).at(1));
    await tester.pump();
    await tester.pump();
    expect(prayersOn(prefs, "preAthanReminderAlert"), ["duhr"]);
    expect(PrayerAlertSchedulerService.isPrayerAlertOn(prefs, "preAthanReminderAlert", "jumuah"), isFalse);
    expect(find.byIcon(Icons.notifications_active_rounded), findsOneWidget);
    expect(prayersOn(prefs, "athanTimeAlert"), ["duhr", "asr", "maghrib", "isha"]);
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining("reminder is on"), findsOneWidget);
  });

  testWidgets("Jumuah keeps the choice of Duhr when that changes", (tester) async {
    SharedPreferences prefs = await pumpList(tester, preferences: {"preAthanReminderAlert": true}, size: const Size(400, 1300));
    bool isJumuahOn() => PrayerAlertSchedulerService.isPrayerAlertOn(prefs, "preAthanReminderAlert", "jumuah");
    expect(isJumuahOn(), isTrue);
    Future<void> tapReminder(int index) async {
      await tester.tap(find.byWidgetPredicate((widget) =>
          widget is Icon && (widget.icon == Icons.notifications_active_rounded || widget.icon == Icons.notifications_off_outlined)).at(index));
      await tester.pump();
      await tester.pump();
    }

    await tapReminder(1);
    expect(prayersOn(prefs, "preAthanReminderAlert"), isNot(contains("duhr")));
    expect(isJumuahOn(), isTrue);
    // The message is gone by then
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    await tapReminder(5);
    expect(isJumuahOn(), isFalse);
  });

  for (String language in ["en", "ar"]) {
    testWidgets("fits on a narrow phone with large text ($language)", (tester) async {
      // The letters of the test font are about twice as wide as real ones, so this stands for a much larger text
      await pumpList(tester, language: language, textScale: 1.3, size: const Size(320, 640));
      expect(tester.takeException(), isNull);
    });
  }
}
