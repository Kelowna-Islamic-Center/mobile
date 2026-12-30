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
      );
}
