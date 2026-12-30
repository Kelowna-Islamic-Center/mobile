import "dart:async";
import "dart:io";

import "package:kelowna_islamic_center/config.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_settings.dart";
import "package:kelowna_islamic_center/services/api_fetch_service.dart";
import "package:kelowna_islamic_center/services/athan_alarm_service.dart";
import "package:kelowna_islamic_center/services/cloud_messaging_service.dart";
import "package:kelowna_islamic_center/services/prayer_alert_scheduler_service.dart";
import "package:kelowna_islamic_center/services/wall_display_service.dart";
import "package:permission_handler/permission_handler.dart";
import "package:shared_preferences/shared_preferences.dart";

class SettingsController {
  // Defaults for the pre-athan reminder and custom sounds, used when an older config.dart doesn't list them yet.
  static final Map<String, dynamic> _alertDefaults = {
    "athanCustomAudioPath": "",
    "athanCustomAudioName": "",
    "athanVolume": AthanAlarmService.alarmVolume,
    "preAthanReminderAlert": false,
    "preAthanReminderTime": 10,
    "preAthanReminderAudio": AthanAlarmService.systemNotificationAudio,
    "preAthanReminderCustomAudioPath": "",
    "preAthanReminderCustomAudioName": "",
    "preAthanReminderVolume": AthanAlarmService.alarmVolume,
    for (String alertKey in ["athanTimeAlert", "preAthanReminderAlert"])
      for (String prayerId in PrayerAlertSchedulerService.prayerIdsOf(alertKey))
        PrayerAlertSchedulerService.prayerAlertKey(alertKey, prayerId): true,
    // Own choices for one prayer, 0 and "" mean the same as for all
    for (String prayerId in PrayerAlertSchedulerService.reminderPrayerIds)
      PrayerAlertSchedulerService.prayerAlertKey("preAthanReminderTime", prayerId): 0,
    for (String prayerId in PrayerAlertSchedulerService.athanPrayerIds)
      for (String key in ["athanAudio", "athanCustomAudioPath", "athanCustomAudioName"])
        PrayerAlertSchedulerService.prayerAlertKey(key, prayerId): "",
  };
  static final String _jumuahReminderKey = PrayerAlertSchedulerService.prayerAlertKey("preAthanReminderAlert", "jumuah");


  final Map<String, dynamic> settings = {};
  final Function(Map<String, dynamic>) onSettingsChanged;
  late SharedPreferences prefs;

  SettingsController({required this.onSettingsChanged});

  Future<void> init() async {
    prefs = await SharedPreferences.getInstance();
    await _setToStoredValues();
  }

  // Set settings values to data stored in SharedPreferences
  Future<void> _setToStoredValues() async {

    for (MapEntry<String, dynamic> entry in {..._alertDefaults, ...WallClockSettings.defaults, ...Config.defaultSettings}.entries) {
      String key = entry.key;
      dynamic defaultValue = key == _jumuahReminderKey
          ? PrayerAlertSchedulerService.isPrayerSelected(prefs, "preAthanReminderAlert", "jumuah")
          : entry.value;
      dynamic value;

      if (defaultValue is int) {
        value = prefs.getInt(key);
      } else if (defaultValue is String) {
        value = prefs.getString(key);
      } else if (defaultValue is bool) {
        value = prefs.getBool(key);
      }

      if (value == null && (_alertDefaults.containsKey(key) || WallClockSettings.defaults.containsKey(key))) {
        // The scheduler falls back to the same alert defaults and doesn't use the wall clock, so saving these doesn't need a reschedule
        await _persistValue(key, defaultValue);
      } else if (value == null) {
        // Value not set by user, save the default
        await updateValue(key, defaultValue);
      } else {
        // Value exists, use it
        settings[key] = value;
      }
    }

    onSettingsChanged(settings);
  }

  Future<bool> updateValue(String key, dynamic value) async {
    if ((key == "athanTimeAlert" || key == "preAthanReminderAlert") && value == true && !await _requestExactAlarms()) {
      return false;
    }

    // Not when the default is saved, there is no earlier value then
    bool isMethodChanged = key == "calculationMethod" && settings[key] != null && settings[key] != value;

    // Persist first, the scheduler reads its values from SharedPreferences
    await _persistValue(key, value);
    await subscriptionHandler(key, value);

    if (isMethodChanged) {
      // Also reschedules the alerts, and logs its own errors
      unawaited(ApiFetchService.updatePrayerTimes());
    }

    // Notify the widget
    onSettingsChanged(settings);
    
    return true;
  }

  static Future<bool> _requestExactAlarms() async {
    if (!Platform.isAndroid) {
      return true;
    }

    PermissionStatus status = await Permission.scheduleExactAlarm.status;
    if (!status.isGranted) {
      status = await Permission.scheduleExactAlarm.request();
    }
    return status.isGranted;
  }

  // Turns an alert on or off for a single prayer. Returns false if Android doesn't allow the alert.
  static Future<bool> setPrayerAlert(String alertKey, String prayerId, bool value) async {
    SharedPreferences prefs = await SharedPreferences.getInstance();

    if (value) {
      if (!await _requestExactAlarms()) {
        return false;
      }

      if (!PrayerAlertSchedulerService.isAlertOn(prefs, alertKey)) {
        // The whole alert was off. Only this prayer should start, so the others are turned off one by one.
        for (String otherId in PrayerAlertSchedulerService.prayerIdsOf(alertKey)) {
          await prefs.setBool(PrayerAlertSchedulerService.prayerAlertKey(alertKey, otherId), false);
        }
        await prefs.setBool(alertKey, true);
      }
    }

    if (alertKey == "preAthanReminderAlert" && prayerId == "duhr") {
      // Without a choice of its own yet, the reminder before Jumuah would follow this one
      await prefs.setBool(_jumuahReminderKey, PrayerAlertSchedulerService.isPrayerSelected(prefs, alertKey, "jumuah"));
    }

    await prefs.setBool(PrayerAlertSchedulerService.prayerAlertKey(alertKey, prayerId), value);
    unawaited(PrayerAlertSchedulerService.reconcileSchedules(force: true));
    return true;
  }

  // Lets the user pick their own sound for an alert and switches that alert to it.
  // Returns false if the user cancelled. Throws a PlatformException if the file can't be used, see AthanAlarmService.pickCustomAudio.
  Future<bool> pickCustomSound(CustomAudioSlot slot) async {
    CustomAudioSelection? selection = await AthanAlarmService.pickCustomAudio(slot);
    if (selection == null) {
      return false;
    }

    String keyPrefix = slot == CustomAudioSlot.reminder ? "preAthanReminder" : "athan";
    String key(String name) => slot.prayerId == null
        ? "$keyPrefix$name"
        : PrayerAlertSchedulerService.prayerAlertKey("$keyPrefix$name", slot.prayerId!);

    await _persistValue(key("CustomAudioPath"), selection.path);
    await _persistValue(key("CustomAudioName"), selection.name);
    await _persistValue(key("Audio"), AthanAlarmService.customAudio);

    // Forced because the path stays the same when a new file is picked for the same alert
    unawaited(PrayerAlertSchedulerService.reconcileSchedules(force: true));
    onSettingsChanged(settings);

    return true;
  }

  // Lets the user pick their own picture for the wall clock and switches to it. Errors are the same as in pickCustomSound.
  Future<void> pickWallClockPicture() async {
    String? path = await WallDisplayService.pickBackground();
    if (path == null) {
      return;
    }

    await _persistValue(WallClockSettings.imagePathKey, path);
    await _persistValue(WallClockSettings.backgroundKey, WallClockBackground.custom.name);
    onSettingsChanged(settings);
  }

  // Saves a value to SharedPreferences and the internal map
  Future<void> _persistValue(String key, dynamic value) async {
    if (value is int) {
      await prefs.setInt(key, value);
    } else if (value is bool) {
      await prefs.setBool(key, value);
    } else if (value is String) {
      await prefs.setString(key, value);
    }

    settings[key] = value;
  }

  // Individual handlers for each settings change. The new value must already be saved to SharedPreferences.
  static Future<void> subscriptionHandler(String key, dynamic value) async {

    if (key == "announcementAlert" && value is bool) {
      if (value) {
        unawaited(CloudMessagingService.subscribeToTopic(Config.announcementTopic));
      } else {
        unawaited(CloudMessagingService.unsubscribeFromTopic(Config.announcementTopic));
      }
    }

    if (key == "athanTimeAlert" && value is bool) {
      unawaited(PrayerAlertSchedulerService.reconcileSchedules(force: true));
    }

    if (key == "iqamahTimeAlert" && value is bool) {
      unawaited(PrayerAlertSchedulerService.reconcileSchedules(force: true));
    }

    if (key == "iqamahTimeAlertTime" && value is int) {
      unawaited(PrayerAlertSchedulerService.reconcileSchedules(force: true));
    }

    if (key == "athanAudio" && value is String) {
      unawaited(PrayerAlertSchedulerService.reconcileSchedules(force: true));
    }

    if (_alertDefaults.containsKey(key)) {
      unawaited(PrayerAlertSchedulerService.reconcileSchedules(force: true));
    }
  }
}
