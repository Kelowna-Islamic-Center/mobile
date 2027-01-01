import "package:flutter/material.dart";
import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:kelowna_islamic_center/sections/intro/intro_page_layout.dart";

class CompletionScreenPage extends StatelessWidget {
  final Future<void> Function() onFinish;

  const CompletionScreenPage({super.key, required this.onFinish});

  @override
  Widget build(BuildContext context) {
    return IntroPageLayout(
      bottomPadding: 100,
      showAppName: false,
      isCentered: true,
      button: FilledButton(
        onPressed: onFinish,
        child: Text(AppLocalizations.of(context)!.finishSetup),
      ),
      children: [
        // Icon(Icons.check_circle_outline_rounded, size: 70,),
        const SizedBox(height: 25),
        Text(
          AppLocalizations.of(context)!.setupComplete,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 25),
        ),
        const SizedBox(height: 25),
      ],
    );
  }
}
