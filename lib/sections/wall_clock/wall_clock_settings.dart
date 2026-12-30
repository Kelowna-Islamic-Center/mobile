import "package:shared_preferences/shared_preferences.dart";

enum WallClockBackground { black, image }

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
  static const String sizeKey = "wallClockSize";
  static const String timeFormatKey = "wallClockTimeFormat";
  static const String showSecondsKey = "wallClockShowSeconds";
  static const String showDateKey = "wallClockShowDate";

  static const String standardDesign = "standard";
  static const String wallClockDesign = "wall_clock";

  // Enums are saved by name
  static const Map<String, dynamic> defaults = {
    designKey: standardDesign,
    backgroundKey: "black",
    sizeKey: "medium",
    timeFormatKey: "phone",
    showSecondsKey: true,
    showDateKey: true,
  };

  final bool isEnabled;
  final WallClockBackground background;
  final WallClockSize size;
  final WallClockTimeFormat timeFormat;
  final bool showSeconds;
  final bool showDate;

  const WallClockSettings({
    this.isEnabled = false,
    this.background = WallClockBackground.black,
    this.size = WallClockSize.medium,
    this.timeFormat = WallClockTimeFormat.phone,
    this.showSeconds = true,
    this.showDate = true,
  });

  factory WallClockSettings.fromPrefs(SharedPreferences prefs) => WallClockSettings(
        isEnabled: prefs.getString(designKey) == wallClockDesign,
        background: WallClockBackground.values.asNameMap()[prefs.getString(backgroundKey)] ?? WallClockBackground.black,
        size: WallClockSize.values.asNameMap()[prefs.getString(sizeKey)] ?? WallClockSize.medium,
        timeFormat: WallClockTimeFormat.values.asNameMap()[prefs.getString(timeFormatKey)] ?? WallClockTimeFormat.phone,
        showSeconds: prefs.getBool(showSecondsKey) ?? true,
        showDate: prefs.getBool(showDateKey) ?? true,
      );
}
