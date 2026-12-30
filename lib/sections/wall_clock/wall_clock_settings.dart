import "package:flutter/painting.dart";
import "package:shared_preferences/shared_preferences.dart";

// "image" is the picture that comes with the app, "custom" the user's own
enum WallClockBackground { black, image, custom }

enum WallClockSize {
  small(0.58),
  medium(0.78),
  large(1);

  // Share of the space beside the prayer times that the clock may fill
  final double scale;

  const WallClockSize(this.scale);
}

// "phone" follows the 12/24-hour setting of the device
enum WallClockTimeFormat { phone, h24, h12 }

// Side of the prayer times. "start" is where the language begins, until the user chooses one.
enum WallClockSide {
  start, left, right;

  WallClockSide resolve(TextDirection direction) =>
      this != start ? this : (direction == TextDirection.ltr ? left : right);
}

// Place of the moon and the Hijri date, from the prayer times
enum WallClockSkyPosition { above, below }

// Shrinks further where there is no room for it
enum WallClockMoonSize {
  small(5.5),
  medium(7.5),
  large(10.5);

  // In percent of the screen's width
  final double units;

  const WallClockMoonSize(this.units);
}

// Color of the next prayer. All are dark enough for white text.
enum WallClockAccent {
  green(Color(0xFF14803C), Color(0xFF067A6F)),
  blue(Color(0xFF1D4ED8), Color(0xFF0369A1)),
  purple(Color(0xFF6D28D9), Color(0xFF86198F)),
  red(Color(0xFFB91C1C), Color(0xFF9D174D)),
  orange(Color(0xFFB45309), Color(0xFF9A3412)),
  gray(Color(0xFF4B5563), Color(0xFF374151));

  final Color from;
  final Color to;

  const WallClockAccent(this.from, this.to);

  LinearGradient get gradient => LinearGradient(colors: [from, to]);
}

// Color of the prayer times, except for the next prayer. All are light enough for a dark background.
enum WallClockTextColor {
  gray(Color(0xFFD6D6D6)),
  white(Color(0xFFFFFFFF)),
  yellow(Color(0xFFFCD34D)),
  green(Color(0xFF86EFAC)),
  blue(Color(0xFF93C5FD)),
  orange(Color(0xFFFDBA74));

  final Color color;

  const WallClockTextColor(this.color);

  // For the title above the times
  Color get dimmed => Color.lerp(const Color(0xFF000000), color, 0.76)!;
}

// The user's choices for the wall clock, an alternative design for the prayer screen in landscape.
class WallClockSettings {
  static const String designKey = "landscapeDesign";
  static const String backgroundKey = "wallClockBackground";
  static const String imagePathKey = "wallClockImagePath";
  static const String sizeKey = "wallClockSize";
  static const String timeFormatKey = "wallClockTimeFormat";
  static const String showSecondsKey = "wallClockShowSeconds";
  static const String showDateKey = "wallClockShowDate";
  static const String showIqamahKey = "wallClockShowIqamah";
  static const String showMoonKey = "wallClockShowMoon";
  static const String showHijriDateKey = "wallClockShowHijriDate";
  static const String hijriCorrectionKey = "wallClockHijriCorrection";
  static const String skyPositionKey = "wallClockSkyPosition";
  static const String moonSizeKey = "wallClockMoonSize";
  static const String sideKey = "wallClockSide";
  static const String accentKey = "wallClockAccent";
  static const String textColorKey = "wallClockTextColor";

  static const String standardDesign = "standard";
  static const String wallClockDesign = "wall_clock";

  // Enums are saved by name
  static const Map<String, dynamic> defaults = {
    designKey: standardDesign,
    backgroundKey: "black",
    imagePathKey: "",
    sizeKey: "medium",
    timeFormatKey: "phone",
    showSecondsKey: true,
    showDateKey: true,
    showIqamahKey: true,
    showMoonKey: true,
    showHijriDateKey: true,
    hijriCorrectionKey: "0",
    skyPositionKey: "below",
    moonSizeKey: "large",
    sideKey: "start",
    accentKey: "green",
    textColorKey: "gray",
  };

  final bool isEnabled;
  final WallClockBackground background;
  // Of the user's own picture, empty if there is none
  final String imagePath;
  final WallClockSize size;
  final WallClockTimeFormat timeFormat;
  final bool showSeconds;
  final bool showDate;
  final bool showIqamah;
  final bool showMoon;
  final bool showHijriDate;
  // Days to add to the calculated Hijri date, which can differ from the one announced after a moon sighting
  final int hijriCorrection;
  final WallClockSkyPosition skyPosition;
  final WallClockMoonSize moonSize;
  final WallClockSide side;
  final WallClockAccent accent;
  final WallClockTextColor textColor;

  const WallClockSettings({
    this.isEnabled = false,
    this.background = WallClockBackground.black,
    this.imagePath = "",
    this.size = WallClockSize.medium,
    this.timeFormat = WallClockTimeFormat.phone,
    this.showSeconds = true,
    this.showDate = true,
    this.showIqamah = true,
    this.showMoon = true,
    this.showHijriDate = true,
    this.hijriCorrection = 0,
    this.skyPosition = WallClockSkyPosition.below,
    this.moonSize = WallClockMoonSize.large,
    this.side = WallClockSide.start,
    this.accent = WallClockAccent.green,
    this.textColor = WallClockTextColor.gray,
  });

  factory WallClockSettings.fromPrefs(SharedPreferences prefs) => WallClockSettings(
        isEnabled: prefs.getString(designKey) == wallClockDesign,
        background: WallClockBackground.values.asNameMap()[prefs.getString(backgroundKey)] ?? WallClockBackground.black,
        imagePath: prefs.getString(imagePathKey) ?? "",
        size: WallClockSize.values.asNameMap()[prefs.getString(sizeKey)] ?? WallClockSize.medium,
        timeFormat: WallClockTimeFormat.values.asNameMap()[prefs.getString(timeFormatKey)] ?? WallClockTimeFormat.phone,
        showSeconds: prefs.getBool(showSecondsKey) ?? true,
        showDate: prefs.getBool(showDateKey) ?? true,
        showIqamah: prefs.getBool(showIqamahKey) ?? true,
        showMoon: prefs.getBool(showMoonKey) ?? true,
        showHijriDate: prefs.getBool(showHijriDateKey) ?? true,
        hijriCorrection: int.tryParse(prefs.getString(hijriCorrectionKey) ?? "") ?? 0,
        skyPosition: WallClockSkyPosition.values.asNameMap()[prefs.getString(skyPositionKey)] ?? WallClockSkyPosition.below,
        moonSize: WallClockMoonSize.values.asNameMap()[prefs.getString(moonSizeKey)] ?? WallClockMoonSize.large,
        side: WallClockSide.values.asNameMap()[prefs.getString(sideKey)] ?? WallClockSide.start,
        accent: WallClockAccent.values.asNameMap()[prefs.getString(accentKey)] ?? WallClockAccent.green,
        textColor: WallClockTextColor.values.asNameMap()[prefs.getString(textColorKey)] ?? WallClockTextColor.gray,
      );
}
