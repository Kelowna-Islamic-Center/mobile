import "package:flutter_test/flutter_test.dart";
import "package:kelowna_islamic_center/services/kelowna_timezone.dart";
import "package:kelowna_islamic_center/services/prayer_alert_scheduler_service.dart";
import "package:kelowna_islamic_center/structs/prayer_item.dart";
import "package:timezone/timezone.dart" as tz;

void main() {
  tz.TZDateTime time(int day, int hour, int minute) =>
      tz.TZDateTime(KelownaTimezone.location, 2026, 6, day, hour, minute);

  DateTime? reminder(tz.TZDateTime athanTime, tz.TZDateTime now) =>
      PrayerAlertSchedulerService.preAthanReminderTime(
        athanTime: athanTime,
        minutesBefore: 10,
        now: now,
      );

  test("reminder is the chosen number of minutes before athan", () {
    expect(reminder(time(2, 13, 5), time(2, 9, 0)), time(2, 12, 55));
    expect(reminder(time(2, 0, 5), time(1, 23, 0)), time(1, 23, 55));
  });

  test("reminder is skipped once its time has passed, even before athan", () {
    expect(reminder(time(2, 13, 5), time(2, 12, 55)), isNull);
    expect(reminder(time(2, 13, 5), time(2, 13, 0)), isNull);
  });

  group("cached prayer times", () {
    PrayerItem item(String start) => PrayerItem(id: "fajr", startTime: start, iqamahTime: start);
    List<PrayerItem> fetchedToday = [item("4:00 AM")];
    List<PrayerItem> fetchedTomorrow = [item("4:01 AM")];

    ({List<PrayerItem> today, List<PrayerItem> nextDay}) resolve(String? timeStamp, {List<PrayerItem>? nextDayItems}) =>
        PrayerAlertSchedulerService.resolveCachedDays(
          todayItems: fetchedToday,
          nextDayItems: nextDayItems ?? fetchedTomorrow,
          timeStamp: timeStamp,
          now: time(2, 0, 5),
        );

    test("are used as they are on the day they were fetched", () {
      expect(resolve("2026-06-02"), (today: fetchedToday, nextDay: fetchedTomorrow));
      expect(resolve(null), (today: fetchedToday, nextDay: fetchedTomorrow));
    });

    test("use the times for tomorrow once the day has changed", () {
      expect(resolve("2026-06-01"), (today: fetchedTomorrow, nextDay: fetchedTomorrow));
      expect(resolve("2026-05-28"), (today: fetchedTomorrow, nextDay: fetchedTomorrow));
    });

    test("fall back to old times if there are none for tomorrow", () {
      List<PrayerItem> none = <PrayerItem>[];
      expect(resolve("2026-06-01", nextDayItems: none), (today: fetchedToday, nextDay: none));
    });
  });
}
