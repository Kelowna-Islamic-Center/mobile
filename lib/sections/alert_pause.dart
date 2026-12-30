import "dart:async";

import "package:flutter/material.dart";
import "package:intl/intl.dart" show DateFormat;

import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:kelowna_islamic_center/services/alert_pause_service.dart";
import "package:kelowna_islamic_center/services/prayer_alert_scheduler_service.dart";

// Builds with the end of the pause, and again with null as soon as it is over
class _PauseBuilder extends StatefulWidget {
  final Widget Function(BuildContext context, DateTime? end) builder;

  const _PauseBuilder({required this.builder});

  @override
  State<_PauseBuilder> createState() => _PauseBuilderState();
}

class _PauseBuilderState extends State<_PauseBuilder> {
  DateTime? _end;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    AlertPauseService.pausedUntil.addListener(_update);
    _update();
    unawaited(AlertPauseService.load());
  }

  @override
  void dispose() {
    AlertPauseService.pausedUntil.removeListener(_update);
    _timer?.cancel();
    super.dispose();
  }

  void _update() {
    _timer?.cancel();
    DateTime now = PrayerAlertSchedulerService.currentTime();
    DateTime? end = AlertPauseService.pausedUntil.value;
    if (end != null && !end.isAfter(now)) {
      end = null;
    }

    if (end != null) {
      // Looks again every few seconds, because a timer stands still while the device sleeps, and the clock can be changed
      Duration remaining = end.difference(now);
      Duration interval = const Duration(seconds: 10);
      _timer = Timer(remaining < interval ? remaining : interval, _update);
    }
    if (end != _end) {
      setState(() => _end = end);
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _end);
}

String _describePause(AppLocalizations l10n, DateTime end, {DateFormat? timeFormat, bool useNativeDigits = true}) {
  DateTime now = PrayerAlertSchedulerService.currentTime();
  String format(DateFormat format) =>
      useNativeDigits ? format.format(end) : (format..useNativeDigits = false).format(end);
  String time = format(timeFormat ?? DateFormat.jm(l10n.localeName));

  if (end.hour == 0 && end.minute == 0 && end.difference(now) <= const Duration(days: 1)) {
    return l10n.alertsPausedUntilMidnight;
  }
  return end.day == now.day && end.month == now.month
      ? l10n.alertsPausedUntil(time)
      : l10n.alertsPausedUntilDay(format(DateFormat.MMMEd(l10n.localeName)), time);
}

// Says on the main screen that the alerts are paused. Takes no space otherwise.
class AlertPauseNotice extends StatelessWidget {
  const AlertPauseNotice({super.key});

  @override
  Widget build(BuildContext context) => _PauseBuilder(builder: (context, end) {
        if (end == null) {
          return const SizedBox.shrink();
        }

        AppLocalizations l10n = AppLocalizations.of(context)!;
        return Card(
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            color: Theme.of(context).colorScheme.tertiaryContainer,
            child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 6),
                child: Row(children: [
                  const Icon(Icons.notifications_paused_rounded),
                  const SizedBox(width: 10),
                  Expanded(
                      child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          spacing: 16,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                        Text(_describePause(l10n, end), style: const TextStyle(fontWeight: FontWeight.bold)),
                        TextButton(
                            style: TextButton.styleFrom(padding: EdgeInsets.zero),
                            onPressed: AlertPauseService.resume,
                            child: Text(l10n.resumeAlerts)),
                      ])),
                ])));
      });
}

// The same below the clock on the wall. The clock gets smaller if there is no room for both.
class WallClockPauseNotice extends StatelessWidget {
  final double unit;
  final bool is24Hour;
  final Widget child;

  const WallClockPauseNotice({super.key, required this.unit, required this.is24Hour, required this.child});

  @override
  Widget build(BuildContext context) => Column(children: [
        Expanded(
            child: Padding(
                padding: EdgeInsets.symmetric(vertical: unit * 2.2),
                child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: child)))),
        _PauseBuilder(builder: (context, end) {
          if (end == null) {
            return const SizedBox.shrink();
          }

          AppLocalizations l10n = AppLocalizations.of(context)!;
          const Color color = Color(0xFFD9B26A);
          return Padding(
              padding: EdgeInsets.fromLTRB(unit * 2.2, 0, unit * 2.2, unit * 2.2),
              child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(mainAxisSize: MainAxisSize.min, spacing: unit * 0.8, children: [
                    Icon(Icons.notifications_paused_rounded, size: unit * 2.4, color: color),
                    Text(
                        _describePause(l10n, end,
                            timeFormat: is24Hour ? DateFormat.Hm(l10n.localeName) : null, useNativeDigits: false),
                        maxLines: 1,
                        style: TextStyle(fontSize: unit * 2, height: 1.2, color: color)),
                  ])));
        }),
      ]);
}

// How long to pause, and what is paused now
class AlertPauseChoices extends StatelessWidget {
  final VoidCallback? onChanged;

  const AlertPauseChoices({super.key, this.onChanged});

  void _change(Future<void> change) {
    unawaited(change);
    onChanged?.call();
  }

  @override
  Widget build(BuildContext context) => _PauseBuilder(builder: (context, end) {
        AppLocalizations l10n = AppLocalizations.of(context)!;

        return Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
          Text(l10n.pauseAlertsDescription),
          if (end != null) Text(_describePause(l10n, end), style: const TextStyle(fontWeight: FontWeight.bold)),
          Wrap(spacing: 8, children: [
            if (end != null)
              ActionChip(
                  avatar: const Icon(Icons.play_arrow_rounded),
                  label: Text(l10n.resumeAlerts),
                  onPressed: () => _change(AlertPauseService.resume())),
            for (AlertPause pause in AlertPause.values)
              ActionChip(
                  label: Text(switch (pause) {
                    AlertPause.oneHour => l10n.pauseOneHour,
                    AlertPause.untilTomorrow => l10n.pauseUntilTomorrow,
                    AlertPause.threeDays => l10n.pauseThreeDays,
                    AlertPause.oneWeek => l10n.pauseOneWeek,
                  }),
                  onPressed: () => _change(AlertPauseService.pause(pause))),
          ]),
        ]);
      });
}
