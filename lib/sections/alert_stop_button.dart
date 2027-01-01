import "dart:async";

import "package:flutter/material.dart";

import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:kelowna_islamic_center/services/athan_alarm_service.dart";

// Shows a stop button on top of every page while an athan, a reminder or a preview of them plays.
// The notification has one too, but Do Not Disturb can hide that.
class AlertStopButton extends StatefulWidget {
  final Widget child;

  const AlertStopButton({super.key, required this.child});

  @override
  State<AlertStopButton> createState() => _AlertStopButtonState();
}

class _AlertStopButtonState extends State<AlertStopButton> {
  @override
  void initState() {
    super.initState();
    unawaited(AthanAlarmService.watchPlayback());
  }

  @override
  Widget build(BuildContext context) {
    return Stack(fit: StackFit.expand, children: [
      widget.child,
      ValueListenableBuilder<bool>(
        valueListenable: AthanAlarmService.isPlaying,
        builder: (context, isPlaying, _) => !isPlaying
            ? const SizedBox.shrink()
            : SafeArea(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    // Above the navigation bar
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 18),
                        textStyle: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                        elevation: 6,
                      ),
                      onPressed: AthanAlarmService.stopPlayback,
                      icon: const Icon(Icons.stop_circle_rounded, size: 28),
                      label: Text(AppLocalizations.of(context)!.stopSound),
                    ),
                  ),
                ),
              ),
      ),
    ]);
  }
}
