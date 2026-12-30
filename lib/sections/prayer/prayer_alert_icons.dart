import "dart:async";

import "package:flutter/foundation.dart";
import "package:flutter/material.dart";
import "package:permission_handler/permission_handler.dart";
import "package:shared_preferences/shared_preferences.dart";

import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:kelowna_islamic_center/sections/settings/settings_controller.dart";
import "package:kelowna_islamic_center/services/prayer_alert_scheduler_service.dart";

// Icons beside a prayer time that turn its athan and its reminder on or off. They change the same preferences as the settings page.
class PrayerAlertIcons extends StatefulWidget {
  final String prayerId;
  final Color? color;
  final double iconSize;
  // Of the row. The icons can be tapped over the full height.
  final double height;
  // Replaces the message at the bottom of the page after a change
  final VoidCallback? onChanged;

  const PrayerAlertIcons({
    super.key,
    required this.prayerId,
    this.color,
    this.iconSize = 24,
    this.height = 48,
    this.onChanged,
  });

  double get _iconWidth => iconSize + 20;

  @override
  State<PrayerAlertIcons> createState() => _PrayerAlertIconsState();
}

class _PrayerAlertIconsState extends State<PrayerAlertIcons> {
  SharedPreferences? prefs;

  // Reminders are not available on iOS yet
  bool get hasReminder => defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    unawaited(_loadPreferences());
  }

  Future<void> _loadPreferences() async {
    try {
      SharedPreferences loaded = await SharedPreferences.getInstance();
      if (mounted) {
        setState(() => prefs = loaded);
      }
    } catch (error) {
      debugPrint("Loading the prayer alert icons failed: $error");
    }
  }

  Future<void> _toggle(String alertKey, bool value) async {
    bool applied = await SettingsController.setPrayerAlert(alertKey, widget.prayerId, value);
    if (!mounted) {
      return;
    }
    setState(() {});

    if (widget.onChanged != null) {
      widget.onChanged!();
      return;
    }

    AppLocalizations l10n = AppLocalizations.of(context)!;
    String prayer = PrayerAlertSchedulerService.localizedPrayerName(l10n, widget.prayerId);
    String message = switch ((alertKey, value)) {
      ("athanTimeAlert", true) => l10n.prayerAthanOn(prayer),
      ("athanTimeAlert", false) => l10n.prayerAthanOff(prayer),
      (_, true) => l10n.prayerReminderOn(prayer),
      (_, false) => l10n.prayerReminderOff(prayer),
    };

    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(applied
          ? SnackBar(content: Text(message), duration: const Duration(seconds: 2))
          : SnackBar(
              content: Text(l10n.exactAlarmPermissionRequired),
              action: SnackBarAction(label: l10n.openSettings, onPressed: openAppSettings),
            ));
  }

  Widget _buildIcon(SharedPreferences prefs, {
    required String alertKey,
    required IconData iconOn,
    required IconData iconOff,
    required String label,
  }) {
    bool isOn = PrayerAlertSchedulerService.isPrayerAlertOn(prefs, alertKey, widget.prayerId);
    Color color = widget.color ?? Theme.of(context).colorScheme.onSurface;

    return Semantics(
      toggled: isOn,
      child: IconButton(
        tooltip: label,
        // Without this it takes a width of 48, too much for two of them on a narrow phone
        style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
        padding: EdgeInsets.zero,
        constraints: BoxConstraints.tightFor(width: widget._iconWidth, height: widget.height),
        icon: Icon(isOn ? iconOn : iconOff, size: widget.iconSize, color: color.withValues(alpha: isOn ? 1 : 0.5)),
        onPressed: () => _toggle(alertKey, !isOn),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    AppLocalizations l10n = AppLocalizations.of(context)!;
    SharedPreferences? prefs = this.prefs;
    bool hasAthan = PrayerAlertSchedulerService.athanPrayerIds.contains(widget.prayerId);
    // Jumuah has only a reminder
    bool hasReminder = this.hasReminder && PrayerAlertSchedulerService.reminderPrayerIds.contains(widget.prayerId);

    // The other rows keep the space free, so that all times line up
    return SizedBox(
      width: widget._iconWidth * (this.hasReminder ? 2 : 1),
      height: widget.height,
      child: prefs == null ? null : Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        if (hasAthan)
          _buildIcon(prefs,
              alertKey: "athanTimeAlert",
              iconOn: Icons.volume_up_rounded,
              iconOff: Icons.volume_off_rounded,
              label: l10n.athan),
        if (hasReminder)
          _buildIcon(prefs,
              alertKey: "preAthanReminderAlert",
              iconOn: Icons.notifications_active_rounded,
              iconOff: Icons.notifications_off_outlined,
              label: l10n.preAthanReminder),
      ]),
    );
  }
}
