import "package:flutter/material.dart";
import "package:flutter_test/flutter_test.dart";
import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:kelowna_islamic_center/sections/settings/alert_sound_tile.dart";
import "package:kelowna_islamic_center/services/athan_alarm_service.dart";

void main() {
  const String longFileName = "a_very_long_recording_name_that_never_fits_on_a_narrow_phone_screen_2026.mp3";

  Future<void> pumpTile(
    WidgetTester tester, {
    String? selectedSound,
    String customFilePath = "",
    String customFileName = "",
    bool allowCustomFile = true,
    CustomAudioSlot? pickingSlot,
    Locale locale = const Locale("en"),
    double textScale = 1,
    ValueChanged<String>? onSoundSelected,
    VoidCallback? onChooseFile,
  }) async {
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: locale,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: SingleChildScrollView(
          child: AlertSoundTile(
            slot: CustomAudioSlot.athan,
            icon: const Icon(Icons.library_music_rounded),
            title: "Sound",
            description: "Choose a sound",
            enabled: true,
            builtInSounds: const {"athan_default": "Default", "athan_makkah": "Makkah"},
            selectedSound: selectedSound,
            customFilePath: customFilePath,
            customFileName: customFileName,
            allowCustomFile: allowCustomFile,
            pickingSlot: pickingSlot,
            onSoundSelected: onSoundSelected ?? (_) {},
            onChooseFile: onChooseFile ?? () {},
          ),
        ),
      ),
    ));
    await tester.pump();
  }

  DropdownButton<String> dropdown(WidgetTester tester) {
    return tester.widget<DropdownButton<String>>(find.byType(DropdownButton<String>));
  }

  testWidgets("shows the first built-in sound when the stored one is not available", (tester) async {
    for (String? stored in [null, "removed_sound", AthanAlarmService.customAudio]) {
      await pumpTile(tester, selectedSound: stored);
      expect(dropdown(tester).value, "athan_default");
    }
  });

  testWidgets("offers the picked file by name", (tester) async {
    String? selected;
    await pumpTile(
      tester,
      selectedSound: "athan_makkah",
      customFilePath: "/files/athan",
      customFileName: "mine.mp3",
      onSoundSelected: (value) => selected = value,
    );

    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text("mine.mp3").last);
    await tester.pumpAndSettle();

    expect(selected, AthanAlarmService.customAudio);
  });

  testWidgets("choosing a file opens the picker and keeps the current sound shown", (tester) async {
    int pickerOpened = 0;
    String? selected;
    await pumpTile(
      tester,
      selectedSound: AthanAlarmService.customAudio,
      customFilePath: "/files/athan",
      customFileName: "mine.mp3",
      onSoundSelected: (value) => selected = value,
      onChooseFile: () => pickerOpened++,
    );

    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text("Choose a file…").last);
    await tester.pumpAndSettle();

    expect(pickerOpened, 1);
    expect(selected, isNull);
    expect(find.text("mine.mp3"), findsOneWidget);
  });

  testWidgets("hides custom files where they are not supported", (tester) async {
    await pumpTile(
      tester,
      selectedSound: AthanAlarmService.customAudio,
      customFilePath: "/files/athan",
      customFileName: "mine.mp3",
      allowCustomFile: false,
    );

    expect(dropdown(tester).value, "athan_default");
    expect(dropdown(tester).items, hasLength(2));
  });

  testWidgets("blocks changes while a file is being added, with progress only on its own row", (tester) async {
    await pumpTile(tester, pickingSlot: CustomAudioSlot.athan);
    expect(dropdown(tester).onChanged, isNull);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    await pumpTile(tester, pickingSlot: CustomAudioSlot.reminder);
    expect(dropdown(tester).onChanged, isNull);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  for (String language in ["en", "ar"]) {
    testWidgets("long file names fit on a narrow phone with large text ($language)", (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await pumpTile(
        tester,
        selectedSound: AthanAlarmService.customAudio,
        customFilePath: "/files/athan",
        customFileName: longFileName,
        locale: Locale(language),
        textScale: 2,
      );
      await tester.tap(find.byType(DropdownButton<String>));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  }
}
