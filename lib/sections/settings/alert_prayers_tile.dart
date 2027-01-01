import "package:flutter/material.dart";

import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:kelowna_islamic_center/services/prayer_alert_scheduler_service.dart";

// Settings row to turn an alert on or off for each prayer
class AlertPrayersTile extends StatelessWidget {
  // Setting that turns the whole alert on or off
  final String alertKey;
  final Map<String, dynamic> settings;
  final void Function(String key, bool value) onChanged;

  const AlertPrayersTile({super.key, required this.alertKey, required this.settings, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    AppLocalizations l10n = AppLocalizations.of(context)!;
    bool enabled = settings[alertKey] ?? false;

    return ListTile(
      enabled: enabled,
      leading: const SizedBox(),
      title: Text(l10n.alertPrayers),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Wrap(spacing: 8, children: [
          for (String prayerId in PrayerAlertSchedulerService.prayerIdsOf(alertKey))
            _buildChip(l10n, prayerId, enabled),
          if (alertKey == "preAthanReminderAlert") Text(l10n.jumuahReminderNote),
        ]),
      ),
    );
  }

  Widget _buildChip(AppLocalizations l10n, String prayerId, bool enabled) {
    String key = PrayerAlertSchedulerService.prayerAlertKey(alertKey, prayerId);

    return FilterChip(
      label: Text(PrayerAlertSchedulerService.localizedPrayerName(l10n, prayerId)),
      selected: settings[key] ?? true,
      onSelected: enabled ? (value) => onChanged(key, value) : null,
    );
  }
}
