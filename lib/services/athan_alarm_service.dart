import "dart:io";

import "package:flutter/foundation.dart";
import "package:flutter/services.dart";

// Which alert a user picked sound belongs to: all athans, the athan of one prayer, or the reminder.
// The names are sent as is over the native channel, which keeps one file for each.
enum CustomAudioSlot {
  athan, athanFajr("fajr"), athanDuhr("duhr"), athanAsr("asr"), athanMaghrib("maghrib"), athanIsha("isha"), reminder;

  final String? prayerId;

  const CustomAudioSlot([this.prayerId]);
}

class CustomAudioSelection {
  final String path;
  final String name;

  const CustomAudioSelection({required this.path, required this.name});
}

class AthanAlarmService {
  // Audio preference value meaning "play the file the user picked".
  static const String customAudio = "custom";
  // Audio preference value and native sound name meaning "play the phone's default notification sound".
  static const String systemNotificationAudio = "system_notification";
  static const String defaultAthanAudio = "athan_default";
  // Volume preference values: which of the phone's volumes an alert uses. The alarm volume also works while the phone is muted.
  static const String alarmVolume = "alarm";
  static const String notificationVolume = "notification";

  // Handled by the plugin in packages/athan_alarm, so it also works in background tasks.
  static const MethodChannel _channel = MethodChannel("com.kelownamasjid.kelowna_islamic_center/athan_alarm");
  // Handled by MainActivity, so it only works while the app is open.
  static const MethodChannel _customAudioChannel = MethodChannel("com.kelownamasjid.kelowna_islamic_center/custom_audio");

  // Whether a sound is playing through the native service. Only follows it after watchPlayback was called.
  static final ValueNotifier<bool> isPlaying = ValueNotifier<bool>(false);

  static Future<void> watchPlayback() async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return;
    }

    _channel.setMethodCallHandler((call) async {
      if (call.method == "playbackChanged") {
        isPlaying.value = call.arguments as bool;
      }
    });

    try {
      // An athan may already be playing when the app is opened
      isPlaying.value = await _channel.invokeMethod<bool>("isPlaying") ?? false;
    } catch (error) {
      debugPrint("Could not ask whether an alert is playing: $error");
    }
  }

  static Future<void> stopPlayback() => _channel.invokeMethod<void>("stopPlayback");

  // Turns the athan audio preference into a real raw resource name plus an optional custom file.
  // The resource name is never "custom", so it is always safe to use for resource lookups and as the fallback sound.
  static ({String soundResName, String? soundFilePath}) resolveAthanSound({
    required String audio,
    required String customPath,
  }) {
    if (audio != customAudio) {
      return (soundResName: audio, soundFilePath: null);
    }

    return (soundResName: defaultAthanAudio, soundFilePath: customPath.isEmpty ? null : customPath);
  }

  // The custom file for the pre-athan reminder, or null when the system notification sound should be used.
  static String? resolveReminderSoundFile({
    required String audio,
    required String customPath,
  }) {
    return (audio == customAudio && customPath.isNotEmpty) ? customPath : null;
  }

  // Whether the native service should play the reminder. A notification can only play the default sound, and newer Android versions
  // ignore the alarm volume for one that isn't an alarm.
  static bool playsReminderItself({
    required String? soundFilePath,
    required String volume,
  }) {
    return soundFilePath != null || volume != notificationVolume;
  }

  static Future<bool> isAvailable() async {
    if (!Platform.isAndroid) {
      return false;
    }

    try {
      bool? supported = await _channel.invokeMethod<bool>("isAthanAlarmServiceAvailable");
      return supported ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<void> scheduleAthanAlarm({
    required int id,
    required DateTime triggerAt,
    required String title,
    required String body,
    required String soundResName,
    String? soundFilePath,
    String soundVolume = alarmVolume,
  }) async {
    if (!Platform.isAndroid) {
      return;
    }

    await _channel.invokeMethod<void>("scheduleAthanAlarm", {
      "id": id,
      "triggerAtMillis": triggerAt.millisecondsSinceEpoch,
      "title": title,
      "body": body,
      "soundResName": soundResName,
      "soundFilePath": soundFilePath,
      "soundVolume": soundVolume,
    });
  }

  static Future<void> cancelAthanAlarm(int id) async {
    if (!Platform.isAndroid) {
      return;
    }

    await _channel.invokeMethod<void>("cancelAthanAlarm", {"id": id});
  }

  static Future<void> cancelAthanAlarms(List<int> ids) async {
    if (!Platform.isAndroid) {
      return;
    }

    await _channel.invokeMethod<void>("cancelAthanAlarms", {"ids": ids});
  }

  // Waits until neither the app nor a background task is rescheduling alerts, then keeps the other one out until released.
  // Returns false if there is no lock to take, e.g. on iOS.
  static Future<bool> acquireRescheduleLock() async {
    if (!Platform.isAndroid) {
      return false;
    }

    try {
      return await _channel.invokeMethod<bool>("acquireRescheduleLock") ?? false;
    } catch (error) {
      debugPrint("Rescheduling alerts without a lock: $error");
      return false;
    }
  }

  static Future<void> releaseRescheduleLock() async {
    await _channel.invokeMethod<void>("releaseRescheduleLock");
  }

  static Future<void> triggerTestAthanNow({
    required String title,
    required String body,
    required String soundResName,
    String? soundFilePath,
    String soundVolume = alarmVolume,
  }) async {
    if (!Platform.isAndroid) {
      return;
    }

    await _channel.invokeMethod<void>("triggerTestAthanNow", {
      "title": title,
      "body": body,
      "soundResName": soundResName,
      "soundFilePath": soundFilePath,
      "soundVolume": soundVolume,
    });
  }

  // Opens the system audio picker and copies the chosen file into the app's private storage.
  // Returns null if the user cancelled. Throws a PlatformException with the code
  // "busy", "unsupported_file", "too_large" or "copy_failed" if the file can't be used.
  static Future<CustomAudioSelection?> pickCustomAudio(CustomAudioSlot slot) async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return null;
    }

    Map<String, dynamic>? picked = await _customAudioChannel.invokeMapMethod<String, dynamic>("pickCustomAudio", {"slot": slot.name});
    if (picked == null) {
      return null;
    }

    return CustomAudioSelection(path: picked["path"] as String, name: picked["name"] as String);
  }
}
