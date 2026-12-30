import "package:flutter_test/flutter_test.dart";
import "package:kelowna_islamic_center/services/athan_alarm_service.dart";

void main() {
  test("built-in athan sounds keep their resource name and use no file", () {
    var sound = AthanAlarmService.resolveAthanSound(
      audio: "athan_makkah",
      customPath: "/data/athan_custom",
    );

    expect(sound.soundResName, "athan_makkah");
    expect(sound.soundFilePath, isNull);
  });

  test("custom athan sound never uses \"custom\" as a resource name", () {
    var sound = AthanAlarmService.resolveAthanSound(
      audio: AthanAlarmService.customAudio,
      customPath: "/data/athan_custom",
    );
    var missingFile = AthanAlarmService.resolveAthanSound(
      audio: AthanAlarmService.customAudio,
      customPath: "",
    );

    expect(sound.soundResName, "athan_default");
    expect(sound.soundFilePath, "/data/athan_custom");
    expect(missingFile.soundResName, "athan_default");
    expect(missingFile.soundFilePath, isNull);
  });

  test("reminder only uses a file when custom is selected and a file exists",
      () {
    String? resolve(String audio, String customPath) =>
        AthanAlarmService.resolveReminderSoundFile(
          audio: audio,
          customPath: customPath,
        );

    expect(resolve("custom", "/data/reminder_custom"), "/data/reminder_custom");
    expect(resolve("custom", ""), isNull);
    expect(resolve("system_notification", "/data/reminder_custom"), isNull);
  });

  test("only the default reminder sound at notification volume is left to a notification", () {
    bool playsItself(String? soundFilePath, String volume) =>
        AthanAlarmService.playsReminderItself(soundFilePath: soundFilePath, volume: volume);

    expect(playsItself(null, "alarm"), isTrue);
    expect(playsItself("/data/reminder_custom", "alarm"), isTrue);
    expect(playsItself("/data/reminder_custom", "notification"), isTrue);
    expect(playsItself(null, "notification"), isFalse);
  });
}
