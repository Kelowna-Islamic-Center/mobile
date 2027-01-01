import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:intl/date_symbol_data_local.dart";
import "package:intl/intl.dart";
import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:kelowna_islamic_center/sections/intro/alert_preferences_screen_page.dart";
import "package:kelowna_islamic_center/sections/intro/battery_optimization_screen_page.dart";
import "package:kelowna_islamic_center/sections/intro/completion_screen_page.dart";
import "package:kelowna_islamic_center/sections/intro/intro_view.dart";
import "package:kelowna_islamic_center/sections/intro/notifications_permission_screen_page.dart";
import "package:kelowna_islamic_center/sections/intro/welcome_screen_page.dart";
import "package:kelowna_islamic_center/sections/prayer/prayer_list.dart";
import "package:kelowna_islamic_center/sections/prayer/prayer_view.dart";
import "package:kelowna_islamic_center/services/kelowna_timezone.dart";
import "package:shared_preferences/shared_preferences.dart";

void main() {
  const Size portrait = Size(360, 740);
  const Size landscape = Size(740, 300);

  setUpAll(() => initializeDateFormatting());

  setUp(() {
    // Times cached today, so that nothing is requested from the network
    List<String> times = [
      for (String id in ["fajr", "shurooq", "duhr", "asr", "maghrib", "isha", "jumuah"])
        '{"id":"$id", "start":"1:00 PM", "iqamah":"1:15 PM"}'
    ];
    SharedPreferences.setMockInitialValues({
      "launchDefaultIndex": 0,
      "prayerTimeStamp": DateFormat("yyyy-MM-dd").format(KelownaTimezone.now()),
      "prayerTimes": times,
      "prayerTimesNextDay": times,
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel("flutter_timezone"),
            (call) async => {"identifier": "America/Toronto"});
  });

  Future<void> pumpPage(
    WidgetTester tester,
    Widget page, {
    required Size size,
    Locale locale = const Locale("en"),
    double textScale = 1,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: locale,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(body: page),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
  }

  group("Prayer screen", () {
    testWidgets("puts the controls beside a full height list in landscape", (tester) async {
      for (Locale locale in AppLocalizations.supportedLocales) {
        await pumpPage(tester, PrayerView(key: ValueKey(locale)), size: landscape, locale: locale);

        Rect list = tester.getRect(find.byType(TabBarView));
        Rect tabs = tester.getRect(find.byType(TabBar));
        expect(list.height, landscape.height);
        expect(tabs.bottom, lessThanOrEqualTo(landscape.height));
        expect(locale.languageCode == "ar" ? list.right <= tabs.left : tabs.right <= list.left, isTrue);
        expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
      }
    });

    testWidgets("rotating keeps the day, the tab and the loaded times", (tester) async {
      await pumpPage(tester, const PrayerView(), size: portrait);
      await tester.tap(find.text("Athan Times"));
      await tester.pumpAndSettle();
      await tester.tap(find.text("Today"));
      await tester.pumpAndSettle();
      await tester.tap(find.text("Tomorrow").last);
      await tester.pumpAndSettle();
      State listState = tester.state(find.byType(PrayerList));

      // Landscape, a short split screen window and back
      for (Size size in const [landscape, Size(360, 300), portrait]) {
        tester.view.physicalSize = size;
        await tester.pump();

        expect(find.byType(CircularProgressIndicator), findsNothing);
        // The same state means that the times were not fetched again
        Finder list = find.byType(PrayerList, skipOffstage: false);
        expect(tester.state(list), same(listState));
        expect(tester.widget<PrayerList>(list).isAthanTimesActive, isTrue);
        expect(tester.widget<PrayerList>(list).isTodayActive, isFalse);
      }
    });

    testWidgets("the list can be reached in a small window", (tester) async {
      await pumpPage(tester, const PrayerView(), size: const Size(360, 300));
      await tester.dragFrom(const Offset(180, 50), const Offset(0, -2000));
      await tester.pumpAndSettle();

      Rect list = tester.getRect(find.byType(TabBarView));
      expect(list.height, greaterThanOrEqualTo(200));
      expect(list.bottom, lessThanOrEqualTo(300));
      // The tabs stay on screen above the list
      expect(find.text("Athan Times").hitTestable(), findsOneWidget);
    });
  });

  group("Setup pages", () {
    Future<void> onContinue() async {}

    testWidgets("the button is always visible", (tester) async {
      List<Widget> pages = [
        WelcomeScreenPage(onContinue: onContinue),
        AlertPreferencesScreenPage(onContinue: onContinue),
        BatteryOptimizationScreenPage(onContinue: onContinue),
        NotificationsPermissionScreenPage(onContinue: onContinue),
        CompletionScreenPage(onFinish: onContinue),
      ];

      for (Widget page in pages) {
        for (Locale locale in AppLocalizations.supportedLocales) {
          for (Size size in const [portrait, landscape]) {
            await pumpPage(tester, page, size: size, locale: locale, textScale: 2);
            expect(find.byType(FilledButton).hitTestable(), findsOneWidget);
            Rect button = tester.getRect(find.byType(FilledButton));
            expect(button.bottom, lessThanOrEqualTo(size.height));
          }
        }
      }
    });

    testWidgets("rotating keeps the switch choice", (tester) async {
      await pumpPage(tester, NotificationsPermissionScreenPage(onContinue: onContinue), size: portrait);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      tester.view.physicalSize = landscape;
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    });

    testWidgets("rotating keeps the current page", (tester) async {
      await pumpPage(tester, const IntroView(), size: portrait);
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      expect(find.byType(AlertPreferencesScreenPage), findsOneWidget);

      tester.view.physicalSize = landscape;
      await tester.pumpAndSettle();
      expect(find.byType(AlertPreferencesScreenPage), findsOneWidget);
      expect(find.byType(WelcomeScreenPage), findsNothing);
    });
  });
}
