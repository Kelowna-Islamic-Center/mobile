import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:kelowna_islamic_center/sections/alert_stop_button.dart";
import "package:kelowna_islamic_center/sections/settings/alert_prayers_tile.dart";
import "package:kelowna_islamic_center/services/athan_alarm_service.dart";

void main() {
  const MethodChannel channel = MethodChannel("com.kelownamasjid.kelowna_islamic_center/athan_alarm");

  Future<void> pump(WidgetTester tester, Widget body, {String language = "en", double textScale = 1}) async {
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: Locale(language),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: AlertStopButton(child: child!),
      ),
      home: Scaffold(body: SingleChildScrollView(child: body)),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets("the stop button shows while a sound plays, also if it started before the app", (tester) async {
    bool isPlaying = true;
    Future<void> notify(bool value) async {
      isPlaying = value;
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          channel.name, channel.codec.encodeMethodCall(MethodCall("playbackChanged", value)), (_) {});
    }

    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == "stopPlayback") {
        await notify(false);
      }
      return call.method == "isPlaying" ? isPlaying : null;
    });
    addTearDown(() => AthanAlarmService.isPlaying.value = false);

    await pump(tester, const SizedBox());
    expect(find.text("Stop"), findsOneWidget);
    await tester.tap(find.text("Stop"));
    await tester.pumpAndSettle();
    expect(isPlaying, isFalse);
    expect(find.text("Stop"), findsNothing);

    await notify(true);
    await tester.pumpAndSettle();
    expect(find.text("Stop"), findsOneWidget);
    await notify(false);
    await tester.pumpAndSettle();
    expect(find.text("Stop"), findsNothing);
  });

  testWidgets("each prayer is switched with its own key, and only while the alert is on", (tester) async {
    List<(String, bool)> changes = [];
    Widget tile(bool enabled) => AlertPrayersTile(
          alertKey: "athanTimeAlert",
          settings: {"athanTimeAlert": enabled, "athanTimeAlert_fajr": false},
          onChanged: (key, value) => changes.add((key, value)),
        );

    await pump(tester, tile(true));
    expect(tester.widgetList<FilterChip>(find.byType(FilterChip)).map((chip) => chip.selected), [false, true, true, true, true]);
    await tester.tap(find.textContaining("Fajr"));
    await tester.tap(find.textContaining("Isha"));
    expect(changes, [("athanTimeAlert_fajr", true), ("athanTimeAlert_isha", false)]);

    await pump(tester, tile(false));
    await tester.tap(find.textContaining("Asr"));
    expect(changes, hasLength(2));
  });

  for (String language in ["en", "ar"]) {
    testWidgets("fits on a narrow phone with large text ($language)", (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.reset);
      AthanAlarmService.isPlaying.value = true;
      addTearDown(() => AthanAlarmService.isPlaying.value = false);
      await pump(tester, AlertPrayersTile(alertKey: "a", settings: const {"a": true}, onChanged: (_, __) {}), language: language, textScale: 2);
      expect(tester.takeException(), isNull);
    });
  }
}
