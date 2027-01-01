import "package:firebase_core/firebase_core.dart";
// ignore: depend_on_referenced_packages
import "package:firebase_core_platform_interface/test.dart";
import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:flutter_local_notifications/flutter_local_notifications.dart";
import "package:flutter_test/flutter_test.dart";
import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:kelowna_islamic_center/locales/locale_provider.dart";
import "package:kelowna_islamic_center/sections/intro/intro_view.dart";
import "package:kelowna_islamic_center/services/kelowna_timezone.dart";
import "package:kelowna_islamic_center/services/prayer_alert_scheduler_service.dart";
import "package:kelowna_islamic_center/theme/theme_mode_provider.dart";
import "package:provider/provider.dart";
import "package:shared_preferences/shared_preferences.dart";
import "package:timezone/timezone.dart" as tz;

// In its own file, because the queue of the scheduler can't be shared between widget tests and other tests
void main() {
  testWidgets("finishing the setup schedules the alerts", (tester) async {
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    // In the far future, because the plugin refuses the past
    PrayerAlertSchedulerService.currentTime = () => tz.TZDateTime(KelownaTimezone.location, 2035, 12, 11, 5);
    addTearDown(() => PrayerAlertSchedulerService.currentTime = KelownaTimezone.now);

    List<Object?> scheduled = [];
    void mock(String channel, Future<Object?> Function(MethodCall call) handler) =>
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(MethodChannel(channel), handler);
    mock("dexterous.com/flutter/local_notifications", (call) async {
      if (call.method == "zonedSchedule") {
        scheduled.add(call.arguments);
      }
      return switch (call.method) {
        "initialize" || "canScheduleExactNotifications" => true,
        "pendingNotificationRequests" => <Object?>[],
        _ => null,
      };
    });
    mock("flutter.baseflow.com/permissions/methods", (call) async =>
        call.method == "requestPermissions" ? {for (int permission in call.arguments) permission: 1} : 1);
    mock("plugins.flutter.io/firebase_messaging", (call) async => null);
    mock("flutter_timezone", (call) async => {"identifier": "America/Vancouver"});
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    List<String> times = [
      for (String start in ["6:00 AM", "6:00 PM"]) '{"id": "fajr", "start": "$start", "iqamah": "11:00 PM"}'
    ];
    SharedPreferences.setMockInitialValues({"prayerTimes": times, "prayerTimesNextDay": times});
    SharedPreferences prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (context) => ThemeModeProvider(prefs: prefs)),
        ChangeNotifierProvider(create: (context) => LocaleProvider(prefs: prefs)),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: IntroView(),
      ),
    ));

    // The alert choices already schedule them
    for (int page = 0; page < 2; page++) {
      await tester.tap(find.byType(FilledButton).hitTestable());
      await tester.pumpAndSettle();
    }
    expect(scheduled, isNotEmpty);

    // Once more at the end, e.g. for the permissions given in between
    await tester.tap(find.byType(FilledButton).hitTestable());
    await tester.pumpAndSettle();
    scheduled.clear();
    await tester.tap(find.byType(FilledButton).hitTestable());
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(prefs.getBool("isIntroV2Complete"), isTrue);
    expect(scheduled, isNotEmpty);
  });
}
