import "dart:convert";

import "package:firebase_messaging/firebase_messaging.dart";
import "package:flutter/foundation.dart";
import "package:flutter/services.dart";
import "package:flutter_local_notifications/flutter_local_notifications.dart";
import "package:flutter_test/flutter_test.dart";
import "package:kelowna_islamic_center/config.dart";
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

  void setPreferences([Map<String, Object> preferences = const {}]) {
    List<String> times = [
      for ((String, String, String) prayer in [
        ("fajr", "6:00 AM", "6:30 AM"),
        ("shurooq", "7:45 AM", "7:45 AM"),
        ("isha", "6:00 PM", "6:30 PM"),
      ])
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
