import "dart:async";

import "package:firebase_core/firebase_core.dart";
// ignore: depend_on_referenced_packages
import "package:firebase_core_platform_interface/test.dart";
import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:intl/date_symbol_data_local.dart";
import "package:intl/intl.dart";
import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:kelowna_islamic_center/locales/locale_provider.dart";
import "package:kelowna_islamic_center/sections/alert_stop_button.dart";
import "package:kelowna_islamic_center/sections/home_screen_view.dart";
import "package:kelowna_islamic_center/sections/settings/settings_view.dart";
import "package:kelowna_islamic_center/sections/wall_clock/night_dimming.dart";
import "package:kelowna_islamic_center/sections/wall_clock/night_schedule.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_panel.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_settings.dart";
import "package:kelowna_islamic_center/services/athan_alarm_service.dart";
import "package:kelowna_islamic_center/services/kelowna_timezone.dart";
import "package:kelowna_islamic_center/services/screen_dimmer.dart";
import "package:kelowna_islamic_center/theme/theme_mode_provider.dart";
import "package:provider/provider.dart";
import "package:shared_preferences/shared_preferences.dart";
import "package:timezone/timezone.dart" as tz;

void main() {
  const Size landscape = Size(740, 360);
  // Darker than the display alone can be
  const int darkness = 80;
  const double dark = 0.01;

  // The brightness that Android was told, in order. Null is the normal one.
  late List<double?> levels;

  tz.TZDateTime at(int day, int hour, [int minute = 0, int second = 0]) =>
      tz.TZDateTime(KelownaTimezone.location, 2027, 1, day, hour, minute, second);

  setUpAll(() => initializeDateFormatting());
  setUp(() async {
    levels = [];
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    void mock(String channel, Object? Function(MethodCall call) answer) => TestDefaultBinaryMessengerBinding.instance
        .defaultBinaryMessenger.setMockMethodCallHandler(MethodChannel(channel), (call) async => answer(call));
    mock("plugins.flutter.io/firebase_messaging", (call) => null);
    mock("flutter_timezone", (call) => {"identifier": "America/Vancouver"});
    mock("flutter.baseflow.com/permissions/methods", (call) => 1);
    mock("com.kelownamasjid.kelowna_islamic_center/wall_display", (call) {
      if (call.method == "setBrightness") {
        levels.add(call.arguments["level"]);
      }
      return null;
    });
  });
  tearDown(() => AthanAlarmService.isPlaying.value = false);

  Future<void> pumpApp(WidgetTester tester, Widget home, {Map<String, Object> preferences = const {}, Size size = landscape}) async {
    List<String> times = [
      for ((String, String) prayer in const [
        ("fajr", "6:10 AM"), ("shurooq", "7:50 AM"), ("duhr", "12:20 PM"), ("asr", "2:20 PM"),
        ("maghrib", "4:10 PM"), ("isha", "5:40 PM"), ("jumuah", "12:20 PM"),
      ])
        '{"id":"${prayer.$1}", "start":"${prayer.$2}", "iqamah":"${prayer.$2}"}'
    ];
    SharedPreferences.setMockInitialValues({
      "announcementAlert": true,
      "prayerTimeStamp": DateFormat("yyyy-MM-dd").format(KelownaTimezone.serverTime(KelownaTimezone.now())),
      "prayerTimes": times,
      "prayerTimesNextDay": times,
      WallClockSettings.designKey: WallClockSettings.wallClockDesign,
      ...preferences,
    });
    SharedPreferences prefs = await SharedPreferences.getInstance();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (context) => ThemeModeProvider(prefs: prefs)),
        ChangeNotifierProvider(create: (context) => LocaleProvider(prefs: prefs)),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => AlertStopButton(child: DimmingLayer(child: child!)),
        home: home,
      ),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
  }

  // The clock passes together with the time of the test
  Future<void> pumpClock(WidgetTester tester, tz.TZDateTime start,
      {NightMode mode = NightMode.hours, Map<String, Object> preferences = const {}}) async {
    DateTime testStart = tester.binding.clock.now();
    DateTime readNow() => start.add(tester.binding.clock.now().difference(testStart));
    await pumpApp(
        tester,
        WallClockScreen(
          settings: WallClockSettings(isEnabled: true, night: NightSchedule(mode: mode), nightDarkness: darkness),
          onTabSelected: (index) {},
          onSettingsChanged: () {},
          now: readNow,
        ),
        preferences: preferences);
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  double layerOf(WidgetTester tester) => tester
      .widget<AnimatedOpacity>(find.descendant(of: find.byType(DimmingLayer), matching: find.byType(AnimatedOpacity)).last)
      .opacity;

  void expectDim(WidgetTester tester, bool isDim) {
    expect(levels.lastOrNull, isDim ? dark : null);
    expect(layerOf(tester), isDim ? closeTo(0.25, 0.001) : 0);
  }

  Finder menu() => find.text("Settings").hitTestable();

  test("one slider goes from the display's brightness to the black layer", () {
    double last = 1;
    for (int value = ScreenDimmer.minDarkness; value <= ScreenDimmer.maxDarkness; value += 5) {
      double brightness = ScreenDimmer.getBrightness(value);
      double opacity = ScreenDimmer.getLayerOpacity(value);
      // Never 0, and the layer only comes at the darkest display
      expect(brightness, greaterThanOrEqualTo(0.01));
      expect(opacity == 0 || brightness == 0.01, isTrue);
      expect(brightness * (1 - opacity), lessThan(last), reason: "$value");
      last = brightness * (1 - opacity);
    }
  });

  test("the clock stays readable at the darkest setting", () {
    double luminanceOf(Color color) =>
        Color.lerp(color, Colors.black, ScreenDimmer.getLayerOpacity(ScreenDimmer.maxDarkness))!.computeLuminance();
    double contrast = (luminanceOf(WallClockTextColor.gray.forDigits) + 0.05) / (luminanceOf(WallClockCardColor.gray.color) + 0.05);
    // What is recommended for large text
    expect(contrast, greaterThan(3));
  });

  group("The wall clock", () {
    testWidgets("gets dim and bright by itself at the right minute", (tester) async {
      for ((NightMode, tz.TZDateTime, tz.TZDateTime) step in [
        (NightMode.hours, at(5, 21, 59, 50), at(6, 5, 59, 50)),
        (NightMode.prayers, at(5, 18, 9, 50), at(6, 6, 9, 50)),
      ]) {
        levels.clear();
        await pumpClock(tester, step.$2, mode: step.$1);
        await tester.pump(const Duration(seconds: 8));
        expect(levels, isEmpty);
        await tester.pump(const Duration(seconds: 3));
        await settle(tester);
        expectDim(tester, true);
        await tester.pumpWidget(const SizedBox());

        levels.clear();
        await pumpClock(tester, step.$3, mode: step.$1);
        expectDim(tester, true);
        await tester.pump(const Duration(seconds: 11));
        await settle(tester);
        expectDim(tester, false);
        expect(levels, [dark, null]);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets("stays bright when it's off, or without prayer times", (tester) async {
      await pumpClock(tester, at(5, 23), mode: NightMode.off);
      await tester.pump(const Duration(minutes: 2));
      await tester.pumpWidget(const SizedBox());
      await pumpClock(tester, at(5, 23), mode: NightMode.prayers, preferences: const {"prayerTimes": <String>[], "prayerTimesNextDay": <String>[]});
      await tester.pump(const Duration(minutes: 2));
      expect(levels, isEmpty);
    });

    testWidgets("follows old saved prayer times without a connection", (tester) async {
      await pumpClock(tester, at(5, 23), mode: NightMode.prayers, preferences: const {"prayerTimeStamp": "2026-12-01"});
      await settle(tester);
      expectDim(tester, true);
    });

    testWidgets("the first touch only brightens, for 30 seconds after the last one", (tester) async {
      await pumpClock(tester, at(5, 23));
      // On the clock, the next prayer and the background
      for (Offset place in const [Offset(400, 180), Offset(100, 150), Offset(735, 355)]) {
        expectDim(tester, true);
        await tester.tapAt(place);
        await settle(tester);
        expectDim(tester, false);
        expect(menu(), findsNothing);
        expect(find.byType(WallClockPanel), findsNothing);
        await tester.pump(const Duration(seconds: 29));
        expectDim(tester, false);
        await tester.pump(const Duration(seconds: 1));
        await settle(tester);
      }

      await tester.tapAt(const Offset(735, 355));
      await tester.pump(const Duration(seconds: 20));
      await tester.tapAt(const Offset(735, 355));
      await settle(tester);
      expect(menu(), findsOneWidget);
      await tester.pump(const Duration(seconds: 29));
      expectDim(tester, false);
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      expectDim(tester, true);
    });

    testWidgets("a touch shortly before the night counts as well", (tester) async {
      await pumpClock(tester, at(5, 21, 59, 50));
      await tester.tapAt(const Offset(735, 355));
      await tester.pump(const Duration(seconds: 15));
      expect(levels, isEmpty);
      await tester.pump(const Duration(seconds: 16));
      await settle(tester);
      expectDim(tester, true);
    });

    testWidgets("stays bright while a panel or the menu is open, and a screen reader reaches it in the dark", (tester) async {
      SemanticsHandle semantics = tester.ensureSemantics();
      await pumpClock(tester, at(5, 23));
      expectDim(tester, true);
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(accessibleNavigation: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await settle(tester);
      tester.semantics.tap(find.semantics.byLabel("Show menu"));
      await settle(tester);
      expect(menu(), findsOneWidget);
      await tester.pump(const Duration(minutes: 2));
      expectDim(tester, false);

      tester.semantics.tap(find.semantics.byLabel("Pause alerts"));
      await settle(tester);
      await tester.pump(const Duration(minutes: 2));
      expect(find.byType(WallClockPanel), findsOneWidget);
      expectDim(tester, false);

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump(const Duration(seconds: 31));
      await settle(tester);
      expectDim(tester, true);
      semantics.dispose();
    });

    testWidgets("is bright while a sound plays, with a stop button that works at once", (tester) async {
      int stops = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel("com.kelownamasjid.kelowna_islamic_center/athan_alarm"), (call) async {
        if (call.method == "stopPlayback") {
          stops++;
          AthanAlarmService.isPlaying.value = false;
        }
        return null;
      });
      await pumpClock(tester, at(5, 23));
      AthanAlarmService.isPlaying.value = true;
      await settle(tester);
      expectDim(tester, false);
      // Ends by itself
      AthanAlarmService.isPlaying.value = false;
      await settle(tester);
      expectDim(tester, true);

      AthanAlarmService.isPlaying.value = true;
      await settle(tester);
      // Never below the layer
      expect(find.text("Stop"), findsOneWidget);
      expect(find.descendant(of: find.byType(DimmingLayer), matching: find.text("Stop")), findsNothing);
      await tester.tap(find.text("Stop"));
      await settle(tester);
      expect(stops, 1);
      expectDim(tester, false);
      await tester.pump(const Duration(seconds: 30));
      await settle(tester);
      expectDim(tester, true);
    });

    testWidgets("is only dim in front", (tester) async {
      DateTime time = KelownaTimezone.now();
      int minutes = time.hour * 60 + time.minute;
      await pumpApp(tester, const HomeScreenView(), preferences: {
        WallClockSettings.nightModeKey: NightMode.hours.name,
        WallClockSettings.nightStartKey: (minutes - 60) % 1440,
        WallClockSettings.nightEndKey: (minutes + 60) % 1440,
        WallClockSettings.nightDarknessKey: darkness,
      });
      expectDim(tester, true);

      // Portrait
      tester.view.physicalSize = const Size(360, 740);
      await settle(tester);
      expectDim(tester, false);
      tester.view.physicalSize = landscape;
      await settle(tester);
      expectDim(tester, true);

      // Another page
      NavigatorState navigator = tester.state(find.byType(Navigator));
      unawaited(navigator.push(MaterialPageRoute<void>(builder: (context) => const Scaffold())));
      await settle(tester);
      expectDim(tester, false);
      navigator.pop();
      await settle(tester);
      // The page takes a moment to leave
      await tester.pump(const Duration(seconds: 1));
      expectDim(tester, true);

      // The background, and right again before the next frame
      void changeState(AppLifecycleState state) => tester.binding.handleAppLifecycleStateChanged(state);
      changeState(AppLifecycleState.inactive);
      expect(levels.last, dark);
      changeState(AppLifecycleState.hidden);
      expect(levels.last, isNull);
      changeState(AppLifecycleState.paused);
      changeState(AppLifecycleState.hidden);
      changeState(AppLifecycleState.inactive);
      expect(levels.last, dark);
      changeState(AppLifecycleState.resumed);

      // The settings tab
      await tester.pump();
      await tester.tapAt(const Offset(735, 355));
      await settle(tester);
      await tester.tapAt(const Offset(735, 355));
      await settle(tester);
      await tester.tap(menu());
      await settle(tester);
      expect(find.byType(SettingsView), findsOneWidget);
      await tester.pump(const Duration(minutes: 1));
      expectDim(tester, false);

      // Back to the wall clock, then the app closes
      await tester.tap(find.byIcon(Icons.mosque_rounded).first);
      await settle(tester);
      await tester.pump(const Duration(seconds: 31));
      await settle(tester);
      expectDim(tester, true);
      await tester.pumpWidget(const SizedBox());
      expect(levels.last, isNull);
    });
  });

  group("The slider", () {
    Finder slider = find.byType(NightDarknessTile);
    Future<void> openSettings(WidgetTester tester, Widget home) async {
      await pumpApp(tester, home, size: const Size(800, 4000), preferences: {WallClockSettings.nightModeKey: NightMode.hours.name});
      await tester.tap(find.text("Wall clock (landscape)"));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
    }

    testWidgets("shows the result on the settings page while it moves, then the normal brightness", (tester) async {
      await openSettings(tester, const Scaffold(body: SettingsView()));
      Rect track = tester.getRect(find.descendant(of: slider, matching: find.byType(Slider)));
      TestGesture gesture = await tester.startGesture(track.center);
      await gesture.moveTo(Offset(track.right - 1, track.center.dy));
      await settle(tester);
      expect(levels.last, dark);
      expect(layerOf(tester), 0.5);
      expect((await SharedPreferences.getInstance()).getInt(WallClockSettings.nightDarknessKey), 100);
      // Held still
      await tester.pump(const Duration(seconds: 5));
      expect(layerOf(tester), 0.5);

      await gesture.up();
      await tester.pump(const Duration(milliseconds: 1500));
      expect(levels.last, dark);
      await tester.pump(const Duration(milliseconds: 600));
      await settle(tester);
      expect((levels.last, layerOf(tester)), (null, 0));
    });

    testWidgets("doesn't leave the app dim when the page closes", (tester) async {
      await openSettings(tester, const Scaffold(body: SettingsView()));
      await tester.tap(find.descendant(of: slider, matching: find.byType(Slider)));
      await tester.pump();
      expect(levels.last, isNotNull);
      await tester.pumpWidget(const SizedBox());
      expect(levels.last, isNull);
      await tester.pump();
      expect(ScreenDimmer.darkness.value, 0);
    });

    testWidgets("also works on the wall clock, whose panel is bright otherwise", (tester) async {
      await pumpClock(tester, at(5, 23));
      await tester.tapAt(const Offset(735, 355));
      await tester.pump();
      await tester.tapAt(const Offset(400, 180));
      await settle(tester);
      await tester.ensureVisible(slider);
      expectDim(tester, false);
      await tester.tap(find.descendant(of: slider, matching: find.byType(Slider)));
      await settle(tester);
      expect(levels.last, isNotNull);
      // The panel can still be used
      await tester.tap(find.descendant(of: slider, matching: find.byType(Slider)));
      expect(find.byType(WallClockPanel), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 2100));
      await settle(tester);
      expectDim(tester, false);
    });
  });

  testWidgets("the settings show the rows for the chosen kind of night and save them", (tester) async {
    await pumpApp(tester, const Scaffold(body: SettingsView()), size: const Size(800, 4000));
    await tester.tap(find.text("Wall clock (landscape)"));
    await tester.pumpAndSettle();
    expect(find.byType(NightDarknessTile), findsNothing);

    Future<void> choose(String from, String to) async {
      await tester.tap(find.text(from).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(to).last);
      await tester.pumpAndSettle();
    }
    Finder mode = find.descendant(of: find.widgetWithText(ListTile, "Dim at night"), matching: find.byType(DropdownButton<String>));
    await tester.tap(mode);
    await tester.pumpAndSettle();
    await tester.tap(find.text("Fixed hours").last);
    await tester.pumpAndSettle();
    expect(find.text("10:00 PM"), findsOneWidget);
    await tester.tap(find.text("6:00 AM"));
    await tester.pumpAndSettle();
    await tester.tap(find.text("PM"));
    await tester.tap(find.text("OK"));
    await tester.pumpAndSettle();
    SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt(WallClockSettings.nightEndKey), 18 * 60);

    await choose("Fixed hours", "Isha to Fajr");
    expect(find.text("Ends at"), findsNothing);
    await tester.tap(find.descendant(of: find.widgetWithText(ListTile, "Starts after Isha"), matching: find.byType(DropdownButton<int>)));
    await tester.pumpAndSettle();
    await tester.tap(find.text("0 minutes").last);
    await tester.pumpAndSettle();
    NightSchedule night = WallClockSettings.fromPrefs(prefs).night;
    expect((night.mode, night.start, night.end, night.ishaDelay), (NightMode.prayers, 22 * 60, 18 * 60, 0));
  });
}
