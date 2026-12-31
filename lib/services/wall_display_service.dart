import "dart:async";

import "package:flutter/foundation.dart";
import "package:flutter/services.dart";

// Android screen handling and background picture for the wall clock.
// For the screen nothing is awaited between calls, so they reach Android in order and the last one always wins.
class WallDisplayService {
  // Handled by MainActivity
  static const MethodChannel _channel = MethodChannel("com.kelownamasjid.kelowna_islamic_center/wall_display");

  // Hides the phone's own bars and draws around the camera cutout, or restores the way the app starts.
  static void setFullScreen(bool isFullScreen) {
    // Manual with every overlay is what Flutter sets up at launch. Edge to edge would lay out older phones differently.
    unawaited(_logErrors("system bars", isFullScreen
        ? SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky)
        : SystemChrome.setEnabledSystemUIMode(SystemUiMode.manual, overlays: SystemUiOverlay.values)));
    // Second, so that Flutter's change can't undo it
    unawaited(_logErrors("full screen", _channel.invokeMethod<void>("setFullScreen", {"enabled": isFullScreen})));
  }

  static void setKeepScreenOn(bool isOn) {
    unawaited(_logErrors("keep screen on", _channel.invokeMethod<void>("setKeepScreenOn", {"enabled": isOn})));
  }

  // Of the app's window only, from 0 to 1. Null goes back to the brightness of the device, which this never exceeds.
  static void setBrightness(double? level) {
    unawaited(_logErrors("brightness", _channel.invokeMethod<void>("setBrightness", {"level": level})));
  }

  // Opens the system file picker and copies the chosen picture into the app's private storage. Returns its path, or null if the
  // user cancelled. Throws a PlatformException with the same codes as AthanAlarmService.pickCustomAudio if it can't be used.
  static Future<String?> pickBackground() async =>
      (await _channel.invokeMapMethod<String, dynamic>("pickBackground"))?["path"] as String?;

  // The clock works without any of this, so a failure is only logged
  static Future<void> _logErrors(String name, Future<void> call) async {
    try {
      await call;
    } catch (error) {
      debugPrint("Wall clock display change \"$name\" failed: $error");
    }
  }
}
