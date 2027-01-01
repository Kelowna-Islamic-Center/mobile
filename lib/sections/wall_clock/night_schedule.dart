// When the wall clock is dim. Saved by name.
enum NightMode { off, hours, prayers }

// Whether it is night, for the user's choice. All times are minutes since midnight in Kelowna.
class NightSchedule {
  static const int _day = 24 * 60;

  final NightMode mode;
  final int start;
  final int end;
  // Minutes from Isha until it gets dim
  final int ishaDelay;

  const NightSchedule({this.mode = NightMode.off, this.start = 22 * 60, this.end = 6 * 60, this.ishaDelay = 30});

  bool isNight(DateTime now, {int? isha, int? fajr}) {
    int minutes = now.hour * 60 + now.minute;
    return switch (mode) {
      NightMode.off => false,
      NightMode.hours => _isBetween(minutes, start, end),
      NightMode.prayers => isha != null && fajr != null && _isBetween(minutes, isha, fajr, delay: ishaDelay),
    };
  }

  // Counted from the start, so that it doesn't matter where midnight is. Never with the same start and end, or when Fajr comes
  // before the delay is over.
  static bool _isBetween(int minutes, int start, int end, {int delay = 0}) {
    int passed = (minutes - start) % _day;
    return passed >= delay && passed < (end - start) % _day;
  }
}
