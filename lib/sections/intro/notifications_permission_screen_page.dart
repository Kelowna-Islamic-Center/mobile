import "dart:io";

import "package:flutter/material.dart";
import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:kelowna_islamic_center/sections/intro/intro_page_layout.dart";
import "package:permission_handler/permission_handler.dart";
import "package:shared_preferences/shared_preferences.dart";

class NotificationsPermissionScreenPage extends StatefulWidget {
  final Future<void> Function() onContinue;

  const NotificationsPermissionScreenPage({super.key, required this.onContinue});

  @override
  State<NotificationsPermissionScreenPage> createState() =>
      _NotificationsPermissionScreenPageState();
}

class _NotificationsPermissionScreenPageState
    extends State<NotificationsPermissionScreenPage> {
  bool _requestPermissions = true;
  bool _isSubmitting = false;

  Future<void> _handleContinue() async {
    setState(() {
      _isSubmitting = true;
    });

    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool("requestNotificationPermissionsOnboardingChoice", _requestPermissions);

    if (_requestPermissions) {
      await Permission.notification.request();

      if (Platform.isAndroid) {
        await Permission.scheduleExactAlarm.request();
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
          l10n.introNotificationsTitle,
          style: const TextStyle(
              fontWeight: FontWeight.bold, fontSize: 30),
        ),
        const SizedBox(height: 12),
        Text(
          l10n.introNotificationsDescription,
          style: const TextStyle(fontSize: 16),
        ),
        const SizedBox(height: 24),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.introNotificationsToggleLabel),
          subtitle: Text(l10n.introNotificationsToggleDescription),
          value: _requestPermissions,
          onChanged: (value) {
            setState(() {
              _requestPermissions = value;
            });
          },
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}
