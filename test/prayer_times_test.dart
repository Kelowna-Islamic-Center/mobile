import "dart:async";
import "dart:convert";

import "package:flutter/foundation.dart";
import "package:flutter_test/flutter_test.dart";
import "package:http/http.dart" as http;
import "package:http/testing.dart";
import "package:kelowna_islamic_center/config.dart";
import "package:kelowna_islamic_center/sections/prayer/prayer_controller.dart";
import "package:kelowna_islamic_center/sections/prayer/times_warning.dart";
import "package:kelowna_islamic_center/sections/settings/settings_controller.dart";
import "package:kelowna_islamic_center/services/api_fetch_service.dart";
import "package:kelowna_islamic_center/structs/prayer_item.dart";
import "package:shared_preferences/shared_preferences.dart";
// ignore: depend_on_referenced_packages
import "package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart";

class _RecordingStore extends InMemorySharedPreferencesStore {
  final List<String> writes = [];

  _RecordingStore() : super.empty();

  @override
  Future<bool> setValue(String valueType, String key, Object value) {
    writes.add(key);
    return super.setValue(valueType, key, value);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DateTime now;
  late List<Uri> requests;
  late List<String> logs;
  DebugPrintCallback originalDebugPrint = debugPrint;

  setUp(() {
    now = DateTime(2026, 6, 2, 12);
    requests = [];
    logs = [];
    SharedPreferences.setMockInitialValues({});
    debugPrint = (String? message, {int? wrapWidth}) => logs.add(message ?? "");
  });
  tearDown(() => debugPrint = originalDebugPrint);

  List<Map<String, String>> day(String fajr) => [
        for (String id in ["fajr", "shurooq", "Duhr", "Asr", "Maghrib", "Isha", "Jumuah"])
          {"id": id, "start": id == "fajr" ? fajr : "1:00 PM", "iqamah": "1:15 PM"}
      ];
  List<String> saved(String fajr) => [for (Map<String, String> item in day(fajr)) jsonEncode(item)];

  bool isNextDay(Uri url) => url.queryParameters["day"] == "tomorrow";
  bool isHanbali(Uri url) => url.queryParameters["method"] == "hanbali";

  // Runs with a server that answers with 4:00 AM and 4:01 AM, or 5:00 AM and 5:01 AM for Hanbali
  Future<T> withServer<T>(Future<T> Function() body, {FutureOr<http.Response?> Function(Uri url)? answer}) =>
      http.runWithClient(body, () => MockClient((request) async {
            requests.add(request.url);
            return await answer?.call(request.url) ??
                http.Response(jsonEncode(day("${isHanbali(request.url) ? 5 : 4}:0${isNextDay(request.url) ? 1 : 0} AM")), 200);
          }));

  Future<Map<String, dynamic>> fetch() => PrayerController.fetchPrayerTimes(now: () => now);
  String fajrOf(Map<String, dynamic> result, [String key = "data"]) => (result[key] as List<PrayerItem>).first.startTime;

  test("are saved with the date last, and the alerts are rescheduled", () async {
    _RecordingStore store = _RecordingStore();
    SharedPreferencesStorePlatform.instance = store;

    Map<String, dynamic> result = await withServer(fetch);
    expect((fajrOf(result), fajrOf(result, "dataForNextDay")), ("4:00 AM", "4:01 AM"));
    expect((result["timeStampDiff"], result["day"], result["isOtherMethod"]), (0, DateTime(2026, 6, 2), false));
    expect(store.writes.where((key) => key.startsWith("flutter.prayer")).take(4), [
      "flutter.prayerTimes",
      "flutter.prayerTimesNextDay",
      "flutter.prayerCalculationMethodStamp",
      "flutter.prayerTimeStamp",
    ]);
    await pumpEventQueue();
    // A reschedule can't finish in a test
    expect(logs, contains(contains("Rescheduling prayer alerts failed")));

    await withServer(fetch);
    expect(requests, hasLength(2));
  });

  test("are requested once by everything that asks at the same moment", () async {
    await withServer(() => Future.wait([fetch(), fetch(), ApiFetchService.updatePrayerTimes(now: () => now)]));
    expect(requests, hasLength(2));
  });

  test("have names in the app's language, English if it's not supported", () async {
    for ((String, String) step in const [("fr", "Fajr"), ("ur", "Fajr"), ("ar", "الفجر")]) {
      SharedPreferences.setMockInitialValues({"locale": step.$1});
      Map<String, dynamic> result = await withServer(fetch);
      expect((result["data"] as List<PrayerItem>).first.name, startsWith(step.$2));
    }
  });

  test("that arrive after midnight are requested again", () async {
    now = DateTime(2026, 6, 2, 23, 59, 59);
    Map<String, dynamic> result = await withServer(fetch, answer: (url) {
      if (requests.length > 2) {
        return http.Response(jsonEncode(day(isNextDay(url) ? "4:03 AM" : "4:02 AM")), 200);
      }
      now = DateTime(2026, 6, 3, 0, 0, 1);
      return null;
    });
    expect(requests, hasLength(4));
    expect(fajrOf(result), "4:02 AM");
    expect((await SharedPreferences.getInstance()).getString("prayerTimeStamp"), "2026-06-03");
  });

  test("of an earlier calculation method don't replace those of the new one", () async {
    Completer<void> slowAnswer = Completer<void>();
    SharedPreferences prefs = await SharedPreferences.getInstance();
    await withServer(() async {
      Future<Map<String, dynamic>> slowResult = fetch();
      await pumpEventQueue();
      await prefs.setString("calculationMethod", "hanbali");
      expect(fajrOf(await fetch()), "5:00 AM");

      slowAnswer.complete();
      expect(fajrOf(await slowResult), "5:00 AM");
    }, answer: (url) async {
      if (!isHanbali(url)) {
        await slowAnswer.future;
      }
      return null;
    });
    expect(prefs.getString("prayerCalculationMethodStamp"), "hanbali");
    expect(prefs.getStringList("prayerTimes")!.first, contains("5:00 AM"));
  });

  test("are not saved if a request fails or the answer is not usable", () async {
    for (http.Response response in [
      http.Response(jsonEncode(day("4:01 AM")), 500),
      http.Response("[]", 200),
      http.Response('{"error": "unavailable"}', 200),
      http.Response('[{"id": "fajr"}]', 200),
    ]) {
      Map<String, dynamic> result =
          await withServer(fetch, answer: (url) => isNextDay(url) ? response : null);
      expect((fajrOf(result), result["timeStampDiff"]), ("No Internet", -1), reason: response.body);
      SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys().where((key) => key.startsWith("prayer")), isEmpty);
    }
  });

  test("offline are those saved for the day, with the day they are for", () async {
    // Saved on, times for today and tomorrow, days since the update, their day
    for ((String, String, String, int, int) step in const [
      ("2026-06-02", "4:00 AM", "4:01 AM", 0, 2),
      ("2026-06-01", "4:01 AM", "4:01 AM", 1, 2),
      ("2026-05-30", "4:01 AM", "4:01 AM", 3, 0),
    ]) {
      SharedPreferences.setMockInitialValues({
        "prayerTimeStamp": step.$1,
        "prayerTimes": saved("4:00 AM"),
        "prayerTimesNextDay": saved("4:01 AM"),
      });
      requests.clear();
      Map<String, dynamic> result = await withServer(fetch, answer: (url) => throw http.ClientException("offline"));
      expect((fajrOf(result), fajrOf(result, "dataForNextDay")), (step.$2, step.$3), reason: step.$1);
      expect((result["timeStampDiff"], result["day"]), (step.$4, DateTime(2026, 6, step.$5)), reason: step.$1);
      expect(TimesWarning.check(result, now)?.day, step.$5 == 2 ? null : DateTime(2026, 6, step.$5), reason: step.$1);
      expect(requests, hasLength(step.$4 == 0 ? 0 : 1));
    }
  });

  test("offline of another calculation method say so", () async {
    SharedPreferences.setMockInitialValues({
      "prayerTimeStamp": "2026-06-02",
      "prayerTimes": saved("4:00 AM"),
      "prayerTimesNextDay": saved("4:01 AM"),
      "calculationMethod": "hanbali",
    });
    Map<String, dynamic> result = await withServer(fetch, answer: (url) => throw http.ClientException("offline"));
    expect(TimesWarning.check(result, now)!.isOtherMethod, isTrue);
    result = await withServer(fetch);
    expect((fajrOf(result), TimesWarning.check(result, now)), ("5:00 AM", null));
  });

  test("saved without a date or unreadable are requested again", () async {
    for (Map<String, Object> values in [
      {"prayerTimes": saved("3:00 AM"), "prayerTimesNextDay": saved("3:00 AM")},
      {"prayerTimes": ["{"], "prayerTimesNextDay": ["{"], "prayerTimeStamp": "2026-06-02"},
    ]) {
      SharedPreferences.setMockInitialValues(values);
      expect(fajrOf(await withServer(fetch)), "4:00 AM");
    }
  });

  test("are updated when the calculation method changes in the settings", () async {
    SharedPreferences.setMockInitialValues({
      for (MapEntry<String, dynamic> entry in Config.defaultSettings.entries)
        if (entry.key != "calculationMethod") entry.key: entry.value as Object,
    });
    await withServer(() async {
      SettingsController controller = SettingsController(onSettingsChanged: (_) {});
      await controller.init();
      await controller.updateValue("calculationMethod", "hanafi");
      await pumpEventQueue();
      expect(requests, isEmpty);

      await controller.updateValue("calculationMethod", "hanbali");
      await pumpEventQueue();
    });
    expect(requests, hasLength(2));
    expect(requests.every(isHanbali), isTrue);
    SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getString("prayerCalculationMethodStamp"), "hanbali");
  });
}
