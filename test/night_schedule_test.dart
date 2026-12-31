import "package:flutter_test/flutter_test.dart";
import "package:kelowna_islamic_center/sections/wall_clock/night_schedule.dart";

void main() {
  int at(int hour, [int minute = 0]) => hour * 60 + minute;

  // The first and last minutes of each night in a day, as "22:00-23:59 0:00-5:59"
  String nightsOf(NightSchedule schedule, {int? isha, int? fajr}) {
    String format(int minutes) => "${minutes ~/ 60}:${(minutes % 60).toString().padLeft(2, "0")}";
    List<String> nights = [];
    int? start;
    for (int minutes = 0; minutes <= at(24); minutes++) {
      bool isNight = minutes < at(24) &&
          schedule.isNight(DateTime(2027, 6, 1, minutes ~/ 60, minutes % 60, 59), isha: isha, fajr: fajr);
      if (isNight) {
        start ??= minutes;
      } else if (start != null) {
        nights.add("${format(start)}-${format(minutes - 1)}");
        start = null;
      }
    }
    return nights.join(" ");
  }

  test("is never when it's off", () => expect(nightsOf(const NightSchedule(), isha: at(20), fajr: at(5)), ""));

  test("follows fixed hours, also across midnight", () {
    String hours(int start, int end) => nightsOf(NightSchedule(mode: NightMode.hours, start: start, end: end));
    expect(nightsOf(const NightSchedule(mode: NightMode.hours)), "0:00-5:59 22:00-23:59");
    expect(hours(at(1, 30), at(5)), "1:30-4:59");
    expect(hours(at(22), at(0)), "22:00-23:59");
    expect(hours(at(0), at(6)), "0:00-5:59");
    expect(hours(at(22), at(22)), "");
  });

  test("follows Isha and Fajr", () {
    String prayers(int? isha, int? fajr, [int delay = 30]) =>
        nightsOf(NightSchedule(mode: NightMode.prayers, ishaDelay: delay), isha: isha, fajr: fajr);
    expect(prayers(at(17, 40), at(6, 10)), "0:00-6:09 18:10-23:59");
    expect(prayers(at(17, 40), at(6, 10), 0), "0:00-6:09 17:40-23:59");
    // The delay passes midnight
    expect(prayers(at(23, 45), at(3)), "0:15-2:59");
    expect(prayers(at(23, 30), at(3)), "0:00-2:59");
    // Isha after midnight
    expect(prayers(at(0, 10), at(3)), "0:40-2:59");
    // Fajr comes first
    expect(prayers(at(23, 45), at(1), 75), "");
    expect(prayers(at(23, 45), at(1), 120), "");
    // Without the times
    expect(prayers(null, at(6)), "");
    expect(prayers(at(20), null), "");
    expect(prayers(null, null), "");
  });
}
