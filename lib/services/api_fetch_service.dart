import "dart:async";
import "dart:convert";
import "dart:io";
import "package:flutter/foundation.dart";
import "package:intl/intl.dart";
import "package:shared_preferences/shared_preferences.dart";
import "package:http/http.dart" as http;
import "package:shared_preferences_android/shared_preferences_android.dart";
import "package:shared_preferences_foundation/shared_preferences_foundation.dart";
import "package:workmanager/workmanager.dart";
import "package:kelowna_islamic_center/services/prayer_alert_scheduler_service.dart";
import "package:kelowna_islamic_center/services/kelowna_timezone.dart";

import "../config.dart";
import "../structs/prayer_item.dart";

class ApiFetchService {
  // Unique background task string
  static const String taskUniqueName = "apiBackgroundFetchTask";

  static Future<void> initBackgroundService() async {
    await Workmanager().registerPeriodicTask(
        "2", 
        taskUniqueName,
        constraints: Constraints(networkType: NetworkType.connected), // Requires network connection
        frequency: const Duration(hours: 8), // Slow api requests, every 8 hours should be enough
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep
    );
  }

  // Requests that are running in this isolate, by the date of the server and calculation method
  static final Map<String, Future<bool?>> _runningRequests = {};

  // Set local time data to updated prayer times from firebase functions api
  static Future<void> updateSharedPreferencesTimes() async {

    // Init SharedPreferences
    if (Platform.isAndroid) SharedPreferencesAndroid.registerWith();
    if (Platform.isIOS) SharedPreferencesFoundation.registerWith();

    if (await updatePrayerTimes(timeout: const Duration(seconds: 30))) {
      // Waits for the reschedule that was started, a background task may end after this
      await PrayerAlertSchedulerService.reconcileSchedules();
    }
  }

  // The only place that requests prayer times and saves them. Returns whether that worked, errors are only logged.
  static Future<bool> updatePrayerTimes({
    Duration timeout = const Duration(seconds: 20), // For each of the two requests
    DateTime Function() now = KelownaTimezone.now,
  }) async {
    try {
      SharedPreferences prefs = await SharedPreferences.getInstance();

      // Tries once more if the day or the calculation method changed during the request
      for (int i = 0; i < 2; i++) {
        await prefs.reload(); // The app or a background task may have changed them
        String date = _getServerDate(now());
        String method = getCalculationMethod(prefs);
        String key = "$date $method";

        bool? isSaved = await (_runningRequests[key] ??=
            _requestAndSave(prefs, date: date, method: method, timeout: timeout, now: now)
                .whenComplete(() { _runningRequests.remove(key); }));
        if (isSaved != null) {
          return isSaved;
        }
      }
    } catch (e) {
      debugPrint("Fetching prayer times failed: $e");
    }
    return false;
  }

  static String getCalculationMethod(SharedPreferences prefs) => prefs.getString("calculationMethod") ?? "hanafi";

  // The date that the server means by "today"
  static String _getServerDate(DateTime time) => DateFormat("yyyy-MM-dd").format(KelownaTimezone.serverTime(time));

  // Returns null without saving if the times are no longer for the current day of the server and calculation method
  static Future<bool?> _requestAndSave(
    SharedPreferences prefs, {
    required String date,
    required String method,
    required Duration timeout,
    required DateTime Function() now,
  }) async {
    bool isHanbali = method == "hanbali";
    List<String> times = await _request(isHanbali ? "${Config.apiLink}?method=hanbali" : Config.apiLink, timeout);
    List<String> timesNextDay = await _request(
        isHanbali ? "${Config.apiLinkForNextDay}&method=hanbali" : Config.apiLinkForNextDay, timeout);

    await prefs.reload();
    if (_getServerDate(now()) != date || getCalculationMethod(prefs) != method) {
      return null;
    }

    // The date comes last, so that an interrupted save doesn't look up to date
    await prefs.setStringList("prayerTimes", times);
    await prefs.setStringList("prayerTimesNextDay", timesNextDay);
    await prefs.setString("prayerCalculationMethodStamp", method);
    await prefs.setString("prayerTimeStamp", date);

    // Reschedule prayer alerts with the new times, this logs its own errors
    unawaited(PrayerAlertSchedulerService.reconcileSchedules(force: true));
    return true;
  }

  // Prayer times of one day in the form they are saved in, throws if the answer is not usable
  static Future<List<String>> _request(String link, Duration timeout) async {
    http.Response response = await http.get(Uri.parse(link)).timeout(timeout);
    if (response.statusCode != 200) {
      throw http.ClientException("Status code ${response.statusCode}");
    }

    List<PrayerItem> items = await PrayerItem.listFromFetchedJson(jsonDecode(response.body));
    if (!items.any((item) => item.startTime.contains(RegExp(r"\d:\d\d")))) {
      throw const FormatException("No prayer times in the answer");
    }
    return PrayerItem.toJsonStringFromList(items);
  }
}
