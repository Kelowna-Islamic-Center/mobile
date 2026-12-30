import "dart:async";
import "dart:convert";
import "dart:ui";

import "package:flutter_local_notifications/flutter_local_notifications.dart";
import "package:flutter/foundation.dart";
import "package:intl/date_symbol_data_local.dart";
import "package:intl/intl.dart";
import "package:kelowna_islamic_center/config.dart";
import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:kelowna_islamic_center/services/athan_alarm_service.dart";
import "package:kelowna_islamic_center/services/kelowna_timezone.dart";
import "package:kelowna_islamic_center/structs/prayer_item.dart";
import "package:shared_preferences/shared_preferences.dart";
import "package:timezone/timezone.dart" as tz;
import "package:workmanager/workmanager.dart";

class PrayerAlertSchedulerService {
  static const String taskUniqueName = "prayerAlertSchedulerTaskV2";
  static const String managedIdsKey = "scheduledPrayerAlertIdsV2";
  // Set by the native side after a reboot, clock change, app update or exact alarm permission change. Makes the next run reschedule.
  static const String nativeDirtyKey = "prayerAlertNativeDirty";
  // Fingerprint of the last scheduled prayer alerts. If this fingerprint changes, the app will reschedule prayer alerts.
  // Ensures that user changes that affect prayer alerts (e.g. language, iqamah offset, etc.) are reflected in the scheduled notifications.
  // Contains the date, so alerts are also rescheduled once a day. Missing after a failed run, so the next run tries again.
  static const String scheduleFingerprintKey = "scheduledPrayerAlertFingerprintV2";

  // Prayers whose athan and reminder can be turned off one by one. On Fridays duhr stands for Jumuah.
  static const List<String> athanPrayerIds = ["fajr", "duhr", "asr", "maghrib", "isha"];

  static final FlutterLocalNotificationsPlugin _notifications = FlutterLocalNotificationsPlugin();

  static bool _isInitialized = false;

  @visibleForTesting
  static tz.TZDateTime Function() currentTime = KelownaTimezone.now;

  // Preference that turns an alert ("athanTimeAlert" or "preAthanReminderAlert") off for one prayer. On if it isn't set.
  static String prayerAlertKey(String alertKey, String prayerId) => "${alertKey}_$prayerId";

  static Set<String> _readPrayersOff(SharedPreferences prefs, String alertKey) => {
    for (String prayerId in athanPrayerIds)
      if (!(prefs.getBool(prayerAlertKey(alertKey, prayerId)) ?? true)) prayerId,
  };

  static bool isAlertOn(SharedPreferences prefs, String alertKey) => prefs.getBool(alertKey) ?? (alertKey == "athanTimeAlert");

  // Whether the alert will go off for this prayer
  static bool isPrayerAlertOn(SharedPreferences prefs, String alertKey, String prayerId) =>
      isAlertOn(prefs, alertKey) && (prefs.getBool(prayerAlertKey(alertKey, prayerId)) ?? true);

  // Same as Platform.isAndroid, but can be changed in tests
  static bool get _isAndroid => defaultTargetPlatform == TargetPlatform.android;

  // Completes when the most recently requested reconcile has finished.
  static Future<void> _reconcileQueue = Future<void>.value();

  static Future<void> initBackgroundService() async {
    await Workmanager().registerPeriodicTask(
      taskUniqueName,
      taskUniqueName,
      existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
      frequency: const Duration(minutes: 15),
      initialDelay: const Duration(seconds: 30),
    );
  }

  // Reschedules prayer alerts based on the current prayer times and user preferences. Does nothing if nothing changed, unless forced.
  // Calls run one after another, overlapping runs could leave alerts behind that the user just turned off.
  // Errors are only logged, since most callers can't do anything about them. The next run tries again.
  static Future<void> reconcileSchedules({ bool force = false }) async {
    Future<void> previousReconcile = _reconcileQueue;
    Completer<void> currentReconcile = Completer<void>();
    _reconcileQueue = currentReconcile.future;

    await previousReconcile;

    try {
      // The queue only covers this isolate. The app and a background task can also run at the same time.
      bool isLocked = await AthanAlarmService.acquireRescheduleLock();
      try {
        await _reconcileSchedules(force: force);
      } finally {
        if (isLocked) {
          await AthanAlarmService.releaseRescheduleLock();
        }
      }
    } catch (error, stackTrace) {
      debugPrint("Rescheduling prayer alerts failed: $error\n$stackTrace");
    } finally {
      // Always complete normally so an error here doesn't block later calls.
      currentReconcile.complete();
    }
  }

  static Future<void> _reconcileSchedules({ required bool force, bool canWait = true }) async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    if (_isAndroid) {
      // The app, a background task or the native side may have changed preferences since this isolate cached them.
      await prefs.reload();
    }

    // Native alarms must be exact, Android doesn't let an inexact one start the playback service.
    bool exactAlarmsAllowed = await _canScheduleExactAlarms();
    bool useNativeAlarms = exactAlarmsAllowed && await AthanAlarmService.isAvailable();

    bool athanEnabled = isAlertOn(prefs, "athanTimeAlert");
    bool iqamahEnabled = prefs.getBool("iqamahTimeAlert") ?? true;
    int iqamahOffsetMinutes = prefs.getInt("iqamahTimeAlertTime") ?? 15;
    Set<String> athanPrayersOff = _readPrayersOff(prefs, "athanTimeAlert");
    Set<String> reminderPrayersOff = _readPrayersOff(prefs, "preAthanReminderAlert");

    String athanAudio = prefs.getString("athanAudio") ?? AthanAlarmService.defaultAthanAudio;
    String athanCustomAudioPath = prefs.getString("athanCustomAudioPath") ?? "";
    String athanCustomAudioName = prefs.getString("athanCustomAudioName") ?? "";
    String athanVolume = prefs.getString("athanVolume") ?? AthanAlarmService.alarmVolume;

    // Not available on iOS yet
    bool reminderEnabled = _isAndroid && isAlertOn(prefs, "preAthanReminderAlert");
    int reminderOffsetMinutes = prefs.getInt("preAthanReminderTime") ?? 10;
    String reminderAudio = prefs.getString("preAthanReminderAudio") ?? AthanAlarmService.systemNotificationAudio;
    String reminderCustomAudioPath = prefs.getString("preAthanReminderCustomAudioPath") ?? "";
    String reminderCustomAudioName = prefs.getString("preAthanReminderCustomAudioName") ?? "";
    String reminderVolume = prefs.getString("preAthanReminderVolume") ?? AthanAlarmService.alarmVolume;
    String? reminderSoundFilePath = AthanAlarmService.resolveReminderSoundFile(
      audio: reminderAudio,
      customPath: reminderCustomAudioPath,
    );

    // Also decides which alerts are still ahead
    tz.TZDateTime now = currentTime();

    ({List<PrayerItem> today, List<PrayerItem> nextDay}) cachedDays = resolveCachedDays(
      todayItems: _readPrayerItemsFromPrefs(prefs, key: "prayerTimes"),
      nextDayItems: _readPrayerItemsFromPrefs(prefs, key: "prayerTimesNextDay"),
      timeStamp: prefs.getString("prayerTimeStamp"),
      now: now,
    );
    List<PrayerItem> todayItems = cachedDays.today;
    List<PrayerItem> nextDayItems = cachedDays.nextDay;

    if (todayItems.isEmpty && nextDayItems.isEmpty) {
      await _initNotifications();
      await _cancelManagedNotifications(prefs);
      return;
    }

    // Localization so notification follow user language preference.
    String localeCode = prefs.getString("locale") ?? PlatformDispatcher.instance.locale.languageCode;
    if (!AppLocalizations.delegate.isSupported(Locale(localeCode))) {
      localeCode = "en";
    }

    String fingerprint = _buildScheduleFingerprint(
      date: now,
      exactAlarmsAllowed: exactAlarmsAllowed,
      localeCode: localeCode,
      athanEnabled: athanEnabled,
      athanPrayersOff: athanPrayersOff,
      reminderPrayersOff: reminderPrayersOff,
      iqamahEnabled: iqamahEnabled,
      iqamahOffsetMinutes: iqamahOffsetMinutes,
      athanAudio: athanAudio,
      athanCustomAudioPath: athanCustomAudioPath,
      athanCustomAudioName: athanCustomAudioName,
      athanVolume: athanVolume,
      reminderVolume: reminderVolume,
      reminderEnabled: reminderEnabled,
      reminderOffsetMinutes: reminderOffsetMinutes,
      reminderAudio: reminderAudio,
      reminderCustomAudioPath: reminderCustomAudioPath,
      reminderCustomAudioName: reminderCustomAudioName,
      todayItems: todayItems,
      nextDayItems: nextDayItems,
    );

    bool nativeDirty = prefs.getBool(nativeDirtyKey) ?? false;
    if (!force && !nativeDirty && prefs.getString(scheduleFingerprintKey) == fingerprint) {
      return;
    }

    // An alert that becomes due during the work below could get lost (a plain notification can't be set in the past) or fire twice
    // (a native alarm in the past fires at once). So let it go off first, then start over with the new time.
    DateTime? dueTime = canWait ? _findAlertDueSoon(
      now: now,
      todayItems: todayItems,
      nextDayItems: nextDayItems,
      iqamahOffsetMinutes: iqamahOffsetMinutes,
      reminderOffsetMinutes: reminderOffsetMinutes,
    ) : null;
    if (dueTime != null) {
      await Future<void>.delayed(dueTime.difference(now) + const Duration(seconds: 2));
      // Once is enough, alerts are whole minutes apart
      return _reconcileSchedules(force: force, canWait: false);
    }

    AppLocalizations l10n = await AppLocalizations.delegate.load(Locale(localeCode));
    await _initNotifications();

    // Reset before the work starts, so an event during this run is handled by the next one.
    await prefs.setBool(nativeDirtyKey, false);
    bool isComplete = await _cancelManagedNotifications(prefs);

    isComplete &= await _schedulePrayerDay(
      now: now,
      date: now,
      prayerItems: todayItems,
      athanEnabled: athanEnabled,
      athanPrayersOff: athanPrayersOff,
      reminderPrayersOff: reminderPrayersOff,
      iqamahEnabled: iqamahEnabled,
      iqamahOffsetMinutes: iqamahOffsetMinutes,
      athanAudio: athanAudio,
      athanCustomAudioPath: athanCustomAudioPath,
      athanVolume: athanVolume,
      reminderVolume: reminderVolume,
      reminderEnabled: reminderEnabled,
      reminderOffsetMinutes: reminderOffsetMinutes,
      reminderSoundFilePath: reminderSoundFilePath,
      exactAlarmsAllowed: exactAlarmsAllowed,
      useNativeAlarms: useNativeAlarms,
      l10n: l10n,
      append: true,
    );

    if (nextDayItems.isNotEmpty) {
      isComplete &= await _schedulePrayerDay(
        now: now,
        date: tz.TZDateTime(
          KelownaTimezone.location,
          now.year,
          now.month,
          now.day + 1,
        ),
        prayerItems: nextDayItems,
        athanEnabled: athanEnabled,
        athanPrayersOff: athanPrayersOff,
        reminderPrayersOff: reminderPrayersOff,
        iqamahEnabled: iqamahEnabled,
        iqamahOffsetMinutes: iqamahOffsetMinutes,
        athanAudio: athanAudio,
        athanCustomAudioPath: athanCustomAudioPath,
        athanVolume: athanVolume,
        reminderVolume: reminderVolume,
        reminderEnabled: reminderEnabled,
        reminderOffsetMinutes: reminderOffsetMinutes,
        reminderSoundFilePath: reminderSoundFilePath,
        exactAlarmsAllowed: exactAlarmsAllowed,
        useNativeAlarms: useNativeAlarms,
        l10n: l10n,
        append: true,
      );
    }

    if (isComplete) {
      await prefs.setString(scheduleFingerprintKey, fingerprint);
    }
  }

  // Time of an alert within the next 10 seconds, or null. More than enough for a run to finish. Alerts that are off count as well, to keep this simple.
  static DateTime? _findAlertDueSoon({
    required tz.TZDateTime now,
    required List<PrayerItem> todayItems,
    required List<PrayerItem> nextDayItems,
    required int iqamahOffsetMinutes,
    required int reminderOffsetMinutes,
  }) {
    DateTime tomorrow = tz.TZDateTime(KelownaTimezone.location, now.year, now.month, now.day + 1);
    DateTime limit = now.add(const Duration(seconds: 10));

    for ((DateTime, List<PrayerItem>) day in [(now, todayItems), (tomorrow, nextDayItems)]) {
      for (PrayerItem item in day.$2) {
        DateTime? athanTime = _parsePrayerTimeForDate(item.startTime, day.$1);
        DateTime? iqamahTime = _parsePrayerTimeForDate(item.iqamahTime, day.$1);
        List<DateTime?> alertTimes = [
          athanTime,
          athanTime?.subtract(Duration(minutes: reminderOffsetMinutes)),
          iqamahTime?.subtract(Duration(minutes: iqamahOffsetMinutes)),
        ];

        for (DateTime? time in alertTimes) {
          if (time != null && time.isAfter(now) && !time.isAfter(limit)) {
            return time;
          }
        }
      }
    }

    return null;
  }

  // Cached prayer times to use for today and tomorrow. If they were fetched on an earlier day, what was tomorrow then is the closest
  // to both: it is exactly right for the day after the fetch, and a day later prayer times have only moved by a minute or two.
  static ({List<PrayerItem> today, List<PrayerItem> nextDay}) resolveCachedDays({
    required List<PrayerItem> todayItems,
    required List<PrayerItem> nextDayItems,
    required String? timeStamp,
    required DateTime now,
  }) {
    bool isFromToday = timeStamp == null || timeStamp == DateFormat("yyyy-MM-dd").format(now);
    if (isFromToday || nextDayItems.isEmpty) {
      return (today: todayItems, nextDay: nextDayItems);
    }

    return (today: nextDayItems, nextDay: nextDayItems);
  }

  // Whether Android lets the app set exact alarms. On Android 12 the user can turn this off, and doing so also cancels the exact ones.
  static Future<bool> _canScheduleExactAlarms() async {
    if (!_isAndroid) {
      return true;
    }

    AndroidFlutterLocalNotificationsPlugin? androidPlugin = _notifications.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    return await androidPlugin?.canScheduleExactNotifications() ?? false;
  }

  // Runs the scheduling of one alert. A failure is logged and reported as false, so it doesn't stop the other alerts.
  static Future<bool> _tryScheduleAlert(String kind, Future<void> Function() schedule) async {
    try {
      await schedule();
      return true;
    } catch (error) {
      debugPrint("Scheduling a prayer alert ($kind) failed: $error");
      return false;
    }
  }

  // Returns false if any alert could not be scheduled.
  static Future<bool> _schedulePrayerDay({
    required DateTime now,
    required DateTime date,
    required List<PrayerItem> prayerItems,
    required bool athanEnabled,
    required Set<String> athanPrayersOff,
    required Set<String> reminderPrayersOff,
    required bool iqamahEnabled,
    required int iqamahOffsetMinutes,
    required String athanAudio,
    required String athanCustomAudioPath,
    required String athanVolume,
    required String reminderVolume,
    required bool reminderEnabled,
    required int reminderOffsetMinutes,
    required String? reminderSoundFilePath,
    required bool exactAlarmsAllowed,
    required bool useNativeAlarms,
    required AppLocalizations l10n,
    required bool append
  }) async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    List<int> managedIds = <int>[];
    bool isComplete = true;
    AndroidScheduleMode scheduleMode = exactAlarmsAllowed ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle;
    ({String soundResName, String? soundFilePath}) athanSound = AthanAlarmService.resolveAthanSound(
      audio: athanAudio,
      customPath: athanCustomAudioPath,
    );

    for (PrayerItem prayerItem in prayerItems) {
      if (prayerItem.id.toLowerCase() == "shurooq") {
        continue;
      }

      // Skip Jumuah athan, duhr athan replaces it on Fridays.
      if (athanEnabled && prayerItem.id.toLowerCase() != "jumuah" && !athanPrayersOff.contains(prayerItem.id.toLowerCase())) {
        DateTime? athanTime = _parsePrayerTimeForDate(prayerItem.startTime, date);

        if (athanTime != null && athanTime.isAfter(now)) {
          await initializeDateFormatting();

          int athanId = _notificationId(date: date, prayerId: prayerItem.id, kind: "athan");

          String title = "${l10n.athanReminder}: ${localizedPrayerName(l10n, prayerItem.id)}";
          String body = l10n.athanReminderNotificationDescription(
            localizedPrayerName(l10n, prayerItem.id),
            DateFormat.jm(l10n.localeName).format(athanTime),
          );

          localizedPrayerName(l10n, prayerItem.id);

          isComplete &= await _tryScheduleAlert("athan", () async {
            // Try to use the native implementation of Athan scheduling for Android.
            if (useNativeAlarms && await _tryScheduleNativeAlarm(
              id: athanId,
              triggerAt: athanTime,
              title: title,
              body: body,
              soundResName: athanSound.soundResName,
              soundFilePath: athanSound.soundFilePath,
              soundVolume: athanVolume,
            )) {
              return;
            }

            // For iOS, or if the native alarm can't be used, schedule just a notification
            await _scheduleAthanNotificationFallback(
              athanId: athanId,
              athanTime: athanTime,
              athanAudio: athanSound.soundResName,
              volume: athanVolume,
              title: title,
              body: body,
              scheduleMode: scheduleMode,
            );
          });

          managedIds.add(athanId);
        }
      }

      // Pre-athan reminder, independent of the athan alert. Must stay above the iqamah block since that one can skip to the next prayer.
      if (reminderEnabled && prayerItem.id.toLowerCase() != "jumuah" && !reminderPrayersOff.contains(prayerItem.id.toLowerCase())) {
        DateTime? athanTime = _parsePrayerTimeForDate(prayerItem.startTime, date);
        DateTime? reminderTime = (athanTime == null) ? null : preAthanReminderTime(
          athanTime: athanTime,
          minutesBefore: reminderOffsetMinutes,
          now: now,
        );

        if (reminderTime != null) {
          int reminderId = _notificationId(date: date, prayerId: prayerItem.id, kind: "pre_athan");

          isComplete &= await _tryScheduleAlert("pre_athan", () => _schedulePreAthanReminder(
            reminderId: reminderId,
            reminderTime: reminderTime,
            title: "${l10n.preAthanReminder}: ${localizedPrayerName(l10n, prayerItem.id)}",
            body: l10n.preAthanReminderNotificationDescription(
              localizedPrayerName(l10n, prayerItem.id),
              reminderOffsetMinutes,
            ),
            soundFilePath: reminderSoundFilePath,
            volume: reminderVolume,
            useNativeAlarm: useNativeAlarms,
            scheduleMode: scheduleMode,
          ));

          managedIds.add(reminderId);
        }
      }

      if (iqamahEnabled) {
        // Skip Jumuah iqamah scheduling on non-Friday days.
        if (prayerItem.id.toLowerCase() == "jumuah" && date.weekday != DateTime.friday) {
          continue;
        }

        // Skip Duhr iqamah scheduling on Fridays.
        if (prayerItem.id.toLowerCase() == "duhr" && date.weekday == DateTime.friday) {
          continue;
        }

        DateTime? iqamahTime = _parsePrayerTimeForDate(prayerItem.iqamahTime, date);

        if (iqamahTime != null) {
          DateTime reminderTime = iqamahTime.subtract(Duration(minutes: iqamahOffsetMinutes));

          if (reminderTime.isAfter(now)) {
            int iqamahId = _notificationId(date: date, prayerId: prayerItem.id, kind: "iqamah");

            isComplete &= await _tryScheduleAlert("iqamah", () => _notifications.zonedSchedule(
              id: iqamahId,
              title: "${l10n.iqamaahReminder}: ${localizedPrayerName(l10n, prayerItem.id)}",
              body: l10n.iqamaahReminderNotificationDescription(
                  localizedPrayerName(l10n, prayerItem.id),
                  iqamahOffsetMinutes.toString(),
                ),
              scheduledDate: _toUtc(reminderTime),
              notificationDetails: NotificationDetails(
                android: AndroidNotificationDetails(
                  Config.iqamahAlertChannel.id,
                  Config.iqamahAlertChannel.name,
                  channelDescription: Config.iqamahAlertChannel.description,
                  importance: Importance.high,
                  priority: Priority.high,
                  category: AndroidNotificationCategory.reminder,
                ),
                iOS: const DarwinNotificationDetails(
                  presentAlert: true,
                  presentBadge: true,
                  presentSound: true,
                  interruptionLevel: InterruptionLevel.timeSensitive,
                ),
              ),
              payload: "prayer_alert_v2:iqamah:$iqamahId",
              androidScheduleMode: scheduleMode,
            ));

            managedIds.add(iqamahId);
          }
        }
      }
    }

    if (append) {
      List<String> current = prefs.getStringList(managedIdsKey) ?? <String>[];
      List<String> nextIds = <String>{...current, ...managedIds.map((id) => id.toString())}.toList();
      await prefs.setStringList(managedIdsKey, nextIds);
    }

    return isComplete;
  }

  // Cancels all managed notifications and clears the managed ids and schedule fingerprint from shared preferences. Just in case API fails.
  // Returns false if the native alarms could not be cancelled.
  static Future<bool> _cancelManagedNotifications(SharedPreferences prefs) async {
    // First, so that the next run starts over if this one doesn't get to the end.
    await prefs.remove(scheduleFingerprintKey);

    List<String> managedIds = prefs.getStringList(managedIdsKey) ?? <String>[];

    // Only the pending ones: cancelling an alert that has just gone off would remove it from the screen.
    // Some may be missing from the managed ids, e.g. after preferences were cleared or a run failed halfway.
    List<PendingNotificationRequest> pendingRequests = await _notifications.pendingNotificationRequests();
    for (PendingNotificationRequest request in pendingRequests) {
      if (_isManagedRequest(request) || managedIds.contains(request.id.toString())) {
        await _notifications.cancel(id: request.id);
      }
    }

    bool isComplete = true;
    try {
      // An empty list cancels every alarm the native side still tracks, for the same reason.
      await AthanAlarmService.cancelAthanAlarms(const <int>[]);
    } catch (error) {
      // Keep iqamah notification cancellations even if native alarm cancel fails.
      debugPrint("Cancelling native prayer alerts failed: $error");
      isComplete = false;
    }

    await prefs.setStringList(managedIdsKey, <String>[]);
    return isComplete;
  }

  // Android rebuilds the instant from the local time and the zone name with its own time zone data, which may not know yet that
  // Kelowna stays at UTC-7. UTC is the same everywhere.
  static tz.TZDateTime _toUtc(DateTime time) => tz.TZDateTime.from(time, tz.UTC);

  static bool _isManagedRequest(PendingNotificationRequest request) {
    return request.payload?.startsWith("prayer_alert_v2:") ?? false;
  }

  // Time of the pre-athan reminder, or null if that time has already passed.
  @visibleForTesting
  static DateTime? preAthanReminderTime({
    required DateTime athanTime,
    required int minutesBefore,
    required DateTime now,
  }) {
    DateTime reminderTime = athanTime.subtract(Duration(minutes: minutesBefore));
    return reminderTime.isAfter(now) ? reminderTime : null;
  }

  // Schedules a native alarm that plays its sound itself. Returns false if that fails, so the caller can use a plain notification.
  static Future<bool> _tryScheduleNativeAlarm({
    required int id,
    required DateTime triggerAt,
    required String title,
    required String body,
    required String soundResName,
    required String? soundFilePath,
    required String soundVolume,
  }) async {
    try {
      await AthanAlarmService.scheduleAthanAlarm(
        id: id,
        triggerAt: triggerAt,
        title: title,
        body: body,
        soundResName: soundResName,
        soundFilePath: soundFilePath,
        soundVolume: soundVolume,
      );
      return true;
    } catch (error) {
      debugPrint("Native prayer alert failed, using a notification: $error");
      return false;
    }
  }

  // Schedules a reminder with the native alarm if a normal notification can't play it as chosen, otherwise as a normal notification.
  static Future<void> _schedulePreAthanReminder({
    required int reminderId,
    required DateTime reminderTime,
    required String title,
    required String body,
    required String? soundFilePath,
    required String volume,
    required bool useNativeAlarm,
    required AndroidScheduleMode scheduleMode,
  }) async {
    bool playsItself = AthanAlarmService.playsReminderItself(soundFilePath: soundFilePath, volume: volume);
    if (useNativeAlarm && playsItself && await _tryScheduleNativeAlarm(
      id: reminderId,
      triggerAt: reminderTime,
      title: title,
      body: body,
      soundResName: AthanAlarmService.systemNotificationAudio,
      soundFilePath: soundFilePath,
      soundVolume: volume,
    )) {
      return;
    }

    await _notifications.zonedSchedule(
      id: reminderId,
      title: title,
      body: body,
      scheduledDate: _toUtc(reminderTime),
      notificationDetails: _preAthanNotificationDetails(volume),
      payload: "prayer_alert_v2:pre_athan:$reminderId",
      androidScheduleMode: scheduleMode,
    );
  }

  static NotificationDetails _preAthanNotificationDetails(String volume) {
    bool isAlarmVolume = volume != AthanAlarmService.notificationVolume;

    return NotificationDetails(
      android: AndroidNotificationDetails(
        // The volume belongs to the channel and can't be changed later, so each has its own
        isAlarmVolume ? "${Config.preAthanAlertChannel.id}_alarm_volume" : Config.preAthanAlertChannel.id,
        isAlarmVolume ? "${Config.preAthanAlertChannel.name} (alarm volume)" : Config.preAthanAlertChannel.name,
        audioAttributesUsage: isAlarmVolume ? AudioAttributesUsage.alarm : AudioAttributesUsage.notification,
        channelDescription: Config.preAthanAlertChannel.description,
        importance: Importance.high,
        priority: Priority.high,
        // Newer Android versions only allow the alarm volume for alarms
        category: isAlarmVolume ? AndroidNotificationCategory.alarm : AndroidNotificationCategory.reminder,
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
        interruptionLevel: InterruptionLevel.timeSensitive,
      ),
    );
  }

  // Notification scheduling using notifications only used for athan when native android implementation doesn't work or if it's iOS
  static Future<void> _scheduleAthanNotificationFallback({
    required int athanId,
    required DateTime athanTime,
    required String athanAudio,
    required String volume,
    required String title,
    required String body,
    required AndroidScheduleMode scheduleMode,
  }) async {
    bool isAlarmVolume = volume != AthanAlarmService.notificationVolume;
    String iosSoundFileName = "${athanAudio}_short.caf";

    await _notifications.zonedSchedule(
      id: athanId,
      title: title,
      body: body,
      scheduledDate: _toUtc(athanTime),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          // Android 8+ takes the sound and its volume from the channel, which can't be changed later. So each sound has its own
          // channel, created by the plugin when the alert is shown.
          "${Config.athanAlertChannel.id}_$athanAudio${isAlarmVolume ? "" : "_notification_volume"}",
          "${Config.athanAlertChannel.name} (${athanAudio.replaceFirst("athan_", "")}${isAlarmVolume ? "" : ", notification volume"})",
          channelDescription: Config.athanAlertChannel.description,
          importance: Importance.max,
          priority: Priority.high,
          category: AndroidNotificationCategory.alarm,
          fullScreenIntent: true,
          sound: RawResourceAndroidNotificationSound(athanAudio),
          audioAttributesUsage: isAlarmVolume ? AudioAttributesUsage.alarm : AudioAttributesUsage.notification,
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
          sound: iosSoundFileName,
          interruptionLevel: InterruptionLevel.timeSensitive,
        ),
      ),
      payload: "prayer_alert_v2:athan:$athanId",
      androidScheduleMode: scheduleMode,
    );
  }

  static List<PrayerItem> _readPrayerItemsFromPrefs(SharedPreferences prefs, { required String key }) {
    List<String> raw = prefs.getStringList(key) ?? <String>[];
    List<PrayerItem> items = <PrayerItem>[];

    for (String row in raw) {
      try {
        Map<String, dynamic> decoded = jsonDecode(row);
        items.add(
          PrayerItem(
            id: decoded["id"],
            startTime: decoded["start"],
            iqamahTime: decoded["iqamah"],
          ),
        );
      } catch (_) {
        // Ignore broken prayer items and keep scheduling from last valid rows.
      }
    }

    return items;
  }

  static DateTime? _parsePrayerTimeForDate(String value, DateTime date) {
    if (value == "No Internet") {
      return null;
    }

    try {
      DateTime parsed = DateFormat("h:m a").parse(value);
      return tz.TZDateTime(
        KelownaTimezone.location,
        date.year,
        date.month,
        date.day,
        parsed.hour,
        parsed.minute,
      );
    } catch (_) {
      return null;
    }
  }

  static String localizedPrayerName(AppLocalizations l10n, String prayerId) {
    switch (prayerId.toLowerCase()) {
      case "fajr":
        return l10n.fajr;
      case "shurooq":
        return l10n.shurooq;
      case "duhr":
        return l10n.duhr;
      case "asr":
        return l10n.asr;
      case "maghrib":
        return l10n.maghrib;
      case "isha":
        return l10n.isha;
      case "jumuah":
        return l10n.jumuah;
      default:
        return l10n.unknownPrayer;
    }
  }

  static int _notificationId({ required DateTime date, required String prayerId, required String kind }) {
    String token = "${date.year}-${date.month}-${date.day}-$prayerId-$kind-v2";
    return token.hashCode & 0x7fffffff;
  }

  static String _buildScheduleFingerprint({
    required DateTime date,
    required bool exactAlarmsAllowed,
    required String localeCode,
    required bool athanEnabled,
    required Set<String> athanPrayersOff,
    required Set<String> reminderPrayersOff,
    required bool iqamahEnabled,
    required int iqamahOffsetMinutes,
    required String athanAudio,
    required String athanCustomAudioPath,
    required String athanVolume,
    required String reminderVolume,
    required String athanCustomAudioName,
    required bool reminderEnabled,
    required int reminderOffsetMinutes,
    required String reminderAudio,
    required String reminderCustomAudioPath,
    required String reminderCustomAudioName,
    required List<PrayerItem> todayItems,
    required List<PrayerItem> nextDayItems,
  }) {
    String encode(List<PrayerItem> items) => items.map((item) => "${item.id}|${item.startTime}|${item.iqamahTime}").join(";");

    return [
      // Raise this when alerts are scheduled in a different way, so an app update replaces the ones that are already waiting
      "v2",
      KelownaTimezone.id,
      "${date.year}-${date.month}-${date.day}",
      exactAlarmsAllowed,
      localeCode,
      athanEnabled,
      athanPrayersOff.join(","),
      reminderPrayersOff.join(","),
      iqamahEnabled,
      iqamahOffsetMinutes,
      athanAudio,
      athanCustomAudioPath,
      athanCustomAudioName,
      athanVolume,
      reminderVolume,
      reminderEnabled,
      reminderOffsetMinutes,
      reminderAudio,
      reminderCustomAudioPath,
      reminderCustomAudioName,
      encode(todayItems),
      encode(nextDayItems),
    ].join("::");
  }

  // Initializes the notification plugin and sets the local timezone. Should only run once per app lifecycle.
  static Future<void> _initNotifications() async {
    if (_isInitialized) {
      return;
    }

    tz.setLocalLocation(KelownaTimezone.location);

    const AndroidInitializationSettings androidInit = AndroidInitializationSettings("@mipmap/ic_launcher");
    const DarwinInitializationSettings iosInit = DarwinInitializationSettings();

    await _notifications.initialize(settings: const InitializationSettings(android: androidInit, iOS: iosInit));

    if (_isAndroid) {
      AndroidFlutterLocalNotificationsPlugin? androidPlugin =_notifications.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.createNotificationChannel(Config.athanAlertChannel);
      await androidPlugin?.createNotificationChannel(Config.iqamahAlertChannel);
      await androidPlugin?.createNotificationChannel(Config.preAthanAlertChannel);
    }

    _isInitialized = true;
  }

  // Runs a user-facing preview: native Athan alarm on Android, notification fallback on iOS.
  static Future<void> triggerAthanNotificationPreview({
    required String title,
    required String body,
  }) async {
    await _initNotifications();
    SharedPreferences prefs = await SharedPreferences.getInstance();
    ({String soundResName, String? soundFilePath}) athanSound = AthanAlarmService.resolveAthanSound(
      audio: prefs.getString("athanAudio") ?? AthanAlarmService.defaultAthanAudio,
      customPath: prefs.getString("athanCustomAudioPath") ?? "",
    );

    String volume = prefs.getString("athanVolume") ?? AthanAlarmService.alarmVolume;

    if (_isAndroid && await AthanAlarmService.isAvailable()) {
      await AthanAlarmService.triggerTestAthanNow(
        title: title,
        body: body,
        soundResName: athanSound.soundResName,
        soundFilePath: athanSound.soundFilePath,
        soundVolume: volume,
      );
      return;
    }

    int id = DateTime.now().millisecondsSinceEpoch & 0x7fffffff;
    await _scheduleAthanNotificationFallback(
      athanId: id,
      athanTime: DateTime.now().add(const Duration(seconds: 1)),
      athanAudio: athanSound.soundResName,
      volume: volume,
      title: title,
      body: body,
      scheduleMode: await _canScheduleExactAlarms() ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  // Runs a user-facing preview of the pre-athan reminder: played the same way as the scheduled one.
  static Future<void> triggerPreAthanReminderPreview({
    required String title,
    required String body,
  }) async {
    await _initNotifications();
    SharedPreferences prefs = await SharedPreferences.getInstance();
    String? soundFilePath = AthanAlarmService.resolveReminderSoundFile(
      audio: prefs.getString("preAthanReminderAudio") ?? AthanAlarmService.systemNotificationAudio,
      customPath: prefs.getString("preAthanReminderCustomAudioPath") ?? "",
    );

    String volume = prefs.getString("preAthanReminderVolume") ?? AthanAlarmService.alarmVolume;

    bool playsItself = AthanAlarmService.playsReminderItself(soundFilePath: soundFilePath, volume: volume);
    if (playsItself && await AthanAlarmService.isAvailable()) {
      await AthanAlarmService.triggerTestAthanNow(
        title: title,
        body: body,
        soundResName: AthanAlarmService.systemNotificationAudio,
        soundFilePath: soundFilePath,
        soundVolume: volume,
      );
      return;
    }

    await _notifications.show(
      id: DateTime.now().millisecondsSinceEpoch & 0x7fffffff,
      title: title,
      body: body,
      notificationDetails: _preAthanNotificationDetails(volume),
    );
  }
}
