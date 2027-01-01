import "package:flutter/material.dart";
import "package:firebase_core/firebase_core.dart";
import "package:kelowna_islamic_center/firebase_options.dart";
import "package:kelowna_islamic_center/locales/locale_provider.dart";
import "package:kelowna_islamic_center/sections/intro/intro_view.dart";
import "package:kelowna_islamic_center/services/prayer_alert_scheduler_service.dart";
import "package:provider/provider.dart";
import "package:shared_preferences/shared_preferences.dart";
import "package:workmanager/workmanager.dart";

import "package:kelowna_islamic_center/sections/alert_stop_button.dart";
import "package:kelowna_islamic_center/sections/wall_clock/night_dimming.dart";
import "package:kelowna_islamic_center/sections/home_screen_view.dart";
import "package:kelowna_islamic_center/theme/theme.dart";
import "package:kelowna_islamic_center/services/cloud_messaging_service.dart";
import "package:kelowna_islamic_center/services/api_fetch_service.dart";
import "package:kelowna_islamic_center/theme/theme_mode_provider.dart";

import "package:kelowna_islamic_center/l10n/app_localizations.dart";


// WorkManager callbackDispatcher for handling background services
// The annotation keeps release builds from removing it, since only native code calls it.
@pragma("vm:entry-point")
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    switch (task) {
      case PrayerAlertSchedulerService.taskUniqueName:
        await PrayerAlertSchedulerService.reconcileSchedules();
      case ApiFetchService.taskUniqueName:
        await ApiFetchService.updateSharedPreferencesTimes();
        // Already done if the fetch succeeded, otherwise the cached times may have to be used for a new day.
        await PrayerAlertSchedulerService.reconcileSchedules();
    }

    return Future.value(true);
  });
}


// Runs a part of the startup that the app can open without. A failure is logged instead of preventing runApp.
Future<void> _runStartupStep(String name, Future<void> Function() step) async {
  try {
    await step();
  } catch (error, stackTrace) {
    debugPrint("Startup step \"$name\" failed: $error\n$stackTrace");
  }
}


Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  SharedPreferences prefs = await SharedPreferences.getInstance();

  // Firebase services
  await CloudMessagingService.init();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Check if user has skipped the intro
  bool isIntroComplete = prefs.getBool("isIntroV2Complete") ?? false;

  // Must stay above the services, they fill the preferences with the prayer times that the alerts need
  if (!isIntroComplete) {
    await prefs.clear();
  }

  // Initialize app services
  await _runStartupStep("Workmanager", () => Workmanager().initialize(callbackDispatcher));
  await _runStartupStep("prayer times task", ApiFetchService.initBackgroundService);
  await _runStartupStep("prayer alerts task", PrayerAlertSchedulerService.initBackgroundService);
  await _runStartupStep("prayer times", ApiFetchService.updateSharedPreferencesTimes);
  await _runStartupStep("prayer alerts", () => PrayerAlertSchedulerService.reconcileSchedules(force: true));

  runApp(MultiProvider(
    providers: [
      ChangeNotifierProvider(
        create: (context) => ThemeModeProvider(prefs: prefs),
      ),
      ChangeNotifierProvider(
        create: (context) => LocaleProvider(prefs: prefs),
      ),
    ],
    child: App(isIntroComplete: isIntroComplete),
  ));
}


class App extends StatefulWidget {

  final bool isIntroComplete; 
  
  const App({super.key, required this.isIntroComplete});

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      PrayerAlertSchedulerService.reconcileSchedules();
    }
  }

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    
    return MaterialApp(
      // Localization
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: Provider.of<LocaleProvider>(context).locale,
      // Theming
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: Provider.of<ThemeModeProvider>(context).themeMode,

      builder: (context, child) => AlertStopButton(child: DimmingLayer(child: child!)),
      home: widget.isIntroComplete ? const HomeScreenView() : const IntroView(),
    );
  }
}