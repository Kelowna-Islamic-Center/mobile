import "dart:async";

import "package:flutter/material.dart";
import "package:flutter_test/flutter_test.dart";
import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:kelowna_islamic_center/sections/prayer/prayer_list.dart";
import "package:kelowna_islamic_center/structs/prayer_item.dart";
import "package:skeletonizer/skeletonizer.dart";

void main() {
  late DateTime now;
  // One for each request, completed by the test
  late List<Completer<Map<String, dynamic>>> requests;

  setUp(() => requests = []);

  // The times that the list reported last
  Map<String, dynamic>? loaded;

  Map<String, dynamic> times(String time, {int timeStampDiff = 0}) {
    List<PrayerItem> items = [PrayerItem(id: "fajr", name: "Fajr", startTime: time, iqamahTime: time)];
    return {"timeStampDiff": timeStampDiff, "data": items, "dataForNextDay": items};
  }

  Future<void> pumpList(WidgetTester tester) => tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: PrayerList(
            isAthanTimesActive: true,
            isTodayActive: true,
            onLoaded: (result) => loaded = result,
            now: () => now,
            fetchPrayerTimes: () {
              requests.add(Completer<Map<String, dynamic>>());
              return requests.last.future;
            },
          ),
        ),
      ));

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump();
    await tester.pump();
  }

  Future<void> tickAt(WidgetTester tester, DateTime time) async {
    now = time;
    await tester.pump(const Duration(seconds: 20));
    await settle(tester);
  }

  void expectShown(String time) {
    expect(find.text(time), findsOneWidget);
    expect(find.byWidgetPredicate((widget) => widget is Skeletonizer && !widget.enabled), findsOneWidget);
  }

  testWidgets("loads the times of a new day and keeps the old ones until then", (tester) async {
    now = DateTime(2026, 6, 1, 12);
    await pumpList(tester);
    requests[0].complete(times("4:00 AM"));
    await settle(tester);
    expectShown("4:00 AM");

    // Not again on the same day, nor in the first minute of the next one
    await tickAt(tester, DateTime(2026, 6, 1, 23, 59));
    await tickAt(tester, DateTime(2026, 6, 2, 0, 0, 40));
    expect(requests, hasLength(1));

    await tickAt(tester, DateTime(2026, 6, 2, 0, 1));
    expect(requests, hasLength(2));
    expectShown("4:00 AM");
    requests[1].complete(times("4:01 AM"));
    await settle(tester);
    expectShown("4:01 AM");

    await tickAt(tester, DateTime(2026, 6, 2, 12));
    expect(requests, hasLength(2));
  });

  testWidgets("tries again every 15 minutes while the times are outdated", (tester) async {
    now = DateTime(2026, 6, 1, 12);
    await pumpList(tester);
    requests[0].complete(times("4:00 AM"));
    await settle(tester);

    await tickAt(tester, DateTime(2026, 6, 2, 0, 1));
    requests[1].complete(times("4:00 AM", timeStampDiff: 1));
    await settle(tester);
    expectShown("4:00 AM");
    expect(loaded!["timeStampDiff"], 1);
    loaded = null;

    await tickAt(tester, DateTime(2026, 6, 2, 0, 15));
    expect(requests, hasLength(2));
    await tickAt(tester, DateTime(2026, 6, 2, 0, 16));
    expect(requests, hasLength(3));

    // An error keeps the list and counts as a failed try
    requests[2].completeError(Exception("no connection"));
    await settle(tester);
    expectShown("4:00 AM");
    // Reported again, as they may be outdated by now
    expect(loaded!["timeStampDiff"], 1);
    await tickAt(tester, DateTime(2026, 6, 2, 0, 31));
    requests[3].complete(times("4:01 AM"));
    await settle(tester);
    expectShown("4:01 AM");
    expect(loaded!["timeStampDiff"], 0);
  });

  testWidgets("recovers when the very first request fails", (tester) async {
    now = DateTime(2026, 6, 1, 12);
    await pumpList(tester);
    requests[0].completeError(Exception("no connection"));
    await settle(tester);
    expect(loaded, isNull);
    await tickAt(tester, DateTime(2026, 6, 1, 12, 15));
    requests[1].complete(times("4:00 AM"));
    await settle(tester);
    expectShown("4:00 AM");
  });

  testWidgets("ignores the answer of an older request", (tester) async {
    now = DateTime(2026, 6, 1, 12);
    await pumpList(tester);
    await tickAt(tester, DateTime(2026, 6, 2, 0, 1));
    await tickAt(tester, DateTime(2026, 6, 3, 0, 1));
    expect(requests, hasLength(3));

    requests[2].complete(times("4:02 AM"));
    await settle(tester);
    requests[1].complete(times("4:01 AM", timeStampDiff: 1));
    requests[0].complete(times("4:00 AM", timeStampDiff: 2));
    await settle(tester);
    expectShown("4:02 AM");

    // Neither did they ask for a retry
    await tickAt(tester, DateTime(2026, 6, 3, 1));
    expect(requests, hasLength(3));
  });

  testWidgets("checks at once when the app resumes, and does nothing after it's closed", (tester) async {
    now = DateTime(2026, 6, 1, 12);
    await pumpList(tester);
    requests[0].complete(times("4:00 AM"));
    await settle(tester);

    void resume() {
      for (AppLifecycleState state in const [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
    }

    now = DateTime(2026, 6, 2, 9);
    resume();
    expect(requests, hasLength(2));

    await tester.pumpWidget(const SizedBox());
    requests[1].complete(times("4:01 AM"));
    now = DateTime(2026, 6, 3, 9);
    resume();
    await tester.pump(const Duration(minutes: 1));
    expect(requests, hasLength(2));
    expect(tester.takeException(), isNull);
  });
}
