import "package:disable_battery_optimization/disable_battery_optimization.dart";
import "package:flutter/material.dart";
import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:kelowna_islamic_center/sections/intro/intro_page_layout.dart";
import "package:shared_preferences/shared_preferences.dart";

class BatteryOptimizationScreenPage extends StatefulWidget {
  final Future<void> Function() onContinue;

  const BatteryOptimizationScreenPage({super.key, required this.onContinue});

  @override
  State<BatteryOptimizationScreenPage> createState() =>
      _BatteryOptimizationScreenPageState();
}

class _BatteryOptimizationScreenPageState
    extends State<BatteryOptimizationScreenPage> {
  bool _disableOptimization = true;
  bool _isSubmitting = false;

  Future<void> _handleContinue() async {
    setState(() {
      _isSubmitting = true;
    });

    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool("disableBatteryOptimizationOnboardingChoice", _disableOptimization);

    if (_disableOptimization) {
      bool? isAutoStartEnabled =
          await DisableBatteryOptimization.isAutoStartEnabled;
      if (isAutoStartEnabled == true) {
        await DisableBatteryOptimization.showDisableBatteryOptimizationSettings();
      }

      bool? isManBatteryOptimizationDisabled =
          await DisableBatteryOptimization.isManufacturerBatteryOptimizationDisabled;
      if (isManBatteryOptimizationDisabled == true && mounted) {
        AppLocalizations l10n = AppLocalizations.of(context)!;
        await DisableBatteryOptimization
            .showDisableManufacturerBatteryOptimizationSettings(
          l10n.introBatteryOptimizationPromptTitle,
          l10n.introBatteryOptimizationPromptBody,
        );
      }
    }

    if (!mounted) {
      return;
    }

    setState(() {
      _isSubmitting = false;
    });
    await widget.onContinue();
  }

  @override
  Widget build(BuildContext context) {
    AppLocalizations l10n = AppLocalizations.of(context)!;

    return IntroPageLayout(
      button: FilledButton(
        onPressed: _isSubmitting ? null : _handleContinue,
        child: Text(l10n.continueSetup),
      ),
      children: [
        const SizedBox(height: 30),
        Text(
          l10n.introBatteryOptimizationTitle,
          style: const TextStyle(
              fontWeight: FontWeight.bold, fontSize: 30),
        ),
        const SizedBox(height: 12),
        Text(
          l10n.introBatteryOptimizationDescription,
          style: const TextStyle(fontSize: 16),
        ),
        const SizedBox(height: 24),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.introBatteryOptimizationToggleLabel),
          subtitle: Text(l10n.introBatteryOptimizationToggleDescription),
          value: _disableOptimization,
          onChanged: (value) {
            setState(() {
              _disableOptimization = value;
            });
          },
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}
