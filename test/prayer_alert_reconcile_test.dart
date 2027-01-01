import "dart:convert";

import "package:firebase_messaging/firebase_messaging.dart";
import "package:flutter/foundation.dart";
import "package:flutter/services.dart";
import "package:flutter_local_notifications/flutter_local_notifications.dart";
import "package:flutter_test/flutter_test.dart";
import "package:kelowna_islamic_center/config.dart";
import "package:kelowna_islamic_center/services/alert_pause_service.dart";
import "package:kelowna_islamic_center/services/cloud_messaging_service.dart";
import "package:kelowna_islamic_center/services/kelowna_timezone.dart";
import "package:kelowna_islamic_center/services/prayer_alert_scheduler_service.dart";
import "package:shared_preferences/shared_preferences.dart";
import "package:timezone/timezone.dart" as tz;

// The native alarms are not available in tests, so athans are scheduled as plain notifications here
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // The plugin's side: what is waiting, was cancelled or was shown
  late Map<int, Map<dynamic, dynamic>> pending;
  late List<int> cancelled;
  late List<Map<dynamic, dynamic>> shown;
  late bool exactAlarmsAllowed;
  late tz.TZDateTime now;

  // Times in the far future, because the plugin refuses the past
  tz.TZDateTime time(int hour, int minute, [int second = 0]) =>
      tz.TZDateTime(KelownaTimezone.location, 2035, 12, 11, hour, minute, second);

  const List<(String, String, String)> fewPrayers = [
    ("fajr", "6:00 AM", "6:30 AM"),
    ("shurooq", "7:45 AM", "7:45 AM"),
    ("isha", "6:00 PM", "6:30 PM"),
  ];
  // Written like the server does
  const List<(String, String, String)> allPrayers = [
    ("fajr", "6:00 AM", "6:30 AM"),
    ("shurooq", "7:45 AM", "7:45 AM"),
    ("Duhr", "12:05 PM", "12:45 PM"),
    ("Asr", "2:00 PM", "2:30 PM"),
    ("Maghrib", "4:00 PM", "4:05 PM"),
    ("Isha", "5:00 PM", "6:30 PM"),
    ("Jumuah", "1:30 PM", "1:45 PM"),
  ];

  void setPreferences([Map<String, Object> preferences = const {}, List<(String, String, String)> prayers = fewPrayers]) {
    List<String> times = [
      for ((String, String, String) prayer in prayers)
        jsonEncode({"id": prayer.$1, "start": prayer.$2, "iqamah": prayer.$3}),
    ];
    SharedPreferences.setMockInitialValues({
      "locale": "en",
      "prayerTimeStamp": "2035-12-11",
      "prayerTimes": times,
      "prayerTimesNextDay": times,
      ...preferences,
    });
  }

  setUp(() {
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    pending = {};
    cancelled = [];
    shown = [];
    exactAlarmsAllowed = true;
    now = time(5, 0);
    PrayerAlertSchedulerService.currentTime = () => now;
    setPreferences();

    TestDefaultBinaryMessenger messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    void mock(String channel, Future<Object?> Function(MethodCall call) handler) =>
        messenger.setMockMethodCallHandler(MethodChannel(channel), handler);

    mock("dexterous.com/flutter/local_notifications", (call) async {
      switch (call.method) {
        case "initialize":
          return true;
        case "canScheduleExactNotifications":
          return exactAlarmsAllowed;
        case "zonedSchedule":
          pending[call.arguments["id"]] = call.arguments;
        case "cancel":
          cancelled.add(call.arguments["id"]);
          pending.remove(call.arguments["id"]);
        case "show":
          shown.add(call.arguments);
        case "pendingNotificationRequests":
          return [
            for (Map<dynamic, dynamic> request in pending.values)
              {for (String key in ["id", "title", "body", "payload"]) key: request[key]}
          ];
      }
      return null;
    });
  });

  tearDown(() => PrayerAlertSchedulerService.currentTime = KelownaTimezone.now);

  Future<void> reconcile() => PrayerAlertSchedulerService.reconcileSchedules(force: true);

  // Scheduled UTC times of one kind of alert
  List<String> timesOf(String kind) => [
        for (Map<dynamic, dynamic> request in pending.values)
          if (request["payload"].startsWith("prayer_alert_v2:$kind:")) request["scheduledDateTime"]
      ];

  test("alerts are sent as UTC, with Kelowna time in the text", () async {
    await reconcile();

    // Kelowna is at UTC-7 in winter too
    expect(timesOf("athan"), containsAll(["2035-12-11T13:00:00", "2035-12-12T01:00:00"]));
    expect(timesOf("iqamah"), contains("2035-12-11T13:15:00"));
    expect(pending.values.map((request) => request["timeZoneName"]).toSet(), {"UTC"});
    Map<dynamic, dynamic> fajr = pending.values.firstWhere((request) => request["scheduledDateTime"] == "2035-12-11T13:00:00");
    expect(fajr["body"].replaceAll("\u202f", " "), contains("6:00 AM"));
  });

  test("the switches work independently", () async {
    for ((bool, bool, bool) on in const [(true, false, false), (false, true, false), (false, false, true), (false, false, false)]) {
      setPreferences({"athanTimeAlert": on.$1, "iqamahTimeAlert": on.$2, "preAthanReminderAlert": on.$3});
      await reconcile();
      expect((timesOf("athan").length, timesOf("iqamah").length, timesOf("pre_athan").length),
          (on.$1 ? 4 : 0, on.$2 ? 4 : 0, on.$3 ? 4 : 0));
    }
  });

  test("the athan and its reminder can be off for one prayer", () async {
    setPreferences({"preAthanReminderAlert": true, "athanTimeAlert_fajr": false, "preAthanReminderAlert_isha": false});
    await PrayerAlertSchedulerService.reconcileSchedules();
    // Only isha, today and tomorrow
    expect(timesOf("athan"), unorderedEquals(["2035-12-12T01:00:00", "2035-12-13T01:00:00"]));
    // Only fajr
    expect(timesOf("pre_athan"), unorderedEquals(["2035-12-11T12:50:00", "2035-12-12T12:50:00"]));
    expect(timesOf("iqamah"), hasLength(4));

    // Also picked up by a run that isn't forced
    await (await SharedPreferences.getInstance()).setBool("athanTimeAlert_fajr", true);
    await PrayerAlertSchedulerService.reconcileSchedules();
    expect(timesOf("athan"), hasLength(4));
  });

  test("there is no reminder before the athan on iOS", () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    IOSFlutterLocalNotificationsPlugin.registerWith();
    setPreferences({"preAthanReminderAlert": true});
    await reconcile();
    expect(timesOf("pre_athan"), isEmpty);
    expect(timesOf("athan"), hasLength(4));
  });

  test("alerts are inexact without the exact alarm permission", () async {
    Set<dynamic> modes() => pending.values.map((request) => request["platformSpecifics"]["scheduleMode"]).toSet();
    await reconcile();
    expect(modes(), {"exactAllowWhileIdle"});

    exactAlarmsAllowed = false;
    await PrayerAlertSchedulerService.reconcileSchedules();
    expect(modes(), {"inexactAllowWhileIdle"});
    expect(timesOf("athan"), hasLength(4));
  });

  test("each athan sound has its own channel at alarm volume", () async {
    setPreferences({"athanAudio": "athan_makkah", "iqamahTimeAlert": false});
    await reconcile();
    Map<dynamic, dynamic> details = pending.values.first["platformSpecifics"];
    expect(details["channelId"], "${Config.athanAlertChannel.id}_athan_makkah");
    expect(details["sound"], "athan_makkah");
    expect(details["audioAttributesUsage"], AudioAttributesUsage.alarm.value);
  });

  test("each alert uses the chosen volume, on a channel of its own", () async {
    Set<String> reminderCategories() => {
          for (Map<dynamic, dynamic> request in pending.values)
            if (request["payload"].startsWith("prayer_alert_v2:pre_athan:")) request["platformSpecifics"]["category"]
        };
    Set<(String, int)> channelsOf(String kind) => {
          for (Map<dynamic, dynamic> request in pending.values)
            if (request["payload"].startsWith("prayer_alert_v2:$kind:"))
              (request["platformSpecifics"]["channelId"], request["platformSpecifics"]["audioAttributesUsage"])
        };
    int alarm = AudioAttributesUsage.alarm.value;
    int notification = AudioAttributesUsage.notification.value;

    setPreferences({"preAthanReminderAlert": true});
    await reconcile();
    expect(channelsOf("athan"), {("athan_alert_channel_athan_default", alarm)});
    expect(channelsOf("pre_athan"), {("pre_athan_alert_channel_alarm_volume", alarm)});
    // Android only allows the alarm volume for alarms
    expect(reminderCategories(), {"alarm"});

    // Also picked up by a run that isn't forced
    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString("athanVolume", "notification");
    await prefs.setString("preAthanReminderVolume", "notification");
    await PrayerAlertSchedulerService.reconcileSchedules();
    expect(channelsOf("athan"), {("athan_alert_channel_athan_default_notification_volume", notification)});
    expect(channelsOf("pre_athan"), {("pre_athan_alert_channel", notification)});
    expect(reminderCategories(), {"reminder"});
  });

  test("an alert that is about to go off is left alone first", () async {
    setPreferences({"iqamahTimeAlert": false});
    await reconcile();
    int fajr = pending.keys.firstWhere((id) => pending[id]!["scheduledDateTime"] == "2035-12-11T13:00:00");

    now = time(5, 59, 59);
    Future<void> run = reconcile();
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(cancelled, isEmpty);

    // It goes off
    pending.remove(fajr);
    now = time(6, 0, 2);
    await run;
    // Neither set again nor removed from the screen, and the others are back
    expect(cancelled, allOf(isNot(contains(fajr)), hasLength(3)));
    expect(timesOf("athan"), hasLength(3));
  });

  // Kelowna times of one kind of alert as "day hour:minute", sorted
  List<String> localTimesOf(String kind) => [
        for (String utc in timesOf(kind)) tz.TZDateTime.from(DateTime.parse("${utc}Z"), KelownaTimezone.location)
      ].map((time) => "${time.day} ${time.hour}:${time.minute.toString().padLeft(2, "0")}").toList()..sort();

  Future<void> setAll(Map<String, Object> changes) async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    for (MapEntry<String, Object> change in changes.entries) {
      await switch (change.value) {
        int value => prefs.setInt(change.key, value),
        bool value => prefs.setBool(change.key, value),
        Object value => prefs.setString(change.key, value as String),
      };
    }
  }

  // 2035-12-11 is a Tuesday
  tz.TZDateTime on(int day, int hour, [int minute = 0, int second = 0]) =>
      tz.TZDateTime(KelownaTimezone.location, 2035, 12, day, hour, minute, second);

  group("Reminder times", () {
    void setAlerts(int day, [Map<String, Object> preferences = const {}]) => setPreferences({
          "preAthanReminderAlert": true,
          "prayerTimeStamp": "2035-12-$day",
          ...preferences,
        }, allPrayers);

    test("the one time of an existing user counts for all, with Jumuah on Fridays", () async {
      now = on(13, 5);
      setAlerts(13, {"preAthanReminderTime": 20});
      await reconcile();
      expect(localTimesOf("pre_athan"), [
        "13 11:45", "13 13:40", "13 15:40", "13 16:40", "13 5:40", // Thursday
        "14 13:10", "14 13:40", "14 15:40", "14 16:40", "14 5:40", // Friday, 13:10 for Jumuah and nothing before Duhr
      ]);
      // The athan stays the one of Duhr
      expect(localTimesOf("athan"), allOf(hasLength(10), contains("14 12:05"), isNot(contains("14 13:30"))));

      Map<dynamic, dynamic> jumuah = pending.values.firstWhere((request) => request["scheduledDateTime"] == "2035-12-14T20:10:00");
      expect(jumuah["title"], startsWith("Jumuah Reminder: Jumuah"));
      expect(jumuah["body"], startsWith("20 minutes left before Jumuah"));

      // And back to Duhr on Saturday
      now = on(15, 0, 1);
      setAlerts(15);
      await reconcile();
      expect(localTimesOf("pre_athan"), allOf(hasLength(10), contains("15 11:55"), isNot(contains("15 13:20"))));
    });

    test("Jumuah starts as Duhr is, and has its own switch after that", () async {
      now = on(14, 5);
      setAlerts(14, {"preAthanReminderAlert_duhr": false});
      await reconcile();
      expect(localTimesOf("pre_athan"), isNot(anyElement(startsWith("14 13:20"))));

      await setAll({"preAthanReminderAlert_jumuah": true});
      await PrayerAlertSchedulerService.reconcileSchedules();
      expect(localTimesOf("pre_athan"), contains("14 13:20"));
      expect(localTimesOf("pre_athan"), isNot(contains("15 11:55")));
    });

    test("each prayer can have its own, also picked up by a run that isn't forced", () async {
      now = on(14, 5);
      setAlerts(14);
      await reconcile();
      await setAll({"preAthanReminderTime_fajr": 45, "preAthanReminderTime_jumuah": 60, "preAthanReminderTime_isha": 0});
      await PrayerAlertSchedulerService.reconcileSchedules();
      expect(localTimesOf("pre_athan"), containsAll(["14 5:15", "14 12:30", "14 13:50", "14 16:50", "15 11:55"]));
      expect(localTimesOf("pre_athan"), hasLength(10));

      // One whose time has passed is left out, even before the athan
      now = on(14, 5, 15);
      await reconcile();
      expect(localTimesOf("pre_athan"), isNot(contains("14 5:15")));
      expect(localTimesOf("athan"), contains("14 6:00"));
    });

    test("comes silently while an athan may still be playing", () async {
      now = on(14, 5);
      // Maghrib is at 16:00, Isha at 17:00
      for ((int, bool, bool) step in const [(61, true, false), (60, true, true), (57, true, true), (56, true, false), (60, false, false)]) {
        setAlerts(14, {"preAthanReminderTime_isha": step.$1, "athanTimeAlert_maghrib": step.$2});
        await reconcile();
        String time = "2035-12-14T${step.$1 > 60 ? "22:59" : "23:0${60 - step.$1}"}:00";
        Map<dynamic, dynamic> reminder = pending.values.singleWhere((request) =>
            request["payload"].startsWith("prayer_alert_v2:pre_athan:") && request["scheduledDateTime"] == time);
        expect(reminder["platformSpecifics"]["silent"], step.$3, reason: "$step");
        expect(localTimesOf("athan").contains("14 16:00"), step.$2);
      }
    });
  });

  group("Pause", () {
    tearDown(() => AlertPauseService.saved.value = null);

    void setAlerts() => setPreferences({"preAthanReminderAlert": true}, allPrayers);
    Future<void> pauseUntil(tz.TZDateTime end) async {
      await setAll({
        AlertPauseService.pausedFromKey: now.millisecondsSinceEpoch,
        AlertPauseService.pausedUntilKey: end.millisecondsSinceEpoch,
      });
      await PrayerAlertSchedulerService.reconcileSchedules();
    }

    test("ends an hour, at midnight in Kelowna, 3 or 7 days later", () {
      // Without the seconds
      tz.TZDateTime lastEvening = tz.TZDateTime(KelownaTimezone.location, 2035, 12, 31, 23, 30, 42, 500);
      expect([for (AlertPause pause in AlertPause.values) pause.endFrom(lastEvening)], [
        tz.TZDateTime(KelownaTimezone.location, 2036, 1, 1, 0, 30),
        tz.TZDateTime(KelownaTimezone.location, 2036, 1, 1),
        tz.TZDateTime(KelownaTimezone.location, 2036, 1, 3, 23, 30),
        tz.TZDateTime(KelownaTimezone.location, 2036, 1, 7, 23, 30),
      ]);
      expect(AlertPause.untilTomorrow.endFrom(on(12, 0)), on(13, 0));
    });

    test("leaves out what is before its end, and has the rest waiting already", () async {
      setAlerts();
      now = on(11, 11);
      await reconcile();
      expect(pending, hasLength(27));

      // Exactly at the time of the reminder before Asr
      await pauseUntil(on(11, 13, 50));
      expect(localTimesOf("athan").where((time) => time.startsWith("11")), ["11 14:00", "11 16:00", "11 17:00"]);
      expect(localTimesOf("pre_athan").where((time) => time.startsWith("11")), ["11 13:50", "11 15:50", "11 16:50"]);
      expect(localTimesOf("iqamah").where((time) => time.startsWith("11")), ["11 14:15", "11 15:50", "11 18:15"]);

      // A minute later only the reminder is left out as well, though its athan isn't
      await pauseUntil(on(11, 13, 51));
      expect(localTimesOf("pre_athan"), isNot(contains("11 13:50")));
      expect(localTimesOf("athan"), contains("11 14:00"));

      await pauseUntil(on(12, 0));
      expect([...localTimesOf("athan"), ...localTimesOf("pre_athan"), ...localTimesOf("iqamah")], everyElement(startsWith("12 ")));
      expect(pending, hasLength(15));
    });

    test("over several days ends by itself, and doesn't change the choices", () async {
      setAlerts();
      await setAll({"athanTimeAlert_asr": false});
      await pauseUntil(on(14, 12));
      expect(pending, isEmpty);
      now = on(12, 5);
      await PrayerAlertSchedulerService.reconcileSchedules();
      expect(pending, isEmpty);

      // The background task on the day before the end
      now = on(13, 5);
      await PrayerAlertSchedulerService.reconcileSchedules();
      expect(localTimesOf("athan"), ["14 12:05", "14 16:00", "14 17:00"]);
      expect(localTimesOf("pre_athan"), contains("14 13:20"));

      // Nothing to do at the end itself
      Map<int, Object?> waiting = {...pending};
      now = on(13, 23, 59);
      await PrayerAlertSchedulerService.reconcileSchedules();
      expect(pending, waiting);
    });

    test("set while the clock was wrong costs at most the chosen length", () async {
      // Days that the clock was ahead, and the days with silent athans once that time comes
      for ((int, Set<int>) step in const [(20, {31, 32, 33}), (5, {16, 17, 18}), (-5, {})]) {
        setAlerts();
        await setAll({"preAthanReminderAlert": false, "iqamahTimeAlert": false});
        now = on(11 + step.$1, 8);
        await AlertPauseService.pause(AlertPause.threeDays);
        await PrayerAlertSchedulerService.reconcileSchedules();
        expect(pending.values.where((alert) => DateTime.parse("${alert["scheduledDateTime"]}Z").isBefore(now.add(const Duration(hours: 24)))), isEmpty);

        // The right time again. Not forced, so the fingerprint has to notice it.
        for (int day = 11; day <= 40; day++) {
          now = on(day, 8, 1);
          await PrayerAlertSchedulerService.reconcileSchedules();
          int athans = localTimesOf("athan").where((time) => time.startsWith("${on(day, 0).day} ")).length;
          expect(athans, step.$2.contains(day) ? 0 : 4, reason: "${step.$1} $day");
        }
      }
    });

    test("survives a correction of the clock by a minute, and doesn't count without a start", () async {
      setAlerts();
      await AlertPauseService.pause(AlertPause.oneWeek);
      for ((tz.TZDateTime, int) step in [(on(11, 4, 59), 0), (on(11, 4, 50), 0), (on(11, 4, 49), 30), (on(11, 5), 0)]) {
        now = step.$1;
        await PrayerAlertSchedulerService.reconcileSchedules();
        expect(pending, hasLength(step.$2), reason: "$now");
      }

      await (await SharedPreferences.getInstance()).remove(AlertPauseService.pausedFromKey);
      await PrayerAlertSchedulerService.reconcileSchedules();
      expect(pending, hasLength(30));
    });

    test("comes back at once with resume", () async {
      setAlerts();
      await AlertPauseService.pause(AlertPause.oneWeek);
      await PrayerAlertSchedulerService.reconcileSchedules();
      expect(AlertPauseService.saved.value, (start: on(11, 5), end: on(18, 5)));
      expect(pending, isEmpty);

      await AlertPauseService.resume();
      await PrayerAlertSchedulerService.reconcileSchedules();
      expect(AlertPauseService.saved.value, isNull);
      expect(pending, hasLength(30));
    });

    test("also stops an alert that is about to go off", () async {
      setAlerts();
      await reconcile();
      now = on(11, 5, 59, 59);
      await pauseUntil(on(11, 7));
      expect(localTimesOf("athan"), isNot(contains("11 6:00")));
    });

    test("works on iOS", () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      IOSFlutterLocalNotificationsPlugin.registerWith();
      setAlerts();
      await pauseUntil(on(12, 0));
      expect(localTimesOf("athan"), hasLength(5));
      expect(localTimesOf("pre_athan"), isEmpty);
    });
  });

  group("Athan sound", () {
    Map<String, String> soundsByTime() => {
          for (Map<dynamic, dynamic> request in pending.values)
            if (request["payload"].startsWith("prayer_alert_v2:athan:"))
              request["scheduledDateTime"]: request["platformSpecifics"]["sound"]
        };

    test("each prayer can have its own, and one that is waiting changes", () async {
      setPreferences({"athanAudio": "athan_makkah"});
      await reconcile();
      expect(soundsByTime().values.toSet(), {"athan_makkah"});

      await setAll({"athanAudio_isha": "athan_medina", "athanAudio_fajr": ""});
      await PrayerAlertSchedulerService.reconcileSchedules();
      expect(soundsByTime(), {
        "2035-12-11T13:00:00": "athan_makkah", "2035-12-12T01:00:00": "athan_medina",
        "2035-12-12T13:00:00": "athan_makkah", "2035-12-13T01:00:00": "athan_medina",
      });
    });

    test("the fingerprint has the sounds and minutes in a fixed form and order", () async {
      setPreferences({
        "athanAudio": "athan_makkah", "athanAudio_fajr": "custom", "athanCustomAudioPath_fajr": "/files/athanFajr",
        "preAthanReminderAlert": true, "preAthanReminderTime": 12,
      });
      await reconcile();
      String fingerprint = (await SharedPreferences.getInstance()).getString(PrayerAlertSchedulerService.scheduleFingerprintKey)!;
      expect(fingerprint, contains("::fajr=athan_default|/files/athanFajr;duhr=athan_makkah|;asr=athan_makkah|;maghrib=athan_makkah|;isha=athan_makkah|::"));
      expect(fingerprint, contains("::fajr=12;duhr=12;asr=12;maghrib=12;isha=12;jumuah=12::"));
    });

    test("an own file belongs to one prayer", () async {
      setPreferences({
        "athanAudio": "custom", "athanCustomAudioPath": "/files/athan",
        "athanAudio_asr": "custom", "athanCustomAudioPath_asr": "/files/athanAsr",
        "athanAudio_isha": "athan_medina", "athanCustomAudioPath_isha": "/files/athanIsha",
      });
      SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(PrayerAlertSchedulerService.readAthanSound(prefs).soundFilePath, "/files/athan");
      expect(PrayerAlertSchedulerService.readAthanSound(prefs, "fajr").soundFilePath, "/files/athan");
      // The default takes over if the file is gone
      expect(PrayerAlertSchedulerService.readAthanSound(prefs, "asr"), (soundResName: "athan_default", soundFilePath: "/files/athanAsr"));
      expect(PrayerAlertSchedulerService.readAthanSound(prefs, "isha"), (soundResName: "athan_medina", soundFilePath: null));
    });
  });

  testWidgets("announcements are only shown while they are switched on", (tester) async {
    Future<int> receive({required String channelId}) async {
      shown.clear();
      CloudMessagingService.foregroundMessageHandler(RemoteMessage(
        notification: RemoteNotification(title: "Title", body: "Body", android: AndroidNotification(channelId: channelId)),
      ));
      await tester.pump();
      return shown.length;
    }

    expect(await receive(channelId: Config.announcementsChannel.id), 1);
    setPreferences({"announcementAlert": false});
    expect(await receive(channelId: Config.announcementsChannel.id), 0);
    expect(await receive(channelId: Config.iqamahAlertChannel.id), 1);
  });
}
