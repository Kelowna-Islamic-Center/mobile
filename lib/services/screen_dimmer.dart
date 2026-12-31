import "dart:async";
import "dart:math";

import "package:flutter/foundation.dart";

import "package:kelowna_islamic_center/services/athan_alarm_service.dart";
import "package:kelowna_islamic_center/services/wall_display_service.dart";

// Dims the app's window, for the night on the wall clock and to try the setting. The only place that decides how dark it is now.
// Up to a point the display itself gets darker. Beyond that, DimmingLayer covers the app with a black layer.
class ScreenDimmer {
  // In percent. Even the darkest layer leaves the clock readable.
  static const int minDarkness = 10;
  static const int maxDarkness = 100;
  static const int _darkestDisplay = 60;
  static const double _maxLayerOpacity = 0.5;
  // Never 0, some devices switch the display off then
  static const double _minBrightness = 0.01;

  // What shows now, 0 for normal
  static final ValueNotifier<int> darkness = ValueNotifier<int>(0);

  static int _night = 0;
  static int? _preview;
  static int _current = 0;
  static bool _isListening = false;

  static void setNight(int darkness) {
    _night = darkness;
    _update();
  }

  // While the user moves the slider. Null ends it.
  static void setPreview(int? darkness) {
    _preview = darkness;
    _update();
  }

  // Whether the wall clock is dim because of the night
  static bool get isNight => darkness.value > 0 && _preview == null;

  static void _update() {
    if (!_isListening) {
      _isListening = true;
      AthanAlarmService.isPlaying.addListener(_update);
    }

    // Bright while a sound plays, so that the stop button is easy to see
    int next = AthanAlarmService.isPlaying.value ? 0 : _preview ?? _night;
    if (next != _current) {
      _current = next;
      WallDisplayService.setBrightness(next == 0 ? null : getBrightness(next));
    }

    // Afterwards, because the layer can't change while other widgets are being built or removed
    scheduleMicrotask(() => darkness.value = _current);
  }

  // Of the display, from 0 to 1. The eye sees a much smaller difference in bright light, hence the square.
  static double getBrightness(int darkness) =>
      _minBrightness + (1 - _minBrightness) * pow(1 - min(darkness, _darkestDisplay) / _darkestDisplay, 2);

  static double getLayerOpacity(int darkness) =>
      max(0, darkness - _darkestDisplay) / (maxDarkness - _darkestDisplay) * _maxLayerOpacity;
}
