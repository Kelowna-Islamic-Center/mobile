import "dart:async";
import "dart:convert";
import "package:flutter/foundation.dart";
import "package:shared_preferences/shared_preferences.dart";

import "package:kelowna_islamic_center/services/api_fetch_service.dart";
import "package:kelowna_islamic_center/services/kelowna_timezone.dart";
import "package:kelowna_islamic_center/services/prayer_alert_scheduler_service.dart";
import "package:kelowna_islamic_center/structs/prayer_item.dart";

class PrayerController {

  // Get saved prayer times, updated from the server first if necessary. The result has:
  // "data" and "dataForNextDay": the prayers of today and tomorrow, or as close as possible when offline
  // "timeStampDiff": days of the server since the last update, 0 if there is nothing to update and -1 if unknown
  // "day": the day that "data" is for, null if unknown
  // "isOtherMethod": whether they were calculated with another method than the chosen one
  static Future<Map<String, dynamic>> fetchPrayerTimes({DateTime Function() now = KelownaTimezone.now}) async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.reload(); // A background task may have updated them

    Map<String, dynamic> localData = await _loadLocalData(prefs, now());
    if (localData["timeStampDiff"] != 0) {
      await ApiFetchService.updatePrayerTimes(now: now);
      // Also after a failure, another request may have been successful or the day may have changed
      localData = await _loadLocalData(prefs, now());
    }
    return localData;
  }

  static Future<Map<String, dynamic>> _loadLocalData(SharedPreferences prefs, DateTime now) async {
    List<PrayerItem> items = await _readItems(prefs, "prayerTimes");
    List<PrayerItem> nextDayItems = await _readItems(prefs, "prayerTimesNextDay");
    String? timeStamp = prefs.getString("prayerTimeStamp");
    DateTime? savedDay = DateTime.tryParse(timeStamp ?? "");

    if (items.isEmpty || nextDayItems.isEmpty) {
      List<PrayerItem> noInternetList = [
        for (String id in const ["fajr", "shurooq", "Duhr", "Asr", "Maghrib", "Isha", "Jumuah"])
          PrayerItem(id: id, startTime: "No Internet", iqamahTime: "No Internet")
      ];
      return {
        "timeStampDiff": -1,
        "day": null,
        "isOtherMethod": false,
        "data": noInternetList,
        "dataForNextDay": noInternetList
      };
    }

    int timeStampDiff = savedDay == null ? -1 : _daysBetween(savedDay, KelownaTimezone.serverTime(now));
    // On a later day, the times saved for the day after are the closest. They are the right ones offline on the next day, and until
    // the server gets there as well. The alerts use the same ones.
    ({List<PrayerItem> today, List<PrayerItem> nextDay}) days = PrayerAlertSchedulerService.resolveCachedDays(
        todayItems: items, nextDayItems: nextDayItems, timeStamp: timeStamp, now: now);

    // Times of another calculation method have to be replaced as well
    bool isOtherMethod = (prefs.getString("prayerCalculationMethodStamp") ?? "hanafi") != ApiFetchService.getCalculationMethod(prefs);

    return {
      "timeStampDiff": timeStampDiff == 0 && isOtherMethod ? -1 : timeStampDiff,
      // Of the times for the next day, unless they were saved for today
      "day": savedDay == null || _daysBetween(savedDay, now) == 0 ? savedDay : DateTime(savedDay.year, savedDay.month, savedDay.day + 1),
      "isOtherMethod": isOtherMethod,
      "data": days.today,
      "dataForNextDay": days.nextDay
    };
  }

  static int _daysBetween(DateTime from, DateTime to) =>
      DateTime.utc(to.year, to.month, to.day).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

  // Empty if nothing usable is saved, so that the times are requested again
  static Future<List<PrayerItem>> _readItems(SharedPreferences prefs, String key) async {
    try {
      return await PrayerItem.listFromFetchedJson([
        for (String item in prefs.getStringList(key) ?? const []) jsonDecode(item)
      ]);
    } catch (error) {
      debugPrint("Reading the saved prayer times failed: $error");
      return [];
    }
  }

  // Calculate closest prayer time (responsible for highlighting the next prayer time)
  static Map<String, int> getActivePrayer(List<PrayerItem> timeList, DateTime now) {
    int nowTotalMinutes =
        now.hour * 60 + now.minute; // Current time in minutes

    int getClosestTime(bool isAthanTimes) {
      int activeIndex = 0;
      int initDiff = 999999;

      for (int i = 0; i < timeList.length; i++) {
        if (timeList[i].startTime == "No Internet" || timeList[i].iqamahTime == "No Internet") {
          continue;
        }

        int today = now.weekday; // Today's day of the week
        if (i == 2 && today == DateTime.friday) {
          continue; // Skip if Duhr on Friday
        }

        if (i == 6 && today != DateTime.friday) {
          continue; // Skip Jumuah on days that are not Friday
        }

        // Parse string into different time parts
        List<String> stringSplit = isAthanTimes
            ? timeList[i].startTime.split(":")
            : timeList[i].iqamahTime.split(":");
        int hour = int.parse(stringSplit[0]);
        int minute = int.parse(stringSplit[1].split(" ")[0]);
        String amPM = stringSplit[1].split(" ")[1];

        hour = (hour == 12 && amPM.toLowerCase() == "am" ||
                amPM.toLowerCase() == "a.m.")
            ? 0
            : hour; // If midnight then set 12 to 0
        hour = (hour != 12 && amPM.toLowerCase() == "pm" ||
                amPM.toLowerCase() == "p.m.")
            ? hour + 12
            : hour; // Add 12 hours if PM

        int totalMinutes = hour * 60 + minute;
        int difference = (totalMinutes - nowTotalMinutes)
            .abs(); // Difference between current time and a prayerTime

        if (difference <= initDiff) {
          initDiff = difference; // Set lowest difference
          activeIndex = i; // Set active index to the current index
        }
      }

      return activeIndex;
    }

    return {"iqamah": getClosestTime(false), "start": getClosestTime(true)};
  }
}
