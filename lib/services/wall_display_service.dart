import "dart:async";

import "package:flutter/foundation.dart";
import "package:flutter/services.dart";

// Android screen handling for the wall clock.
// Nothing is awaited between calls, so they reach Android in order and the last one always wins.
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

  // The clock works without any of this, so a failure is only logged
  static Future<void> _logErrors(String name, Future<void> call) async {
    try {
      await call;
    } catch (error) {
      debugPrint("Wall clock display change \"$name\" failed: $error");
    }
  }
}
