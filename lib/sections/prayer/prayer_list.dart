import "dart:async";
import "package:flutter/material.dart";
import "package:intl/intl.dart";
import "package:skeletonizer/skeletonizer.dart";

import "package:kelowna_islamic_center/sections/prayer/prayer_alert_icons.dart";
import "package:kelowna_islamic_center/sections/prayer/prayer_controller.dart";
import "package:kelowna_islamic_center/services/kelowna_timezone.dart";
import "package:kelowna_islamic_center/structs/prayer_item.dart";
import "package:kelowna_islamic_center/theme/theme.dart";
import "package:kelowna_islamic_center/l10n/app_localizations.dart";

class PrayerList extends StatefulWidget {
  final bool isAthanTimesActive;
  final bool isTodayActive;

  // Replaced in tests
  final DateTime Function() now;
  final Future<Map<String, dynamic>> Function() fetchPrayerTimes;

  const PrayerList({
    super.key,
    required this.isAthanTimesActive,
    required this.isTodayActive,
    this.now = KelownaTimezone.now,
    this.fetchPrayerTimes = PrayerController.fetchPrayerTimes,
  });

  @override
  State<PrayerList> createState() => _PrayerListState();
}

class _PrayerListState extends State<PrayerList> with WidgetsBindingObserver {

  Timer? timer;
  late Future<Map<String, dynamic>> fetchedData;

  late DateTime _lastRequest;
  int _requestCount = 0;
  bool _isRetryNeeded = true; // Until the latest request returns the times of the current day

  final skeletonData = [
    PrayerItem(id: "loading", startTime: "00:00 AM", iqamahTime: "00:00 AM", name: "Prayer - \u0635\u0644\u0627\u062D "),
    PrayerItem(id: "loading", startTime: "00:00 AM", iqamahTime: "00:00 AM", name: "Prayer - \u0635\u0644\u0627\u062D "),
    PrayerItem(id: "loading", startTime: "00:00 AM", iqamahTime: "00:00 AM", name: "Prayer - \u0635\u0644\u0627\u062D "),
    PrayerItem(id: "loading", startTime: "00:00 AM", iqamahTime: "00:00 AM", name: "Prayer - \u0635\u0644\u0627\u062D "),
    PrayerItem(id: "loading", startTime: "00:00 AM", iqamahTime: "00:00 AM", name: "Prayer - \u0635\u0644\u0627\u062D "),
    PrayerItem(id: "loading", startTime: "00:00 AM", iqamahTime: "00:00 AM", name: "Prayer - \u0635\u0644\u0627\u062D "),
    PrayerItem(id: "loading", startTime: "00:00 AM", iqamahTime: "00:00 AM", name: "Prayer - \u0635\u0644\u0627\u062D ")
  ];

  Map<String, dynamic> _highlightedIndexes = {
    "iqamah": "...",
    "start": "..."
  }; // Selected prayerItem indexes that will be highlighted

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    fetchedData = _requestPrayerTimes(); // Set to latest Prayer Times
    updateHighlightedPrayer();
    timer = Timer.periodic(const Duration(seconds: 20), (Timer t) {
      updateHighlightedPrayer();
      _refreshPrayerTimes();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // The day may have changed in the background, and the connection may be back
      updateHighlightedPrayer();
      _refreshPrayerTimes(retryInterval: const Duration(minutes: 1));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer!.cancel();
    super.dispose();
  }

  Future<Map<String, dynamic>> _requestPrayerTimes() async {
    int request = ++_requestCount;
    _lastRequest = widget.now();
    _isRetryNeeded = true;

    Map<String, dynamic> result = await widget.fetchPrayerTimes();
    if (request == _requestCount) {
      _isRetryNeeded = result["timeStampDiff"] != 0;
    }
    return result;
  }

  // Loads the times again on a new day, or every now and then while they are missing or outdated.
  // The app can stay open for weeks, e.g. behind the wall clock.
  Future<void> _refreshPrayerTimes({Duration retryInterval = const Duration(minutes: 15)}) async {
    DateTime now = widget.now();
    // The times are cached for the whole day, so the server gets a minute to reach the new day as well
    if (now.hour == 0 && now.minute == 0) {
      return;
    }

    bool isNewDay = !DateUtils.isSameDay(now, _lastRequest);
    if (!isNewDay && !(_isRetryNeeded && now.difference(_lastRequest).abs() >= retryInterval)) {
      return;
    }

    try {
      Future<Map<String, dynamic>> request = _requestPrayerTimes();
      int requestNumber = _requestCount;
      Map<String, dynamic> result = await request;

      // The old list stays until here. Only the latest request counts, an older one may have the times of an earlier day.
      if (mounted && requestNumber == _requestCount) {
        fetchedData = Future.value(result);
        updateHighlightedPrayer();
      }
    } catch (error) {
      debugPrint("Refreshing the prayer list failed: $error");
    }
  }

  // Clock and highlight checker update
  void updateHighlightedPrayer() {
    setState(() {
      fetchedData.then((value) {
        _highlightedIndexes = PrayerController.getActivePrayer(value["data"]);
      }).catchError((Object error) {
        debugPrint("Highlighting the next prayer failed: $error");
      });
    });
  }

  bool isItemActive(int index) {
    return ((_highlightedIndexes["start"] == index && widget.isAthanTimesActive) ||
    (_highlightedIndexes["iqamah"] == index && !widget.isAthanTimesActive)) &&
    widget.isTodayActive;
  }

  @override
  Widget build(BuildContext context) => 
    SingleChildScrollView(
      child:
        // Prayer Items List
        FutureBuilder<Map<String, dynamic>>(
            future: fetchedData,
            builder: (context, snapshot) {
              // Set to either today or tomorrow's time based on user selection
              dynamic data = snapshot.hasData ?
              widget.isTodayActive
                  ? snapshot.data!["data"]
                  : snapshot.data!["dataForNextDay"]
              : skeletonData;

              return Padding(
                padding: const EdgeInsets.fromLTRB(0, 20, 0, 0),
                child: Column(children: [
                /* Offline message if offline */
                if (snapshot.hasData)
                  if (snapshot.data!["daysOld"] > 0)
                    Container(
                        margin:
                            const EdgeInsets.fromLTRB(15, 17, 15, 17),
                        child: SizedBox(
                        width: double.infinity,
                        child: Container(
                            padding: const EdgeInsets.fromLTRB(
                                15, 17, 15, 17),
                            decoration: BoxDecoration(
                                borderRadius:
                                    BorderRadius.circular(10),
                                color: Colors.yellow[800],
                                boxShadow: [
                                  BoxShadow(
                                      color: Colors.black
                                          .withAlpha((0.2 * 255).round()),
                                      spreadRadius: 1,
                                      blurRadius: 4,
                                      offset: const Offset(0, 2))
                                ]),
                            child: Row(children: [
                              const Icon(Icons.wifi_off_rounded,
                                  color: Colors.white, size: 35),
                              const SizedBox(width: 10),
                              Flexible(
                                  child: Text(
                                      AppLocalizations.of(context)!.timesOutdatedWarning(
                                        NumberFormat("###", 
                                          (AppLocalizations.of(context)!.localeName == "ar") ? "ar_EG" : AppLocalizations.of(context)!.localeName
                                        ).format(snapshot.data!["daysOld"])
                                      ),
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight:
                                              FontWeight.bold,
                                          fontSize: 13)))
                            ])),
                      )),


                /* Prayer Times List */
                Skeletonizer(
                  enabled: !snapshot.hasData,
                  child: ListView.builder(
                      scrollDirection: Axis.vertical,
                      physics: const NeverScrollableScrollPhysics(),
                      shrinkWrap: true,
                      itemCount: data.length,
                      itemBuilder: (context, index) {
                        // Set either athan or iqamah time based on user selection
                        String selectedTime = (widget.isAthanTimesActive)
                            ? data[index].startTime
                            : data[index].iqamahTime;

                        return LayoutBuilder(builder: (context, constraints) {
                        // Too narrow for the name, the time and the icons on one line, more so with large text
                        bool hasIconsBelow = widget.isAthanTimesActive &&
                            constraints.maxWidth < 52 + MediaQuery.textScalerOf(context).scale(20) * 13.5;
                        Widget icons = PrayerAlertIcons(
                            prayerId: data[index].id.toLowerCase(),
                            color: isItemActive(index) ? Colors.white : null);

                        return ListTile(
                            minVerticalPadding: 4,
                            title: Container(
                                // The icons are higher than the text, so less padding gives the same row height
                                padding: widget.isAthanTimesActive && !hasIconsBelow
                                    ? const EdgeInsetsDirectional.fromSTEB(16, 4, 4, 4)
                                    : const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  gradient: isItemActive(index)
                                      ? AppTheme.gradient
                                      : null,
                                  boxShadow: isItemActive(index)
                                      ? [
                                          BoxShadow(
                                              color: Colors.black45
                                                  .withAlpha((0.4 * 255).round()),
                                              spreadRadius: 0,
                                              blurRadius: 3,
                                              offset:
                                                  const Offset(0, 1)),
                                        ]
                                      : null,
                                  image: isItemActive(index)
                                      ? const DecorationImage(
                                          image: AssetImage(
                                              "assets/images/pattern_bitmap.png"),
                                          repeat: ImageRepeat.repeat)
                                      : null,
                                  borderRadius:
                                      BorderRadius.circular(10),
                                ),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Flexible(
                                        child: Text(data[index].name ?? data[index].id,
                                            style: TextStyle(
                                                fontSize: 20,
                                                color: isItemActive(index)
                                                    ? Colors.white
                                                    : null))),
                                    const SizedBox(width: 8),
                                    Text(selectedTime,
                                        style: TextStyle(
                                            fontSize: 20,
                                            color: isItemActive(index)
                                                ? Colors.white
                                                : null)),
                                    if (widget.isAthanTimesActive && !hasIconsBelow) icons,
                                  ],
                                ),
                                if (hasIconsBelow) icons,
                                ])));
                        });
                      } // Load as many prayer widgets as required
                      )
                )
              ]));
            })
      
    );
}
