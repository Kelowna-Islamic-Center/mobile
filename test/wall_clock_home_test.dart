import "dart:async";
import "dart:convert";

import "package:firebase_core/firebase_core.dart";
// ignore: depend_on_referenced_packages
import "package:firebase_core_platform_interface/test.dart";
import "package:flutter/foundation.dart";
import "package:flutter/material.dart";
import "package:flutter/semantics.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:intl/intl.dart";
import "package:kelowna_islamic_center/config.dart";
import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:kelowna_islamic_center/locales/locale_provider.dart";
import "package:kelowna_islamic_center/sections/announcements/announcements_view.dart";
import "package:kelowna_islamic_center/sections/home_screen_view.dart";
import "package:kelowna_islamic_center/sections/prayer/iftar_countdown.dart";
import "package:kelowna_islamic_center/sections/prayer/prayer_view.dart";
import "package:kelowna_islamic_center/sections/settings/settings_controller.dart";
import "package:kelowna_islamic_center/sections/settings/settings_view.dart";
import "package:kelowna_islamic_center/sections/wall_clock/flip_card.dart";
import "package:kelowna_islamic_center/sections/wall_clock/moon_phase.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_panel.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_prayer_times.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_settings.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_view.dart";
import "package:kelowna_islamic_center/services/kelowna_timezone.dart";
import "package:kelowna_islamic_center/theme/theme_mode_provider.dart";
import "package:provider/provider.dart";
import "package:shared_preferences/shared_preferences.dart";

void main() {
  const Size portrait = Size(360, 740);
  const Size landscape = Size(740, 360);
  const String messagingChannel = "plugins.flutter.io/firebase_messaging";
  const Map<String, Object> wallClockOn = {WallClockSettings.designKey: WallClockSettings.wallClockDesign};

  // What Android was last told
  late bool barsHidden;
  late bool screenKeptOn;
  late bool nativeFullScreen;
  late int displayCalls;
  // What the user picks as the background
  String? pickedPicture;

  setUp(() async {
    barsHidden = screenKeptOn = nativeFullScreen = false;
    displayCalls = 0;
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();

    TestDefaultBinaryMessenger messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    void mock(String channel, Future<Object?> Function(MethodCall call) handler) =>
        messenger.setMockMethodCallHandler(MethodChannel(channel), handler);

    mock(messagingChannel, (call) async => call.method == "Messaging#getAPNSToken" ? {"token": "token"} : null);
    mock("flutter_timezone", (call) async => {"identifier": "America/Vancouver"});
    mock("flutter.baseflow.com/permissions/methods", (call) async => 1);
    mock("com.kelownamasjid.kelowna_islamic_center/wall_display", (call) async {
      if (call.method == "pickBackground") {
        return pickedPicture == null ? null : {"path": pickedPicture, "name": "photo.jpg"};
      }
      displayCalls++;
      bool enabled = call.arguments["enabled"];
      if (call.method == "setKeepScreenOn") {
        screenKeptOn = enabled;
      } else if (call.method == "setFullScreen") {
        nativeFullScreen = enabled;
      }
      return null;
    });
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == "SystemChrome.setEnabledSystemUIMode") {
        displayCalls++;
        barsHidden = call.arguments == "SystemUiMode.immersiveSticky";
      } else if (call.method == "SystemChrome.setEnabledSystemUIOverlays") {
        displayCalls++;
        barsHidden = (call.arguments as List).length < 2;
      }
      return null;
    });
  });

  Future<void> pumpApp(
    WidgetTester tester, {
    Size size = landscape,
    Map<String, Object> preferences = wallClockOn,
    Locale locale = const Locale("en"),
    double textScale = 1,
    Widget home = const HomeScreenView(),
  }) async {
    // Times cached today, so that nothing is requested from the network
    List<String> times = [
      for (String id in ["fajr", "shurooq", "duhr", "asr", "maghrib", "isha", "jumuah"])
        '{"id":"$id", "start":"1:00 PM", "iqamah":"1:15 PM"}'
    ];
    SharedPreferences.setMockInitialValues({
      "prayerTimeStamp": DateFormat("yyyy-MM-dd").format(KelownaTimezone.now()),
      "prayerTimes": times,
      "prayerTimesNextDay": times,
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
        locale: locale,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: home,
      ),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
  }

  void expectWallClock(bool isShown) {
    expect(find.byType(WallClockView), isShown ? findsOneWidget : findsNothing);
    expect(find.byType(BottomNavigationBar), isShown ? findsNothing : findsOneWidget);
    expect((barsHidden, screenKeptOn, nativeFullScreen), (isShown, isShown, isShown));
  }

  // Not pumpAndSettle, the clock never settles
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  // The sections of the settings page are closed at first
  Future<void> openSection(WidgetTester tester, String title) async {
    Finder header = find.descendant(of: find.widgetWithText(SettingsSection, title), matching: find.byIcon(Icons.expand_more)).first;
    await tester.ensureVisible(header);
    await tester.tap(header);
    await tester.pumpAndSettle();
  }

  Finder menuItem(String label) =>
      find.descendant(of: find.byType(WallClockScreen), matching: find.text(label)).hitTestable();

  // First, because a reschedule started by a widget test would block the queue
  test("the wall clock settings don't reschedule the prayer alerts", () async {
    // A reschedule can't finish in a test, so each one is logged
    List<String> logs = [];
    DebugPrintCallback originalDebugPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) => logs.add(message ?? "");
    addTearDown(() => debugPrint = originalDebugPrint);

    // Everything is set, except for the wall clock
    SharedPreferences.setMockInitialValues({
      for (MapEntry<String, dynamic> entry in Config.defaultSettings.entries) entry.key: entry.value as Object,
      "prayerTimes": [jsonEncode({"id": "fajr", "start": "5:00 AM", "iqamah": "5:30 AM"})],
    });
    SettingsController controller = SettingsController(onSettingsChanged: (_) {});
    await controller.init();
    expect(controller.settings, containsPair(WallClockSettings.sizeKey, "medium"));
    for (MapEntry<String, dynamic> entry in WallClockSettings.defaults.entries) {
      await controller.updateValue(entry.key, entry.value);
    }
    await pumpEventQueue();
    expect(logs, isEmpty);

    // Proves that a reschedule would have been noticed
    await controller.updateValue("preAthanReminderTime", 20);
    await pumpEventQueue();
    expect(logs, isNotEmpty);
  });

  group("Wall clock", () {
    testWidgets("only shows in landscape, and rotating back keeps the standard screen", (tester) async {
      await pumpApp(tester, size: portrait);
      expectWallClock(false);
      expect(displayCalls, 0);
      State prayerView = tester.state(find.byType(PrayerView));

      for ((Size, bool) step in const [
        (landscape, true),
        (portrait, false),
        (Size(550, 300), false),
        (Size(560, 300), true),
        (Size(600, 600), false),
        (landscape, true),
        (portrait, false),
      ]) {
        tester.view.physicalSize = step.$1;
        await settle(tester);
        expectWallClock(step.$2);
      }
      expect(tester.state(find.byType(PrayerView)), same(prayerView));
    });

    testWidgets("fills the screen", (tester) async {
      await pumpApp(tester);
      expectWallClock(true);
      expect(tester.getSize(find.byType(WallClockView)), landscape);

      // The standard screen was never laid out upright here
      tester.view.physicalSize = portrait;
      await settle(tester);
      expectWallClock(false);
    });

    testWidgets("stays when hiding the bars makes an almost square window taller", (tester) async {
      await pumpApp(tester, size: const Size(851, 811));
      expectWallClock(true);
      tester.view.physicalSize = const Size(851, 883);
      await settle(tester);
      expectWallClock(true);
      tester.view.physicalSize = const Size(851, 1000);
      await settle(tester);
      expectWallClock(false);
    });

    testWidgets("never touches the screen when it's off or on iOS", (tester) async {
      await pumpApp(tester, preferences: {});
      expectWallClock(false);
      await tester.pumpWidget(const SizedBox());

      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await pumpApp(tester);
      expectWallClock(false);
      await tester.tap(find.byIcon(Icons.settings));
      await settle(tester);
      expect([for (Element section in find.byType(SettingsSection).evaluate()) (section.widget as SettingsSection).title],
          ["General", "Athan", "Iqamah and announcements", "Information"]);
      expect(find.text("Athan Reminder Alarm"), findsNothing);
      await openSection(tester, "Athan");
      expect(find.text("Athan Reminder Alarm"), findsOneWidget);
      expect(find.textContaining("Pre-Athan"), findsNothing);
      debugDefaultTargetPlatformOverride = null;

      expect(displayCalls, 0);
    });

    testWidgets("a tap shows the menu until another tap or 4 seconds later", (tester) async {
      await pumpApp(tester);
      expect(menuItem("Settings"), findsNothing);

      await tester.tapAt(const Offset(400, 20));
      await settle(tester);
      expect(menuItem("Settings"), findsOneWidget);
      Rect menu = tester.getRect(find.ancestor(of: menuItem("Settings"), matching: find.byType(Material)).first);
      expect(menu, const Rect.fromLTWH(0, 312, 740, 48));
      await tester.pump(const Duration(milliseconds: 3500));
      expect(menuItem("Settings"), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 200));
      await settle(tester);
      expect(menuItem("Settings"), findsNothing);

      // Where the hidden menu would be, then on the prayer times
      await tester.tapAt(const Offset(700, 350));
      await settle(tester);
      expect(menuItem("Settings"), findsOneWidget);
      expectWallClock(true);
      await tester.tapAt(const Offset(60, 100));
      await settle(tester);
      expect(menuItem("Settings"), findsNothing);
    });

    testWidgets("the menu opens the other tabs and settings apply on the way back", (tester) async {
      await pumpApp(tester);
      await tester.tapAt(const Offset(400, 20));
      await settle(tester);
      await tester.tap(menuItem("Settings"));
      await settle(tester);
      expect(find.byType(SettingsView), findsOneWidget);
      expectWallClock(false);

      await tester.tap(find.byIcon(Icons.mosque_rounded));
      await settle(tester);
      expectWallClock(true);

      await tester.tapAt(const Offset(400, 20));
      await settle(tester);
      await tester.tap(menuItem("Settings"));
      await settle(tester);
      await openSection(tester, "Wall clock (landscape)");
      await tester.ensureVisible(find.text("Wall clock"));
      await tester.tap(find.text("Wall clock"));
      await tester.pumpAndSettle();
      await tester.tap(find.text("Standard").last);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.mosque_rounded).last);
      await settle(tester);
      expectWallClock(false);
    });

    testWidgets("an opened announcement leaves it", (tester) async {
      await pumpApp(tester);
      expectWallClock(true);

      ByteData message = const StandardMethodCodec().encodeMethodCall(const MethodCall(
          "Messaging#onMessageOpenedApp", {"data": {"notificationType": "announcements"}}));
      unawaited(tester.binding.defaultBinaryMessenger.handlePlatformMessage(messagingChannel, message, (_) {}));
      await settle(tester);
      expect(find.byType(AnnouncementsView), findsOneWidget);
      expectWallClock(false);
    });

    testWidgets("the bars come back under another page", (tester) async {
      await pumpApp(tester);
      NavigatorState navigator = tester.state(find.byType(Navigator));
      unawaited(navigator.push(MaterialPageRoute<void>(builder: (context) => const Scaffold())));
      await settle(tester);
      expect((barsHidden, screenKeptOn, nativeFullScreen), (false, false, false));

      navigator.pop();
      await settle(tester);
      expectWallClock(true);

      await tester.pumpWidget(const SizedBox());
      expect((barsHidden, screenKeptOn, nativeFullScreen), (false, false, false));
    });

    testWidgets("the screen may turn off in the background, the bars hide again on return", (tester) async {
      await pumpApp(tester);
      void changeState(AppLifecycleState state) => tester.binding.handleAppLifecycleStateChanged(state);

      changeState(AppLifecycleState.inactive);
      expect(screenKeptOn, isTrue);
      changeState(AppLifecycleState.hidden);
      expect(screenKeptOn, isFalse);
      changeState(AppLifecycleState.paused);

      barsHidden = false;
      changeState(AppLifecycleState.hidden);
      changeState(AppLifecycleState.inactive);
      changeState(AppLifecycleState.resumed);
      await tester.pump();
      expectWallClock(true);
    });

    testWidgets("works without the native side", (tester) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel("com.kelownamasjid.kelowna_islamic_center/wall_display"), null);
      await pumpApp(tester);
      expect(find.byType(WallClockView), findsOneWidget);
    });

    testWidgets("a screen reader can open the menu, but not reach it while hidden", (tester) async {
      SemanticsHandle semantics = tester.ensureSemantics();
      await pumpApp(tester);

      expect(find.semantics.byLabel("Settings"), findsNothing);
      tester.semantics.tap(find.semantics.byLabel("Show menu"));
      await settle(tester);
      expect(find.semantics.byLabel("Hide menu"), findsOne);
      expect(
        tester.getSemantics(find.text("Prayer Times").last),
        isSemantics(label: "Prayer Times", isSelected: true, isButton: true, hasTapAction: true),
      );

      tester.semantics.tap(find.semantics.byLabel("Settings"));
      await settle(tester);
      expect(find.byType(SettingsView), findsOneWidget);
      semantics.dispose();
    });
  });

  group("A tap on the wall clock", () {
    const Size tablet = Size(1480, 924);

    // The part's tap, not the one that shows the menu
    void expectNoMenu(WidgetTester tester) => expect(menuItem("Settings"), findsNothing);
    Future<WallClockSettings> saved() async => WallClockSettings.fromPrefs(await SharedPreferences.getInstance());
    Rect times(WidgetTester tester) => tester.getRect(find.byType(WallClockPrayerTimes));
    Finder title(String text) => find.descendant(of: find.byType(WallClockPrayerTimes), matching: find.text(text));
    Finder nextPrayer(WidgetTester tester) =>
        title(const {"fajr": "Fajr", "duhr": "Duhr", "jumuah": "Jumuah"}[tester.widget<WallClockPrayerTimes>(find.byType(WallClockPrayerTimes)).nextPrayerId]!);

    testWidgets("on the clock shows its size and colors", (tester) async {
      await pumpApp(tester, size: tablet);
      FlipCard card() => tester.widget<FlipCard>(find.byType(FlipCard).first);
      expect(card().color, const Color(0xFF232323));
      double width = card().width;

      await tester.tap(find.byType(FlipCard).last);
      await settle(tester);
      expect(find.byType(WallClockPanel), findsOneWidget);
      expectNoMenu(tester);
      // Only a choice changes something
      expect((await saved()).size, WallClockSize.medium);
      for ((String, WallClockSize) option in const [
        ("Large", WallClockSize.large),
        ("Small", WallClockSize.small),
        ("Medium", WallClockSize.medium),
      ]) {
        await tester.tap(find.text(option.$1));
        await settle(tester);
        expect((await saved()).size, option.$2);
        expect(card().width, moreOrLessEquals(width * option.$2.scale / WallClockSize.medium.scale, epsilon: 0.1));
      }

      Finder choices(int index) => find.byWidgetPredicate((widget) => widget is WallClockColorChoices).at(index);
      Finder color(int index, String name) => find.descendant(of: choices(index), matching: find.byTooltip(name));
      await tester.tap(color(0, "Gold"));
      await settle(tester);
      await tester.tap(color(1, "Navy"));
      await settle(tester);
      // From 0% to the middle
      await tester.tapAt(tester.getCenter(find.byType(Slider)));
      await settle(tester);
      expect(((await saved()).clockTextColor, (await saved()).cardColor, (await saved()).cardTransparency),
          (WallClockTextColor.gold, WallClockCardColor.navy, 50));
      expect(card().color, isSameColorAs(WallClockCardColor.navy.color.withValues(alpha: 0.5)));
      expect(card().textColor, WallClockTextColor.gold.forDigits);
      expect(tester.takeException(), isNull);
    });

    testWidgets("on the moon shows its place and size", (tester) async {
      await pumpApp(tester, size: tablet);
      Finder moon = find.byType(MoonPicture);
      double size = tester.getSize(moon).height;
      expect(tester.getTopLeft(moon).dy, greaterThan(tester.getBottomLeft(title("Jumuah")).dy));

      await tester.tap(moon);
      await settle(tester);
      expect(find.descendant(of: find.byType(WallClockPanel), matching: find.text("Moon and Hijri date")), findsOneWidget);
      await tester.tap(find.text("Above"));
      await settle(tester);
      expect((await saved()).skyPosition, WallClockSkyPosition.above);
      expect(tester.getBottomLeft(moon).dy, lessThan(tester.getTopLeft(title("Athan")).dy));
      expect(tester.getTopLeft(moon).dy, greaterThan(0));
      expect(tester.getSize(moon).height, size);

      List<double> sizes = [];
      List<double> dates = [];
      Finder date = find.descendant(of: find.byType(WallClockPrayerTimes), matching: find.textContaining(RegExp(r" 14\d\d$")));
      for ((String, WallClockMoonSize) option in const [
        ("Small", WallClockMoonSize.small),
        ("Medium", WallClockMoonSize.medium),
        ("Large", WallClockMoonSize.large),
        ("Extra large", WallClockMoonSize.extraLarge),
      ]) {
        await tester.tap(find.text(option.$1));
        await settle(tester);
        expect((await saved()).moonSize, option.$2);
        sizes.add(tester.getSize(moon).height);
        dates.add(tester.widget<Text>(date).style!.fontSize!);
      }
      expect(sizes[1], greaterThan(sizes[0] * 1.2));
      expect(sizes[2], greaterThan(sizes[1] * 1.2));
      expect(sizes[2], size);
      expect(sizes[3] / sizes[2], inInclusiveRange(1.2, 1.3));
      expect(dates[3] / dates[2], moreOrLessEquals(1.25));

      await tester.tap(find.text("Below"));
      await settle(tester);
      expect((await saved()).skyPosition, WallClockSkyPosition.below);
      await tester.tap(find.byIcon(Icons.close_rounded));
      await settle(tester);
      expect(find.byType(WallClockPanel), findsNothing);
      expectNoMenu(tester);
    });

    testWidgets("on the next prayer shows the colors", (tester) async {
      await pumpApp(tester, size: tablet);
      await tester.tap(nextPrayer(tester));
      await settle(tester);
      expect(find.text("Next prayer color"), findsOneWidget);
      expect(find.byTooltip("Purple"), findsOneWidget);
      expectWallClock(true);

      await tester.tap(find.byTooltip("Purple"));
      await settle(tester);
      expect(find.byType(WallClockPanel), findsNothing);
      expect((await saved()).accent, WallClockAccent.purple);
      expect(
          find.byWidgetPredicate((widget) =>
              widget is DecoratedBox && (widget.decoration as BoxDecoration?)?.gradient == WallClockAccent.purple.gradient),
          findsOneWidget);
    });

    for (Size size in const [tablet, landscape, Size(640, 300)]) {
      for (Locale locale in AppLocalizations.supportedLocales) {
        testWidgets("on the title shows the choices for the prayer times ($size, $locale)", (tester) async {
          AppLocalizations l10n = await AppLocalizations.delegate.load(locale);
          await pumpApp(tester, size: size, locale: locale, textScale: 1.5);
          bool isArabic = locale.languageCode == "ar";
          expect(times(tester).center.dx > size.width / 2, isArabic);

          await tester.tap(title(l10n.athan));
          await settle(tester);
          expect(find.byType(WallClockPanel), findsOneWidget);
          expect(tester.takeException(), isNull);

          Future<void> choose(Finder option) async {
            await tester.ensureVisible(option);
            await settle(tester);
            await tester.tap(option);
            await settle(tester);
            // Stays open for more than one change
            expect(find.byType(WallClockPanel), findsOneWidget);
          }

          Finder option(String text) => find.descendant(of: find.byType(WallClockPanel), matching: find.text(text));
          await choose(option(isArabic ? l10n.wallClockSideLeft : l10n.wallClockSideRight));
          expect(times(tester).center.dx > size.width / 2, !isArabic);
          await choose(find.byTooltip(l10n.colorName("yellow")));
          await tester.ensureVisible(find.byType(Slider));
          await settle(tester);
          await tester.tapAt(tester.getCenter(find.byType(Slider)));
          await settle(tester);
          expect((await saved()).timesTransparency, 40);
          Finder opacity = find.ancestor(of: title(l10n.asr.split(" - ").first), matching: find.byType(Opacity));
          expect(tester.widget<Opacity>(opacity.first).opacity, moreOrLessEquals(0.6));
          await choose(option(l10n.wallClockShowIqamah));
          await choose(option(l10n.wallClockShowMoon));
          await choose(option(l10n.wallClockShowHijriDate));

          WallClockSettings settings = await saved();
          expect(settings.side, isArabic ? WallClockSide.left : WallClockSide.right);
          expect(settings.textColor, WallClockTextColor.yellow);
          expect((settings.showIqamah, settings.showMoon, settings.showHijriDate), (false, false, false));
          expect(DefaultTextStyle.of(tester.element(title(l10n.asr.split(" - ").first))).style.color, WallClockTextColor.yellow.color);
          expect(tester.takeException(), isNull);

          await tester.tapAt(const Offset(5, 5));
          await settle(tester);
          expect(find.byType(WallClockPanel), findsNothing);
          expectWallClock(true);
        });
      }
    }

    testWidgets("the panel closes with the back button and by itself", (tester) async {
      await pumpApp(tester, size: tablet);
      for (bool isBack in const [true, false]) {
        await tester.tap(title("Athan"));
        await settle(tester);
        expect(find.byType(WallClockPanel), findsOneWidget);
        isBack ? await tester.binding.handlePopRoute() : await tester.pump(const Duration(seconds: 20));
        await settle(tester);
        expect(find.byType(WallClockPanel), findsNothing);
        expectWallClock(true);
      }
    });

    testWidgets("can be made with a screen reader", (tester) async {
      SemanticsHandle semantics = tester.ensureSemantics();
      await pumpApp(tester, size: tablet);
      // As TalkBack does it, with the texts of each part merged
      void tapPart(Pattern label) => tester.semantics.tap(find.semantics.byPredicate((node) =>
          !node.isMergedIntoParent && node.getSemanticsData().hasAction(SemanticsAction.tap) && node.getSemanticsData().label.contains(label)));
      tapPart(RegExp(r" 14\d\d$"));
      await settle(tester);
      expect(find.text("Moon and Hijri date size"), findsOneWidget);
      tester.semantics.tap(find.semantics.byPredicate((node) => node.tooltip == "Close"));
      await settle(tester);
      expect(find.byType(WallClockPanel), findsNothing);
      tapPart(RegExp(r"^Athan"));
      await settle(tester);
      expect(find.byType(WallClockPanel), findsOneWidget);
      semantics.dispose();
    });

    test("every color has a name in both languages, and there are many", () async {
      expect([WallClockAccent.values.length, WallClockTextColor.values.length, WallClockCardColor.values.length], everyElement(greaterThan(12)));
      for (Locale locale in AppLocalizations.supportedLocales) {
        AppLocalizations l10n = await AppLocalizations.delegate.load(locale);
        for (List<Enum> colors in const [WallClockAccent.values, WallClockTextColor.values, WallClockCardColor.values]) {
          Set<String> names = {for (Enum color in colors) l10n.colorName(color.name)};
          expect(names, hasLength(colors.length));
          expect(names, isNot(contains("")));
        }
      }
    });

    test("the cards are only transparent on a picture until the user chooses", () {
      expect(const WallClockSettings().cardTransparency, 0);
      expect(const WallClockSettings(background: WallClockBackground.image).cardTransparency, 20);
      expect(const WallClockSettings(background: WallClockBackground.image, savedCardTransparency: 0).cardTransparency, 0);
    });

    test("every color is easy to read", () {
      double contrast(Color light, Color dark) => (light.computeLuminance() + 0.05) / (dark.computeLuminance() + 0.05);
      for (WallClockAccent accent in WallClockAccent.values) {
        for (Color color in [accent.from, accent.to]) {
          expect(contrast(Colors.white, color), greaterThan(4.5), reason: accent.name);
        }
      }
      Color dimmedPicture = const Color(0xFF555555);
      for (WallClockTextColor color in WallClockTextColor.values) {
        for (WallClockCardColor card in WallClockCardColor.values) {
          expect(contrast(color.forDigits, card.color), greaterThan(4.5), reason: "${color.name} ${card.name}");
          expect(contrast(color.forDigits, Color.lerp(card.color, dimmedPicture, 0.5)!), greaterThan(3), reason: "${color.name} ${card.name}");
        }
        // A white picture after it was dimmed, the text is large
        expect(contrast(color.color, dimmedPicture), greaterThan(3), reason: color.name);
        expect(contrast(color.dimmed, Colors.black), greaterThan(4.5), reason: color.name);
      }
    });
  });

  group("Alert icons", () {
    for (Size size in const [Size(1480, 924), landscape, Size(640, 300)]) {
      for (Locale locale in AppLocalizations.supportedLocales) {
        testWidgets("come with the menu and change one prayer ($size, $locale)", (tester) async {
          await pumpApp(tester, size: size, locale: locale);
          Finder athanOn = find.descendant(of: find.byType(WallClockView), matching: find.byIcon(Icons.volume_up_rounded));
          expect(athanOn, findsNothing);

          await tester.tapAt(Offset(size.width * 0.6, size.height - 5));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          expect(athanOn, findsNWidgets(5));
          expect(tester.takeException(), isNull);
          // The times stay where there is room for a second line
          expect(find.descendant(of: find.byType(WallClockView), matching: find.text("1:15")), findsNWidgets(size.width > 1000 ? 6 : 0));

          // Not in reach of the menu's timer without this tap
          await tester.pump(const Duration(seconds: 3));
          await tester.tap(athanOn.first);
          await tester.pump();
          await tester.pump(const Duration(seconds: 2));
          expect(athanOn, findsNWidgets(4));
          SharedPreferences prefs = await SharedPreferences.getInstance();
          expect(prefs.getBool("athanTimeAlert_fajr"), isFalse);
          expect(prefs.getBool("athanTimeAlert_duhr"), isNull);

          await tester.pump(const Duration(seconds: 3));
          await tester.pump(const Duration(milliseconds: 300));
          expect(athanOn, findsNothing);
        });
      }
    }
  });

  group("Settings", () {
    List<bool> rowsEnabled(WidgetTester tester) => [
          for (String title in [
            "Screen background", "Clock size", "Time format", "Prayer times position", "Next prayer color",
            "Prayer times text color", "Moon and Hijri date position", "Moon and Hijri date size",
            "Clock text color", "Clock background color", "Dim at night",
          ])
            tester.widget<ListTile>(find.widgetWithText(ListTile, title)).enabled,
          for (Element tile in find.byType(TransparencyTile).evaluate()) (tile.widget as TransparencyTile).enabled,
          for (String title in ["Show seconds", "Show date and weekday", "Show iqamah times", "Show moon phase", "Show Hijri date"])
            tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, title)).onChanged != null,
        ];

    testWidgets("the user can pick a picture for the background", (tester) async {
      await pumpApp(tester, home: const SettingsView());
      SharedPreferences prefs = await SharedPreferences.getInstance();

      await openSection(tester, "Wall clock (landscape)");
      Future<void> choosePicture() async {
        await tester.ensureVisible(find.text("Screen background"));
        await tester.tap(find.text(WallClockSettings.fromPrefs(prefs).imagePath.isEmpty ? "Black" : "My picture"));
        await tester.pumpAndSettle();
        await tester.tap(find.text("Choose a picture…").last);
        await tester.pumpAndSettle();
      }

      // Cancelled
      pickedPicture = null;
      await choosePicture();
      expect(WallClockSettings.fromPrefs(prefs).background, WallClockBackground.black);

      pickedPicture = "/missing/background1";
      await choosePicture();
      expect(WallClockSettings.fromPrefs(prefs).background, WallClockBackground.custom);
      expect(find.text("My picture"), findsOneWidget);

      pickedPicture = "/missing/background2";
      await choosePicture();
      expect(WallClockSettings.fromPrefs(prefs).imagePath, "/missing/background2");
    });

    testWidgets("the default picture is shown if the user's own is gone", (tester) async {
      await tester.runAsync(() async {
        await pumpApp(tester, preferences: {
          ...wallClockOn,
          WallClockSettings.backgroundKey: WallClockBackground.custom.name,
          WallClockSettings.imagePathKey: "/missing/background1",
        });
        await Future<void>.delayed(const Duration(milliseconds: 300));
        await tester.pump();
      });
      expect(
          find.byWidgetPredicate((widget) =>
              widget is Image && widget.image is AssetImage && (widget.image as AssetImage).assetName.endsWith("welcome_back.jpg")),
          findsOneWidget);
      tester.takeException();
    });

    testWidgets("are saved, and the rows depend on the design", (tester) async {
      await pumpApp(tester, preferences: {}, home: const SettingsView());
      SharedPreferences prefs = await SharedPreferences.getInstance();
      await openSection(tester, "Wall clock (landscape)");
      expect(rowsEnabled(tester), everyElement(isFalse));

      await tester.ensureVisible(find.text("Standard"));
      await tester.tap(find.text("Standard"));
      await tester.pumpAndSettle();
      await tester.tap(find.text("Wall clock").last);
      await tester.pumpAndSettle();
      expect(rowsEnabled(tester), everyElement(isTrue));

      await tester.ensureVisible(find.text("Medium"));
      await tester.tap(find.text("Medium"));
      await tester.pumpAndSettle();
      await tester.tap(find.text("Large").last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text("Show seconds"));
      await tester.tap(find.text("Show seconds"));
      await tester.pumpAndSettle();

      WallClockSettings saved = WallClockSettings.fromPrefs(prefs);
      expect((saved.isEnabled, saved.size, saved.showSeconds, saved.showDate), (true, WallClockSize.large, false, true));
    });

    testWidgets("the iftar countdown and the Hijri correction don't need the wall clock", (tester) async {
      await pumpApp(tester, size: const Size(400, 2000), preferences: {}, home: const SettingsView());
      SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(WallClockSettings.fromPrefs(prefs).iftarCountdown, IftarCountdown.ramadan);
      await openSection(tester, "General");
      for ((String, String) change in const [("Ramadan only", "Always"), ("None", "1 day later"), ("Always", "Off")]) {
        await tester.tap(find.text(change.$1));
        await tester.pumpAndSettle();
        await tester.tap(find.text(change.$2).last);
        await tester.pumpAndSettle();
      }
      WallClockSettings saved = WallClockSettings.fromPrefs(prefs);
      expect((saved.iftarCountdown, saved.hijriCorrection), (IftarCountdown.off, 1));
    });

    testWidgets("are in sections that open one by one", (tester) async {
      await pumpApp(tester, size: const Size(320, 9000), textScale: 1.5, home: const SettingsView());
      const List<String> sections = [
        "General", "Athan", "Pre-Athan Reminder", "Iqamah and announcements", "Wall clock (landscape)", "Information",
      ];
      expect([for (Element section in find.byType(SettingsSection).evaluate()) (section.widget as SettingsSection).title], sections);
      expect(find.byType(DropdownButton<String>), findsNothing);
      for (String title in sections) {
        int rows = find.byType(ListTile).evaluate().length;
        await openSection(tester, title);
        expect(find.byType(ListTile).evaluate().length, greaterThan(rows + 2), reason: title);
        expect(tester.takeException(), isNull);
      }
      expect(find.text("Moon and Hijri date size"), findsOneWidget);
    });

    testWidgets("fit on a narrow screen with large text", (tester) async {
      for (Locale locale in AppLocalizations.supportedLocales) {
        for (double textScale in const [1, 2]) {
          await pumpApp(tester,
              size: const Size(320, 900),
              locale: locale,
              textScale: textScale,
              home: Scaffold(
                body: SingleChildScrollView(
                  child: WallClockSettingsRows(settings: WallClockSettings.defaults, onChoosePicture: () {}, onChanged: (key, value) {}),
                ),
              ));
          expect(find.byType(DropdownButton<String>), findsNWidgets(12));
          expect(tester.takeException(), isNull, reason: "$locale $textScale");
        }
      }
    });

  });
}
