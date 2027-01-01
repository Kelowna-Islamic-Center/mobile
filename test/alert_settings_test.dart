import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:kelowna_islamic_center/locales/locale_provider.dart";
import "package:kelowna_islamic_center/sections/alert_pause.dart";
import "package:kelowna_islamic_center/sections/settings/alert_sound_tile.dart";
import "package:kelowna_islamic_center/sections/settings/settings_controller.dart";
import "package:kelowna_islamic_center/sections/settings/settings_view.dart";
import "package:kelowna_islamic_center/services/athan_alarm_service.dart";
import "package:kelowna_islamic_center/theme/theme_mode_provider.dart";
import "package:provider/provider.dart";
import "package:shared_preferences/shared_preferences.dart";

void main() {
  // Saving the default would need Firebase
  const Map<String, Object> announcementsOn = {"announcementAlert": true};

  void mockPicker(TestDefaultBinaryMessenger messenger) =>
      messenger.setMockMethodCallHandler(const MethodChannel("com.kelownamasjid.kelowna_islamic_center/custom_audio"), (call) async {
        String slot = call.arguments["slot"];
        return {"path": "/files/$slot", "name": "$slot.mp3"};
      });

  Future<SharedPreferences> pumpSettings(
    WidgetTester tester, {
    Map<String, Object> preferences = const {},
    Size size = const Size(400, 4000),
    Locale locale = const Locale("en"),
    double textScale = 1,
  }) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel("flutter.baseflow.com/permissions/methods"), (call) async => 1);
    mockPicker(tester.binding.defaultBinaryMessenger);
    SharedPreferences.setMockInitialValues({...announcementsOn, ...preferences});
    SharedPreferences prefs = await SharedPreferences.getInstance();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MultiProvider(
      key: UniqueKey(),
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
        home: const SettingsView(),
      ),
    ));
    await tester.pumpAndSettle();
    return prefs;
  }

  // The rows for each prayer are in a part of their own that opens
  Future<void> open(WidgetTester tester, String id) async {
    for (String key in id == "athan" ? ["settings_athan", "settings_athanSounds"] : ["settings_reminder", "settings_reminderTimes"]) {
      Finder header = find.descendant(of: find.byKey(PageStorageKey<String>(key)), matching: find.byIcon(Icons.expand_more)).last;
      await tester.ensureVisible(header);
      await tester.tap(header);
      await tester.pumpAndSettle();
    }
  }

  Future<void> choose<T>(WidgetTester tester, Finder row, String option) async {
    await tester.tap(find.descendant(of: row, matching: find.byWidgetPredicate((widget) => widget is DropdownButton<T>)));
    await tester.pumpAndSettle();
    await tester.tap(find.text(option).last);
    await tester.pumpAndSettle();
  }

  testWidgets("the reminder time of a prayer can differ from the one for all", (tester) async {
    SharedPreferences prefs = await pumpSettings(tester, preferences: {"preAthanReminderAlert": true, "preAthanReminderTime": 20});
    await open(tester, "reminder");
    Finder row(String prayer) => find.widgetWithText(SettingsDropdownTile<int>, prayer);
    for (String prayer in ["Fajr", "Duhr", "Asr", "Maghrib", "Isha", "Jumuah"]) {
      expect(tester.widget<SettingsDropdownTile<int>>(row(prayer)).selected, 0);
    }

    await choose<int>(tester, row("Jumuah"), "45 minutes");
    expect(prefs.getInt("preAthanReminderTime_jumuah"), 45);
    expect(prefs.getInt("preAthanReminderTime"), 20);
    // Readable without opening it
    expect(find.text("Jumuah: 45 minutes"), findsOneWidget);

    await choose<int>(tester, row("Jumuah"), "Same for all");
    expect(prefs.getInt("preAthanReminderTime_jumuah"), 0);
    expect(find.text("Jumuah: 45 minutes"), findsNothing);
  });

  testWidgets("the athan of a prayer can have its own sound or file", (tester) async {
    SharedPreferences prefs = await pumpSettings(tester, preferences: {"athanTimeAlert_isha": false, "athanAudio": "athan_makkah"});
    await open(tester, "athan");
    AlertSoundTile tile(CustomAudioSlot slot) =>
        tester.widget(find.byWidgetPredicate((widget) => widget is AlertSoundTile && widget.slot == slot));
    expect(tile(CustomAudioSlot.athanAsr).selectedSound, "");
    expect(tile(CustomAudioSlot.athanAsr).builtInSounds, hasLength(8));
    expect(tile(CustomAudioSlot.athanIsha).enabled, isFalse);

    await choose<String>(tester, find.byWidget(tile(CustomAudioSlot.athanAsr)), "Medina");
    expect(prefs.getString("athanAudio_asr"), "athan_medina");
    expect(prefs.getString("athanAudio"), "athan_makkah");
    expect(find.text("Asr: Medina"), findsOneWidget);
  });

  test("a picked file is only used by the alert it was picked for", () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    mockPicker(TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger);
    SharedPreferences.setMockInitialValues({...announcementsOn, "athanAudio": "athan_makkah"});
    SharedPreferences prefs = await SharedPreferences.getInstance();
    SettingsController controller = SettingsController(onSettingsChanged: (_) {});
    await controller.init();

    for (CustomAudioSlot slot in CustomAudioSlot.values) {
      expect(await controller.pickCustomSound(slot), isTrue);
    }
    Map<String, String?> paths = {
      for (String key in ["athanCustomAudioPath", "athanCustomAudioPath_fajr", "athanCustomAudioPath_isha", "preAthanReminderCustomAudioPath"])
        key: prefs.getString(key)
    };
    expect(paths, {
      "athanCustomAudioPath": "/files/athan",
      "athanCustomAudioPath_fajr": "/files/athanFajr",
      "athanCustomAudioPath_isha": "/files/athanIsha",
      "preAthanReminderCustomAudioPath": "/files/reminder",
    });
    expect([for (String key in ["athanAudio", "athanAudio_asr", "preAthanReminderAudio"]) prefs.getString(key)], everyElement("custom"));
  });

  test("an update keeps every earlier choice, and Jumuah starts as Duhr is", () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const Map<String, Object> earlier = {
      "preAthanReminderAlert": true,
      "preAthanReminderTime": 30,
      "preAthanReminderAlert_duhr": false,
      "athanAudio": "custom",
      "athanCustomAudioPath": "/files/athan",
      "athanCustomAudioName": "mine.mp3",
      "iqamahTimeAlertTime": 45,
    };
    SharedPreferences.setMockInitialValues({...announcementsOn, ...earlier});
    SharedPreferences prefs = await SharedPreferences.getInstance();
    await SettingsController(onSettingsChanged: (_) {}).init();
    expect({for (String key in earlier.keys) key: prefs.get(key)}, earlier);
    expect(prefs.getBool("preAthanReminderAlert_jumuah"), isFalse);

    // Saved now, so it no longer follows
    await prefs.setBool("preAthanReminderAlert_duhr", true);
    await SettingsController(onSettingsChanged: (_) {}).init();
    expect(prefs.getBool("preAthanReminderAlert_jumuah"), isFalse);
  });

  testWidgets("everything fits on phones and tablets with large text", (tester) async {
    for (Locale locale in AppLocalizations.supportedLocales) {
      for (Size size in const [Size(320, 9000), Size(1280, 6000)]) {
        await pumpSettings(tester, size: size, locale: locale, textScale: 1.5, preferences: {
          "preAthanReminderAlert": true, "preAthanReminderTime_asr": 45,
          "athanAudio_asr": "custom", "athanCustomAudioPath_asr": "/files/athanAsr",
          "athanCustomAudioName_asr": "a_very_long_recording_name_that_never_fits_on_a_narrow_phone_screen.mp3",
        });
        await open(tester, "athan");
        await open(tester, "reminder");
        expect(find.byType(AlertPauseChoices), findsOneWidget);
        expect(find.byType(AlertSoundTile), findsNWidgets(7));
        expect(find.byType(SettingsDropdownTile<int>), findsNWidgets(7));
        expect(tester.takeException(), isNull, reason: "$locale $size");
      }
    }
  });
}
