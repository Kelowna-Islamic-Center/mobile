import "dart:math";

import "package:flutter/painting.dart";
import "package:shared_preferences/shared_preferences.dart";

import "package:kelowna_islamic_center/sections/prayer/iftar_countdown.dart";
import "package:kelowna_islamic_center/sections/wall_clock/night_schedule.dart";
import "package:kelowna_islamic_center/services/screen_dimmer.dart";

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

// Of the moon and the Hijri date. The moon shrinks further where there is no room for it.
enum WallClockMoonSize {
  small(5.5, textScale: 0.8),
  medium(7.5, textScale: 0.9),
  large(10.5, textScale: 1),
  extraLarge(13.1, textScale: 1.25);

  // Of the moon, in percent of the screen's width
  final double units;
  final double textScale;

  const WallClockMoonSize(this.units, {required this.textScale});
}

// Color of the next prayer. All are dark enough for white text.
enum WallClockAccent {
  green(Color(0xFF14803C), Color(0xFF067A6F)),
  teal(Color(0xFF0F766E), Color(0xFF155E75)),
  skyBlue(Color(0xFF0369A1), Color(0xFF0E7490)),
  blue(Color(0xFF1D4ED8), Color(0xFF0369A1)),
  navy(Color(0xFF1E3A8A), Color(0xFF1E40AF)),
  indigo(Color(0xFF4338CA), Color(0xFF3730A3)),
  purple(Color(0xFF6D28D9), Color(0xFF86198F)),
  pink(Color(0xFFBE185D), Color(0xFFA21CAF)),
  red(Color(0xFFB91C1C), Color(0xFF9D174D)),
  maroon(Color(0xFF7F1D1D), Color(0xFF881337)),
  orange(Color(0xFFB45309), Color(0xFF9A3412)),
  gold(Color(0xFF8A6508), Color(0xFF854D0E)),
  brown(Color(0xFF78350F), Color(0xFF5B3A1E)),
  olive(Color(0xFF4D7C0F), Color(0xFF3F6212)),
  gray(Color(0xFF4B5563), Color(0xFF374151));

  final Color from;
  final Color to;

  const WallClockAccent(this.from, this.to);

  LinearGradient get gradient => LinearGradient(colors: [from, to]);
}

// Color of the prayer times, except for the next prayer, and of the clock. All are light enough for a dark background.
enum WallClockTextColor {
  gray(Color(0xFFD6D6D6)),
  white(Color(0xFFFFFFFF)),
  cream(Color(0xFFFEF3C7)),
  yellow(Color(0xFFFCD34D)),
  gold(Color(0xFFE5B94E)),
  orange(Color(0xFFFDBA74)),
  coral(Color(0xFFFCA5A5)),
  pink(Color(0xFFF9A8D4)),
  lavender(Color(0xFFC4B5FD)),
  blue(Color(0xFF93C5FD)),
  skyBlue(Color(0xFF7DD3FC)),
  turquoise(Color(0xFF5EEAD4)),
  green(Color(0xFF86EFAC)),
  lime(Color(0xFFBEF264));

  final Color color;

  const WallClockTextColor(this.color);

  // For the title above the times
  Color get dimmed => Color.lerp(const Color(0xFF000000), color, 0.76)!;

  // The digits of the clock are much larger than any other text, so they look brighter
  Color get forDigits => Color.lerp(const Color(0xFF000000), color, 0.94)!;
}

// Background of the flip clock's cards. All are dark enough for each of the text colors.
enum WallClockCardColor {
  gray(Color(0xFF232323)),
  black(Color(0xFF080808)),
  slate(Color(0xFF1E293B)),
  navy(Color(0xFF172554)),
  blue(Color(0xFF1E3A8A)),
  indigo(Color(0xFF312E81)),
  purple(Color(0xFF3B0764)),
  pink(Color(0xFF500724)),
  red(Color(0xFF7F1D1D)),
  maroon(Color(0xFF450A0A)),
  brown(Color(0xFF3B2314)),
  olive(Color(0xFF2F3E12)),
  green(Color(0xFF0F4526)),
  teal(Color(0xFF0F4240));

  final Color color;

  const WallClockCardColor(this.color);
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
  static const String timesTransparencyKey = "wallClockTimesTransparency";
  static const String clockTextColorKey = "wallClockClockTextColor";
  static const String cardColorKey = "wallClockCardColor";
  static const String cardTransparencyKey = "wallClockCardTransparency";
  static const String nightModeKey = "wallClockNightMode";
  // Minutes since midnight
  static const String nightStartKey = "wallClockNightStart";
  static const String nightEndKey = "wallClockNightEnd";
  static const String nightIshaDelayKey = "wallClockNightIshaDelay";
  static const String nightDarknessKey = "wallClockNightDarkness";

  // In percent. The prayer times can't disappear.
  static const int maxTimesTransparency = 80;
  static const int maxCardTransparency = 100;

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
    IftarCountdown.settingKey: "ramadan",
    skyPositionKey: "below",
    moonSizeKey: "large",
    sideKey: "start",
    accentKey: "green",
    textColorKey: "gray",
    timesTransparencyKey: 0,
    clockTextColorKey: "gray",
    cardColorKey: "gray",
    // Depends on the background until the user chooses one
    cardTransparencyKey: -1,
    nightModeKey: "off",
    nightStartKey: 22 * 60,
    nightEndKey: 6 * 60,
    nightIshaDelayKey: 30,
    nightDarknessKey: 50,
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
  // This and the correction also apply to the standard design
  final IftarCountdown iftarCountdown;
  final WallClockSkyPosition skyPosition;
  final WallClockMoonSize moonSize;
  final WallClockSide side;
  final WallClockAccent accent;
  final WallClockTextColor textColor;
  // In percent, see [cardTransparency] for the one of the cards
  final int timesTransparency;
  final WallClockTextColor clockTextColor;
  final WallClockCardColor cardColor;
  final int savedCardTransparency;
  final NightSchedule night;
  // In percent, see [ScreenDimmer]
  final int nightDarkness;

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
    this.iftarCountdown = IftarCountdown.ramadan,
    this.skyPosition = WallClockSkyPosition.below,
    this.moonSize = WallClockMoonSize.large,
    this.side = WallClockSide.start,
    this.accent = WallClockAccent.green,
    this.textColor = WallClockTextColor.gray,
    this.timesTransparency = 0,
    this.clockTextColor = WallClockTextColor.gray,
    this.cardColor = WallClockCardColor.gray,
    this.savedCardTransparency = -1,
    this.night = const NightSchedule(),
    this.nightDarkness = 50,
  });

  int get cardTransparency => resolveCardTransparency(savedCardTransparency, background);

  // The picture shines through a little, unless the user decides otherwise
  static int resolveCardTransparency(int saved, WallClockBackground background) =>
      saved >= 0 ? min(saved, maxCardTransparency) : (background == WallClockBackground.black ? 0 : 20);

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
        iftarCountdown: IftarCountdown.fromPrefs(prefs),
        skyPosition: WallClockSkyPosition.values.asNameMap()[prefs.getString(skyPositionKey)] ?? WallClockSkyPosition.below,
        moonSize: WallClockMoonSize.values.asNameMap()[prefs.getString(moonSizeKey)] ?? WallClockMoonSize.large,
        side: WallClockSide.values.asNameMap()[prefs.getString(sideKey)] ?? WallClockSide.start,
        accent: WallClockAccent.values.asNameMap()[prefs.getString(accentKey)] ?? WallClockAccent.green,
        textColor: WallClockTextColor.values.asNameMap()[prefs.getString(textColorKey)] ?? WallClockTextColor.gray,
        timesTransparency: (prefs.getInt(timesTransparencyKey) ?? 0).clamp(0, maxTimesTransparency),
        clockTextColor: WallClockTextColor.values.asNameMap()[prefs.getString(clockTextColorKey)] ?? WallClockTextColor.gray,
        cardColor: WallClockCardColor.values.asNameMap()[prefs.getString(cardColorKey)] ?? WallClockCardColor.gray,
        savedCardTransparency: prefs.getInt(cardTransparencyKey) ?? -1,
        night: NightSchedule(
          mode: NightMode.values.asNameMap()[prefs.getString(nightModeKey)] ?? NightMode.off,
          start: prefs.getInt(nightStartKey) ?? defaults[nightStartKey],
          end: prefs.getInt(nightEndKey) ?? defaults[nightEndKey],
          ishaDelay: prefs.getInt(nightIshaDelayKey) ?? defaults[nightIshaDelayKey],
        ),
        nightDarkness:
            (prefs.getInt(nightDarknessKey) ?? defaults[nightDarknessKey] as int).clamp(ScreenDimmer.minDarkness, ScreenDimmer.maxDarkness),
      );
}
