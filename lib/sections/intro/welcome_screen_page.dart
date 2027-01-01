import "package:flutter/material.dart";
import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:kelowna_islamic_center/sections/intro/intro_page_layout.dart";

class WelcomeScreenPage extends StatelessWidget {
  final Future<void> Function() onContinue;

  const WelcomeScreenPage({super.key, required this.onContinue});

  @override
  Widget build(BuildContext context) {
    return IntroPageLayout(
      bottomPadding: 140,
      button: FilledButton(
        onPressed: onContinue,
        child: Text(AppLocalizations.of(context)!.continueSetup),
      ),
      children: [
        const SizedBox(height: 25),
        Text(
          AppLocalizations.of(context)!.beginSetup,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 45),
        ),
        const SizedBox(height: 25),
      ],
    );
  }
}
