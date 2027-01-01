import "dart:async";
import "dart:io";

import "package:firebase_auth/firebase_auth.dart";
import "package:flutter/foundation.dart";
import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:intl/intl.dart";
import "package:permission_handler/permission_handler.dart";
import "package:url_launcher/url_launcher_string.dart";
import "package:provider/provider.dart";

import "package:kelowna_islamic_center/sections/alert_pause.dart";
import "package:kelowna_islamic_center/sections/prayer/iftar_countdown.dart";
import "package:kelowna_islamic_center/sections/settings/admin/admin_page.dart";
import "package:kelowna_islamic_center/sections/settings/admin/auth_guard.dart";
import "package:kelowna_islamic_center/theme/theme.dart";
import "package:kelowna_islamic_center/theme/theme_mode_provider.dart";
import "package:kelowna_islamic_center/locales/locale_provider.dart";
import "package:kelowna_islamic_center/sections/settings/alert_prayers_tile.dart";
import "package:kelowna_islamic_center/sections/settings/alert_sound_tile.dart";
import "package:kelowna_islamic_center/sections/settings/settings_controller.dart";
import "package:kelowna_islamic_center/sections/wall_clock/night_dimming.dart";
import "package:kelowna_islamic_center/sections/wall_clock/night_schedule.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_panel.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_settings.dart";
import "package:kelowna_islamic_center/config.dart";
import "package:kelowna_islamic_center/services/athan_alarm_service.dart";
import "package:kelowna_islamic_center/services/prayer_alert_scheduler_service.dart";
import "package:kelowna_islamic_center/services/screen_dimmer.dart";

import "package:kelowna_islamic_center/l10n/app_localizations.dart";

class SettingsView extends StatefulWidget {
  const SettingsView({super.key});

  @override
  State<SettingsView> createState() => _SettingsWidgetState();
}

class _SettingsWidgetState extends State<SettingsView> {
  
  // The sound file pick in progress, if any. Static because switching tabs recreates this page while a file is still copying.
  static ({CustomAudioSlot slot, Future<bool> result})? _activePick;

  late SettingsController controller;

  Map<String, dynamic> settings = Config.defaultSettings;
  final List<int> iqamahTimeValues = [5, 10, 15, 20, 30, 45];
  final List<int> reminderTimeValues = [5, 10, 15, 20, 30, 45, 60];
  bool isNotificationsDisabled = false;

  String _localizedAthanAudioName(AppLocalizations l10n, String audioResName) {
    switch (audioResName) {
      case "athan_default":
        return l10n.athanAudioDefault;
      case "athan_makkah":
        return l10n.athanAudioMakkah;
      case "athan_medina":
        return l10n.athanAudioMedina;
      case "athan_mishary":
        return l10n.athanAudioMishary;
      case "athan_hafiz_mustafa":
        return l10n.athanAudioHafizMustafa;
      case "athan_alsharqawe":
        return l10n.athanAudioAlSharqawe;
      case "athan_mansour":
        return l10n.athanAudioMansour;
      default:
        return l10n.athanAudioDefault;
    }
  }

  Map<int, String> _minutesOptions(AppLocalizations l10n, List<int> values) {
    String locale = l10n.localeName;
    NumberFormat format = NumberFormat("###", locale == "ar" ? "${locale}_EG" : locale);
    return {for (int value in values) value: l10n.minutes(format.format(value))};
  }

  // Name in the app's language only, English names are "Fajr - الفجر"
  static String _getShortPrayerName(AppLocalizations l10n, String prayerId) =>
      PrayerAlertSchedulerService.localizedPrayerName(l10n, prayerId).split(" - ").first;

  // Opens to show a row for each prayer. Says which ones have an own choice.
  Widget _buildPrayerRows(AppLocalizations l10n, {
    required String id,
    required Map<String, String> ownChoices,
    required List<Widget> children,
  }) => ExpansionTile(
      key: PageStorageKey<String>("settings_$id"),
      shape: const Border(),
      collapsedShape: const Border(),
      leading: const SizedBox(),
      title: Text(l10n.differentForEachPrayer),
      subtitle: Text(ownChoices.isEmpty
          ? l10n.sameForAll
          : ownChoices.entries.map((choice) => "${_getShortPrayerName(l10n, choice.key)}: ${choice.value}").join("\n")),
      children: children);

  Widget _buildReminderTimes(AppLocalizations l10n, {required bool enabled}) {
    Map<int, String> options = _minutesOptions(l10n, reminderTimeValues);
    int minutesOf(String prayerId) => settings[PrayerAlertSchedulerService.prayerAlertKey("preAthanReminderTime", prayerId)] ?? 0;
    const List<String> prayerIds = PrayerAlertSchedulerService.reminderPrayerIds;

    return _buildPrayerRows(l10n,
        id: "reminderTimes",
        ownChoices: {for (String prayerId in prayerIds) if (options[minutesOf(prayerId)] case String choice) prayerId: choice},
        children: [
          for (String prayerId in prayerIds)
            SettingsDropdownTile<int>(
              title: _getShortPrayerName(l10n, prayerId),
              enabled: enabled && (settings[PrayerAlertSchedulerService.prayerAlertKey("preAthanReminderAlert", prayerId)] ?? true),
              selected: options.containsKey(minutesOf(prayerId)) ? minutesOf(prayerId) : 0,
              options: {0: l10n.sameForAll, ...options},
              onChanged: (value) => controller.updateValue(
                  PrayerAlertSchedulerService.prayerAlertKey("preAthanReminderTime", prayerId), value),
            ),
        ]);
  }

  Widget _buildAthanSounds(AppLocalizations l10n, Map<String, String> builtInSounds) {
    List<CustomAudioSlot> slots = [
      for (CustomAudioSlot slot in CustomAudioSlot.values)
        if (slot.prayerId != null) slot,
    ];
    String valueOf(String key, CustomAudioSlot slot) => settings[PrayerAlertSchedulerService.prayerAlertKey(key, slot.prayerId!)] ?? "";
    String? ownSoundOf(CustomAudioSlot slot) => valueOf("athanAudio", slot) == AthanAlarmService.customAudio
        ? valueOf("athanCustomAudioName", slot)
        : builtInSounds[valueOf("athanAudio", slot)];

    return _buildPrayerRows(l10n,
        id: "athanSounds",
        ownChoices: {for (CustomAudioSlot slot in slots) if (ownSoundOf(slot) case String choice) slot.prayerId!: choice},
        children: [
          for (CustomAudioSlot slot in slots)
            AlertSoundTile(
              slot: slot,
              icon: const SizedBox(),
              title: _getShortPrayerName(l10n, slot.prayerId!),
              enabled: (settings["athanTimeAlert"] ?? false) &&
                  (settings[PrayerAlertSchedulerService.prayerAlertKey("athanTimeAlert", slot.prayerId!)] ?? true),
              builtInSounds: {"": l10n.sameForAll, ...builtInSounds},
              selectedSound: valueOf("athanAudio", slot),
              customFilePath: valueOf("athanCustomAudioPath", slot),
              customFileName: valueOf("athanCustomAudioName", slot),
              allowCustomFile: defaultTargetPlatform == TargetPlatform.android,
              pickingSlot: _activePick?.slot,
              onSoundSelected: (String value) {
                controller.updateValue(PrayerAlertSchedulerService.prayerAlertKey("athanAudio", slot.prayerId!), value);
              },
              onChooseFile: () => _pickSound(slot),
              onPreview: () => PrayerAlertSchedulerService.triggerAthanNotificationPreview(
                prayerId: slot.prayerId,
                title: l10n.athanReminder,
                body: l10n.athanReminderDescription,
              ),
            ),
        ]);
  }

  // Which of the phone's volumes an alert uses
  Widget _buildVolumeTile(AppLocalizations l10n, {required String settingKey, required bool enabled}) {
    String volume = settings[settingKey] ?? AthanAlarmService.alarmVolume;

    return SettingsDropdownTile<String>(
        icon: Icons.volume_up_rounded,
        title: l10n.alertVolume,
        subtitle: volume == AthanAlarmService.alarmVolume ? l10n.alarmVolumeDescription : l10n.notificationVolumeDescription,
        enabled: enabled,
        selected: volume,
        options: {
          AthanAlarmService.alarmVolume: l10n.alarmVolume,
          AthanAlarmService.notificationVolume: l10n.notificationVolume,
        },
        onChanged: (value) => controller.updateValue(settingKey, value));
  }

  @override
  void initState() {
    controller = SettingsController(onSettingsChanged: (newSettings) {
      // Can arrive after the page is closed, e.g. when a picked file finishes copying
      if (mounted) {
        setState(() => settings = Map.from(newSettings));
      }
    });

    controller.init();
    _verifyNotificationPermissionStatus();
    _followActivePick();
    super.initState();
  }

  void launchURL(String url) async {
    if (await canLaunchUrlString(url)) {
      await launchUrlString(url);
    }
  }

  Future<void> _verifyNotificationPermissionStatus() async {
    PermissionStatus status = await Permission.notification.status;
    if (!mounted) {
      return;
    }

    setState(() {
      isNotificationsDisabled = !status.isGranted;
    });
  }

  void _showExactAlarmDeniedMessage() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(AppLocalizations.of(context)!.exactAlarmPermissionRequired),
        action: SnackBarAction(
          label: AppLocalizations.of(context)!.openSettings,
          onPressed: () {
            openAppSettings();
          },
        ),
      ),
    );
  }

  Future<void> _pickSound(CustomAudioSlot slot) async {
    if (_activePick != null) {
      return;
    }

    Future<bool> result = controller.pickCustomSound(slot).whenComplete(() => _activePick = null);
    setState(() => _activePick = (slot: slot, result: result));
    await _followActivePick();
  }

  // Waits for the current pick, which may have been started before this page was reopened
  Future<void> _followActivePick() async {
    Future<bool>? result = _activePick?.result;
    if (result == null) {
      return;
    }

    try {
      bool picked = await result;
      if (picked && mounted) {
        // The new sound may have been saved by the controller of an earlier page
        await controller.init();
      }
    } on PlatformException catch (error) {
      if (mounted && error.code != "busy") {
        _showFileError(error.code);
      }
    } finally {
      if (mounted) {
        setState(() {});
      }
    }
  }

  Future<void> _pickWallClockPicture() async {
    try {
      await controller.pickWallClockPicture();
    } on PlatformException catch (error) {
      if (mounted && error.code != "busy") {
        _showFileError(error.code, isPicture: true);
      }
    }
  }

  void _showFileError(String code, {bool isPicture = false}) {
    AppLocalizations l10n = AppLocalizations.of(context)!;
    String message = switch (code) {
      "unsupported_file" => isPicture ? l10n.pictureUnsupported : l10n.soundFileUnsupported,
      "too_large" => l10n.soundFileTooLarge,
      _ => l10n.soundFileCopyFailed,
    };

    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    AppLocalizations l10n = AppLocalizations.of(context)!;
    bool reminderEnabled = settings["preAthanReminderAlert"] ?? false;
    int reminderMinutes = settings["preAthanReminderTime"] ?? 10;
    Map<String, String> athanSounds = {
      for (String audio in {AthanAlarmService.defaultAthanAudio, ...Config.androidAthanAudioOptions}) audio: _localizedAthanAudioName(l10n, audio),
    };

    return Scaffold(
          body: SingleChildScrollView(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
            
            // Top "Announcements" Title Header
            Container(
                width: double.infinity,
                margin: const EdgeInsets.all(0),
                padding: const EdgeInsets.fromLTRB(30, 60, 30, 20),
                decoration: const BoxDecoration(
                    gradient: AppTheme.gradient,
                    image: DecorationImage(
                        image: AssetImage("assets/images/pattern_bitmap.png"),
                        repeat: ImageRepeat.repeat)),
                child: Text(l10n.settings,
                    style: const TextStyle(fontSize: 30, color: Colors.white))),

            const SizedBox(height: 8),

            // Disabled Notifications Card
            if (isNotificationsDisabled && Platform.isAndroid) ...{
              Container(
                  margin: const EdgeInsets.fromLTRB(15, 0, 15, 0),
                  child: SizedBox(
                    width: double.infinity,
                    child: Card(
                        color: Theme.of(context).colorScheme.inversePrimary,
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(15, 17, 15, 17),
                          child: Row(children: [
                            const Icon(Icons.notifications_off_rounded),
                            const SizedBox(width: 10),
                            Flexible(
                                child: Text(
                                    l10n.notificationsDisabledWarning,
                                    style: const TextStyle(fontWeight: FontWeight.bold)))
                          ]))),
                  )),
            },

            SettingsSection(
              id: "general",
              icon: Icons.tune_rounded,
              title: l10n.settingsGeneral,
              description: l10n.settingsGeneralDescription,
              children: [
                SettingsDropdownTile<String?>(
                  icon: Icons.dark_mode_rounded,
                  title: l10n.colorTheme,
                  selected: Provider.of<ThemeModeProvider>(context).themeModeStringValue,
                  options: {null: l10n.defaultTheme, "Light": l10n.lightTheme, "Dark": l10n.darkTheme},
                  onChanged: (value) => Provider.of<ThemeModeProvider>(context, listen: false).setThemeMode(value),
                ),

                SettingsDropdownTile<String?>(
                  icon: Icons.language,
                  title: l10n.appLanguage,
                  selected: Provider.of<LocaleProvider>(context).localeStringValue,
                  options: {
                    null: l10n.defaultLanguage,
                    for (Locale locale in context.findAncestorWidgetOfExactType<MaterialApp>()!.supportedLocales)
                      locale.languageCode: lookupAppLocalizations(locale).localeFullName,
                  },
                  onChanged: (value) => Provider.of<LocaleProvider>(context, listen: false).setLocale(value),
                ),

                SettingsDropdownTile<String?>(
                  icon: Icons.mosque,
                  title: l10n.calculationMethod,
                  selected: settings["calculationMethod"],
                  options: {"hanafi": l10n.hanafi, "hanbali": l10n.hanbaliShafiMaliki},
                  onChanged: (value) => controller.updateValue("calculationMethod", value),
                ),

                SettingsDropdownTile<int?>(
                  icon: Icons.launch_rounded,
                  title: l10n.timesToShowOnAppLaunch,
                  selected: settings["launchDefaultIndex"],
                  options: {0: l10n.iqamahTimes, 1: l10n.athanTimes},
                  onChanged: (value) => controller.updateValue("launchDefaultIndex", value),
                ),

                SettingsDropdownTile<String>(
                  icon: Icons.hourglass_bottom_rounded,
                  title: l10n.iftarCountdown,
                  subtitle: l10n.iftarCountdownDescription,
                  selected: settings[IftarCountdown.settingKey] ?? IftarCountdown.ramadan.name,
                  options: {
                    IftarCountdown.off.name: l10n.iftarCountdownOff,
                    IftarCountdown.ramadan.name: l10n.iftarCountdownRamadan,
                    IftarCountdown.always.name: l10n.iftarCountdownAlways,
                  },
                  onChanged: (value) => controller.updateValue(IftarCountdown.settingKey, value),
                ),

                // For Ramadan in the setting above, and for the date on the wall clock
                SettingsDropdownTile<String>(
                  icon: Icons.edit_calendar_rounded,
                  title: l10n.wallClockHijriCorrection,
                  selected: settings[WallClockSettings.hijriCorrectionKey] ?? "0",
                  options: {
                    "-1": l10n.wallClockHijriEarlier,
                    "0": l10n.wallClockHijriCalculated,
                    "1": l10n.wallClockHijriLater,
                  },
                  onChanged: (value) => controller.updateValue(WallClockSettings.hijriCorrectionKey, value),
                ),
              ],
            ),

            // For the athan, the reminders and the iqamah below
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              child: ListTile(
                leading: const Icon(Icons.notifications_paused_rounded),
                title: Text(l10n.pauseAlerts, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
                subtitle: const AlertPauseChoices(),
              ),
            ),

            SettingsSection(
              id: "athan",
              icon: Icons.volume_up_rounded,
              title: l10n.athan,
              description: l10n.settingsAthanDescription,
              children: [
                SwitchListTile(
                    value: settings["athanTimeAlert"] ?? false,
                    onChanged: (bool newValue) async {
                      bool applied = await controller.updateValue("athanTimeAlert", newValue);
                      if (!applied && context.mounted) {
                        _showExactAlarmDeniedMessage();
                      }
                    },
                    secondary: const Icon(Icons.timer_rounded),
                    title: Text(l10n.athanReminder),
                    subtitle: Text(l10n.athanReminderDescription)),

                AlertPrayersTile(alertKey: "athanTimeAlert", settings: settings, onChanged: controller.updateValue),

                AlertSoundTile(
                  slot: CustomAudioSlot.athan,
                  icon: const Icon(Icons.library_music_rounded),
                  title: l10n.athanAudioSelection,
                  description: l10n.athanAudioSelectionDescription,
                  enabled: settings["athanTimeAlert"] ?? false,
                  builtInSounds: athanSounds,
                  selectedSound: settings["athanAudio"],
                  customFilePath: settings["athanCustomAudioPath"] ?? "",
                  customFileName: settings["athanCustomAudioName"] ?? "",
                  allowCustomFile: defaultTargetPlatform == TargetPlatform.android,
                  pickingSlot: _activePick?.slot,
                  onSoundSelected: (String value) {
                    controller.updateValue("athanAudio", value);
                  },
                  onChooseFile: () => _pickSound(CustomAudioSlot.athan),
                ),

                _buildAthanSounds(l10n, athanSounds),

                if (defaultTargetPlatform == TargetPlatform.android)
                  _buildVolumeTile(l10n, settingKey: "athanVolume", enabled: settings["athanTimeAlert"] ?? false),

                ListTile(
                  leading: const Icon(Icons.play_circle_fill_rounded),
                  title: Text(l10n.athanNotificationPreviewTitle),
                  subtitle: Text(l10n.athanNotificationPreviewDescription),
                  onTap: () async {
                    await PrayerAlertSchedulerService.triggerAthanNotificationPreview(
                      title: l10n.athanReminder,
                      body: l10n.athanReminderDescription,
                    );
                  },
                ),
              ],
            ),

            // Not available on iOS yet
            if (defaultTargetPlatform == TargetPlatform.android) SettingsSection(
              id: "reminder",
              icon: Icons.notifications_active_rounded,
              title: l10n.preAthanReminder,
              description: l10n.settingsReminderDescription,
              children: [
                SwitchListTile(
                    value: reminderEnabled,
                    onChanged: (bool newValue) async {
                      bool applied = await controller.updateValue("preAthanReminderAlert", newValue);
                      if (!applied && context.mounted) {
                        _showExactAlarmDeniedMessage();
                      }
                    },
                    secondary: const Icon(Icons.notifications_active_rounded),
                    title: Text(l10n.preAthanReminder),
                    subtitle: Text(l10n.preAthanReminderDescription)),

                AlertPrayersTile(alertKey: "preAthanReminderAlert", settings: settings, onChanged: controller.updateValue),

                SettingsDropdownTile<int>(
                  title: l10n.preAthanReminderMinutes,
                  enabled: reminderEnabled,
                  selected: reminderTimeValues.contains(reminderMinutes) ? reminderMinutes : 10,
                  options: _minutesOptions(l10n, reminderTimeValues),
                  onChanged: (value) => controller.updateValue("preAthanReminderTime", value),
                ),

                _buildReminderTimes(l10n, enabled: reminderEnabled),

                AlertSoundTile(
                  slot: CustomAudioSlot.reminder,
                  icon: const Icon(Icons.music_note_rounded),
                  title: l10n.preAthanReminderSound,
                  enabled: reminderEnabled,
                  builtInSounds: {
                    AthanAlarmService.systemNotificationAudio: l10n.phoneNotificationSound,
                  },
                  selectedSound: settings["preAthanReminderAudio"],
                  customFilePath: settings["preAthanReminderCustomAudioPath"] ?? "",
                  customFileName: settings["preAthanReminderCustomAudioName"] ?? "",
                  allowCustomFile: true,
                  pickingSlot: _activePick?.slot,
                  onSoundSelected: (String value) {
                    controller.updateValue("preAthanReminderAudio", value);
                  },
                  onChooseFile: () => _pickSound(CustomAudioSlot.reminder),
                ),

                _buildVolumeTile(l10n, settingKey: "preAthanReminderVolume", enabled: reminderEnabled),

                ListTile(
                  leading: const Icon(Icons.play_circle_fill_rounded),
                  title: Text(l10n.preAthanReminderPreviewTitle),
                  subtitle: Text(l10n.preAthanReminderPreviewDescription),
                  onTap: () async {
                    await PrayerAlertSchedulerService.triggerPreAthanReminderPreview(
                      title: l10n.preAthanReminder,
                      body: l10n.preAthanReminderDescription,
                    );
                  },
                ),
              ],
            ),

            SettingsSection(
              id: "iqamah",
              icon: Icons.campaign_rounded,
              title: l10n.settingsIqamah,
              description: l10n.settingsIqamahDescription,
              children: [
                /* Iqamah Alert Settings */
                SwitchListTile(
                    value: settings["iqamahTimeAlert"] ?? false,
                    onChanged: (bool newValue) {
                      controller.updateValue("iqamahTimeAlert", newValue);
                    },
                    secondary: const Icon(Icons.record_voice_over_rounded),
                    title: Text(l10n.iqamaahReminder),
                    subtitle: Text(l10n.iqamaahReminderDescription)),

                SettingsDropdownTile<int?>(
                  title: l10n.howManyMinutesBefore,
                  enabled: settings["iqamahTimeAlert"] ?? false,
                  selected: settings["iqamahTimeAlertTime"],
                  options: _minutesOptions(l10n, iqamahTimeValues),
                  onChanged: (value) => controller.updateValue("iqamahTimeAlertTime", value),
                ),

                SwitchListTile(
                    value: settings["announcementAlert"] ?? false,
                    onChanged: (bool newValue) {
                      controller.updateValue("announcementAlert", newValue);
                    },
                    secondary: const Icon(Icons.notification_important_rounded),
                    title: Text(l10n.newAnnouncements),
                    subtitle: Text(l10n.newAnnouncementsDescription)),
              ],
            ),

            // Not available on iOS yet
            if (defaultTargetPlatform == TargetPlatform.android) SettingsSection(
              id: "wallClock",
              icon: Icons.stay_current_landscape_rounded,
              title: l10n.settingsWallClock,
              description: l10n.settingsWallClockDescription,
              children: [
                WallClockSettingsRows(
                  settings: settings,
                  onChanged: controller.updateValue,
                  onChoosePicture: _pickWallClockPicture,
                ),
              ],
            ),

            SettingsSection(
              id: "information",
              icon: Icons.info_rounded,
              title: l10n.information,
              description: l10n.settingsInformationDescription,
              children: [
                ListTile(
                  title: Text(l10n.adminTools),
                  leading: const Icon(Icons.admin_panel_settings),
                  onTap: () => {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (context) => 
                          (FirebaseAuth.instance.currentUser == null) 
                            ? const AdminAuthPage()
                            : const AdminPage()),
                    )
                  },
                ),

                ListTile(
                  title: Text(l10n.sourceCode),
                  subtitle: Text(l10n.appIsOpenSource),
                  leading: const Icon(Icons.code),
                  onTap: () => {launchURL("https://github.com/Kelowna-Islamic-Center")}
                ),

                ListTile(
                  title: Text(l10n.documentation),
                  leading: const Icon(Icons.description_rounded),
                  onTap: () => {
                    launchURL("https://kelowna-islamic-center.github.io/documentation/")
                  },
                ),

                ListTile(
                  title: Text(l10n.masjidWebsite),
                  leading: const Icon(Icons.link),
                  onTap: () => {launchURL("http://org.thebcma.com/kelowna")},
                ),

                ListTile(
                  title: Text(l10n.emailAddress),
                  leading: const Icon(Icons.link),
                  onTap: () => {launchURL("mailto:kelowna.secretary@thebcma.com")},
                ),
              ],
            ),

            // Support the App Card
            Container(
                margin: const EdgeInsets.fromLTRB(15, 17, 15, 17),
                child: SizedBox(
                    width: double.infinity,
                    child: Container(
                        padding: const EdgeInsets.fromLTRB(15, 17, 15, 17),
                        decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            gradient: AppTheme.gradient,
                            boxShadow: [
                              BoxShadow(
                                  color: Colors.black.withAlpha((0.4 * 255).round()),
                                  spreadRadius: 1,
                                  blurRadius: 4,
                                  offset: const Offset(0, 2))
                            ],
                            image: const DecorationImage(
                                image: AssetImage(
                                    "assets/images/pattern_bitmap.png"),
                                repeat: ImageRepeat.repeat)),
                        child: Row(children: [
                          const Icon(Icons.recommend, color: Colors.white, size: 35),
                          const SizedBox(width: 10),
                          Flexible(
                              child: Text(
                                  l10n.supportTheApp,
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 17)))
                        ])),
                  )),
            
    ])));
}}

// A card that opens to show its settings. Stays as it is while the app is open.
class SettingsSection extends StatelessWidget {
  final String id;
  final IconData icon;
  final String title;
  // What is inside, to find it without opening each one
  final String description;
  final List<Widget> children;

  const SettingsSection({
    super.key,
    required this.id,
    required this.icon,
    required this.title,
    required this.description,
    required this.children,
  });

  @override
  Widget build(BuildContext context) => Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
          key: PageStorageKey<String>("settings_$id"),
          // Without the lines above and below
          shape: const Border(),
          collapsedShape: const Border(),
          leading: Icon(icon),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          subtitle: Text(description),
          childrenPadding: const EdgeInsets.only(bottom: 8),
          children: children));
}

// Settings row with a dropdown that wraps below the title when large text doesn't fit on one line
class SettingsDropdownTile<T> extends StatelessWidget {
  // Without one, the row belongs to the row above it
  final IconData? icon;
  final String title;
  final String? subtitle;
  final T selected;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;
  final bool enabled;
  // Shown before the names of colors
  final Map<T, Gradient>? swatches;

  const SettingsDropdownTile({
    super.key,
    this.icon,
    required this.title,
    this.subtitle,
    required this.selected,
    required this.options,
    required this.onChanged,
    this.enabled = true,
    this.swatches,
  });

  @override
  Widget build(BuildContext context) => ListTile(
      enabled: enabled,
      leading: icon == null ? const SizedBox() : Icon(icon),
      subtitle: subtitle == null ? null : Text(subtitle!),
      // As high as the rows with a trailing dropdown
      minVerticalPadding: 4,
      title: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        children: [
          Text(title),
          // As wide as its longest option, but never wider than the row
          IntrinsicWidth(
            child: DropdownButton<T>(
                isExpanded: true,
                value: selected,
                items: [
                  for (MapEntry<T, String> option in options.entries)
                    DropdownMenuItem<T>(
                      value: option.key,
                      child: swatches == null
                          ? Text(option.value, maxLines: 1, overflow: TextOverflow.ellipsis)
                          : Row(spacing: 8, children: [
                              Container(
                                  width: 20,
                                  height: 20,
                                  decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(color: Colors.grey),
                                      gradient: swatches![option.key])),
                              Flexible(child: Text(option.value, maxLines: 1, overflow: TextOverflow.ellipsis)),
                            ]),
                    ),
                ],
                onChanged: enabled ? (value) => onChanged(value as T) : null),
          ),
        ],
      ));
}

// Everything about the wall clock, disabled until it is chosen as the landscape design
class WallClockSettingsRows extends StatelessWidget {
  final Map<String, dynamic> settings;
  final void Function(String key, dynamic value) onChanged;
  final VoidCallback onChoosePicture;

  const WallClockSettingsRows({super.key, required this.settings, required this.onChanged, required this.onChoosePicture});

  static const String _choosePictureAction = "choose_picture_action";

  Widget _buildHeading(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Semantics(
          header: true, child: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15))));

  Widget _buildDropdownTile({
    required String settingKey,
    required IconData icon,
    required String title,
    String? subtitle,
    required Map<String, String> options,
    String? selected,
    bool enabled = true,
  }) {
    selected ??= settings[settingKey];

    return SettingsDropdownTile<String>(
        icon: icon,
        title: title,
        subtitle: subtitle,
        enabled: enabled,
        selected: options.containsKey(selected) ? selected! : WallClockSettings.defaults[settingKey],
        options: options,
        onChanged: (value) => value == _choosePictureAction ? onChoosePicture() : onChanged(settingKey, value));
  }

  Widget _buildColorTile<T extends Enum>(
    AppLocalizations l10n, {
    required String settingKey,
    required IconData icon,
    required String title,
    required Map<T, Gradient> colors,
    required bool enabled,
  }) =>
      SettingsDropdownTile<String>(
          icon: icon,
          title: title,
          enabled: enabled,
          selected: colors.keys.any((color) => color.name == settings[settingKey]) ? settings[settingKey] : WallClockSettings.defaults[settingKey],
          options: {for (T color in colors.keys) color.name: l10n.colorName(color.name)},
          swatches: {for (MapEntry<T, Gradient> color in colors.entries) color.key.name: color.value},
          onChanged: (value) => onChanged(settingKey, value));

  @override
  Widget build(BuildContext context) {
    AppLocalizations l10n = AppLocalizations.of(context)!;
    bool isWallClock = settings[WallClockSettings.designKey] == WallClockSettings.wallClockDesign;
    bool hasSky = (settings[WallClockSettings.showMoonKey] ?? true) || (settings[WallClockSettings.showHijriDateKey] ?? true);
    Map<WallClockTextColor, Gradient> textColors = {
      for (WallClockTextColor color in WallClockTextColor.values) color: getPlainGradient(color.color),
    };
    WallClockSide side = WallClockSide.values.asNameMap()[settings[WallClockSettings.sideKey]] ?? WallClockSide.start;

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _buildDropdownTile(
        settingKey: WallClockSettings.designKey,
        icon: Icons.stay_current_landscape_rounded,
        title: l10n.landscapeDesign,
        options: {
          WallClockSettings.standardDesign: l10n.landscapeDesignStandard,
          WallClockSettings.wallClockDesign: l10n.landscapeDesignWallClock,
        },
      ),

      _buildHeading(l10n.wallClockHeading),

      _buildDropdownTile(
        settingKey: WallClockSettings.backgroundKey,
        icon: Icons.wallpaper_rounded,
        title: l10n.wallClockBackground,
        enabled: isWallClock,
        options: {
          WallClockBackground.black.name: l10n.wallClockBackgroundBlack,
          WallClockBackground.image.name: l10n.wallClockBackgroundImage,
          if ((settings[WallClockSettings.imagePathKey] ?? "").isNotEmpty)
            WallClockBackground.custom.name: l10n.wallClockBackgroundCustom,
          _choosePictureAction: l10n.choosePicture,
        },
      ),

      _buildDropdownTile(
        settingKey: WallClockSettings.sizeKey,
        icon: Icons.format_size_rounded,
        title: l10n.wallClockSize,
        enabled: isWallClock,
        options: {
          WallClockSize.small.name: l10n.wallClockSizeSmall,
          WallClockSize.medium.name: l10n.wallClockSizeMedium,
          WallClockSize.large.name: l10n.wallClockSizeLarge,
        },
      ),

      _buildColorTile<WallClockTextColor>(
        l10n,
        settingKey: WallClockSettings.clockTextColorKey,
        icon: Icons.format_color_text_rounded,
        title: l10n.wallClockClockTextColor,
        enabled: isWallClock,
        colors: textColors,
      ),

      _buildColorTile<WallClockCardColor>(
        l10n,
        settingKey: WallClockSettings.cardColorKey,
        icon: Icons.format_color_fill_rounded,
        title: l10n.wallClockCardColor,
        enabled: isWallClock,
        colors: {for (WallClockCardColor color in WallClockCardColor.values) color: getPlainGradient(color.color)},
      ),

      TransparencyTile(
        leading: const Icon(Icons.opacity_rounded),
        title: l10n.wallClockCardTransparency,
        enabled: isWallClock,
        value: WallClockSettings.resolveCardTransparency(settings[WallClockSettings.cardTransparencyKey] ?? -1,
            WallClockBackground.values.asNameMap()[settings[WallClockSettings.backgroundKey]] ?? WallClockBackground.black),
        max: WallClockSettings.maxCardTransparency,
        onChanged: (value) => onChanged(WallClockSettings.cardTransparencyKey, value),
      ),

      _buildDropdownTile(
        settingKey: WallClockSettings.timeFormatKey,
        icon: Icons.schedule_rounded,
        title: l10n.wallClockTimeFormat,
        enabled: isWallClock,
        options: {
          WallClockTimeFormat.phone.name: l10n.wallClockTimeFormatPhone,
          WallClockTimeFormat.h24.name: l10n.wallClockTimeFormat24,
          WallClockTimeFormat.h12.name: l10n.wallClockTimeFormat12,
        },
      ),

      SwitchListTile(
          value: settings[WallClockSettings.showSecondsKey] ?? true,
          onChanged: isWallClock
              ? (bool newValue) {
                  onChanged(WallClockSettings.showSecondsKey, newValue);
                }
              : null,
          secondary: const Icon(Icons.timer_outlined),
          title: Text(l10n.wallClockShowSeconds)),

      SwitchListTile(
          value: settings[WallClockSettings.showDateKey] ?? true,
          onChanged: isWallClock
              ? (bool newValue) {
                  onChanged(WallClockSettings.showDateKey, newValue);
                }
              : null,
          secondary: const Icon(Icons.calendar_today_rounded),
          title: Text(l10n.wallClockShowDate)),

      _buildHeading(l10n.prayerTimes),

      _buildDropdownTile(
        settingKey: WallClockSettings.sideKey,
        icon: Icons.swap_horiz_rounded,
        title: l10n.wallClockSide,
        enabled: isWallClock,
        selected: side.resolve(Directionality.of(context)).name,
        options: {
          WallClockSide.left.name: l10n.wallClockSideLeft,
          WallClockSide.right.name: l10n.wallClockSideRight,
        },
      ),

      _buildColorTile<WallClockAccent>(
        l10n,
        settingKey: WallClockSettings.accentKey,
        icon: Icons.palette_rounded,
        title: l10n.wallClockAccent,
        enabled: isWallClock,
        colors: {for (WallClockAccent accent in WallClockAccent.values) accent: accent.gradient},
      ),

      _buildColorTile<WallClockTextColor>(
        l10n,
        settingKey: WallClockSettings.textColorKey,
        icon: Icons.format_color_text_rounded,
        title: l10n.wallClockTextColor,
        enabled: isWallClock,
        colors: textColors,
      ),

      TransparencyTile(
        leading: const Icon(Icons.opacity_rounded),
        title: l10n.wallClockTimesTransparency,
        enabled: isWallClock,
        value: ((settings[WallClockSettings.timesTransparencyKey] ?? 0) as int).clamp(0, WallClockSettings.maxTimesTransparency),
        max: WallClockSettings.maxTimesTransparency,
        onChanged: (value) => onChanged(WallClockSettings.timesTransparencyKey, value),
      ),

      SwitchListTile(
          value: settings[WallClockSettings.showIqamahKey] ?? true,
          onChanged: isWallClock
              ? (bool newValue) {
                  onChanged(WallClockSettings.showIqamahKey, newValue);
                }
              : null,
          secondary: const Icon(Icons.record_voice_over_rounded),
          title: Text(l10n.wallClockShowIqamah)),

      _buildHeading(l10n.wallClockSky),

      _buildDropdownTile(
        settingKey: WallClockSettings.skyPositionKey,
        icon: Icons.swap_vert_rounded,
        title: l10n.wallClockSkyPosition,
        enabled: isWallClock && hasSky,
        options: {
          WallClockSkyPosition.above.name: l10n.wallClockSkyAbove,
          WallClockSkyPosition.below.name: l10n.wallClockSkyBelow,
        },
      ),

      SwitchListTile(
          value: settings[WallClockSettings.showMoonKey] ?? true,
          onChanged: isWallClock
              ? (bool newValue) {
                  onChanged(WallClockSettings.showMoonKey, newValue);
                }
              : null,
          secondary: const Icon(Icons.nightlight_round),
          title: Text(l10n.wallClockShowMoon)),

      _buildDropdownTile(
        settingKey: WallClockSettings.moonSizeKey,
        icon: Icons.photo_size_select_large_rounded,
        title: l10n.wallClockMoonSize,
        enabled: isWallClock && hasSky,
        options: {
          WallClockMoonSize.small.name: l10n.wallClockSizeSmall,
          WallClockMoonSize.medium.name: l10n.wallClockSizeMedium,
          WallClockMoonSize.large.name: l10n.wallClockSizeLarge,
          WallClockMoonSize.extraLarge.name: l10n.wallClockSizeExtraLarge,
        },
      ),

      SwitchListTile(
          value: settings[WallClockSettings.showHijriDateKey] ?? true,
          onChanged: isWallClock
              ? (bool newValue) {
                  onChanged(WallClockSettings.showHijriDateKey, newValue);
                }
              : null,
          secondary: const Icon(Icons.event_rounded),
          title: Text(l10n.wallClockShowHijriDate)),

      _buildHeading(l10n.wallClockNightHeading),
      ..._buildNightRows(context, l10n, enabled: isWallClock),
    ]);
  }

  // Only those for the chosen kind of night
  List<Widget> _buildNightRows(BuildContext context, AppLocalizations l10n, {required bool enabled}) {
    NightMode mode = NightMode.values.asNameMap()[settings[WallClockSettings.nightModeKey]] ?? NightMode.off;
    NumberFormat format = NumberFormat("###", l10n.localeName == "ar" ? "ar_EG" : l10n.localeName);
    int valueOf(String key) => settings[key] ?? WallClockSettings.defaults[key];

    return [
      _buildDropdownTile(
        settingKey: WallClockSettings.nightModeKey,
        icon: Icons.brightness_4_rounded,
        title: l10n.wallClockNight,
        subtitle: mode == NightMode.off ? null : l10n.wallClockNightDescription,
        enabled: enabled,
        options: {
          NightMode.off.name: l10n.wallClockNightOff,
          NightMode.hours.name: l10n.wallClockNightHours,
          NightMode.prayers.name: l10n.wallClockNightPrayers,
        },
      ),
      if (mode == NightMode.hours) ...[
        _buildTimeTile(context, l10n.wallClockNightStart, WallClockSettings.nightStartKey, valueOf(WallClockSettings.nightStartKey), enabled),
        _buildTimeTile(context, l10n.wallClockNightEnd, WallClockSettings.nightEndKey, valueOf(WallClockSettings.nightEndKey), enabled),
      ],
      if (mode == NightMode.prayers)
        SettingsDropdownTile<int>(
            title: l10n.wallClockNightIshaDelay,
            enabled: enabled,
            selected: valueOf(WallClockSettings.nightIshaDelayKey),
            options: {
              for (int value in <int>{0, 10, 15, 20, 30, 45, 60, 90, 120, valueOf(WallClockSettings.nightIshaDelayKey)})
                value: l10n.minutes(format.format(value)),
            },
            onChanged: (value) => onChanged(WallClockSettings.nightIshaDelayKey, value)),
      if (mode != NightMode.off)
        NightDarknessTile(
            leading: const Icon(Icons.opacity_rounded),
            title: l10n.wallClockNightDarkness,
            enabled: enabled,
            value: valueOf(WallClockSettings.nightDarknessKey).clamp(ScreenDimmer.minDarkness, ScreenDimmer.maxDarkness),
            onChanged: (value) => onChanged(WallClockSettings.nightDarknessKey, value)),
    ];
  }

  Widget _buildTimeTile(BuildContext context, String title, String settingKey, int minutes, bool enabled) {
    TimeOfDay time = TimeOfDay(hour: minutes ~/ 60 % 24, minute: minutes % 60);

    return ListTile(
        enabled: enabled,
        leading: const SizedBox(),
        title: Text(title),
        trailing: Text(time.format(context), style: const TextStyle(fontSize: 16)),
        onTap: () async {
          TimeOfDay? chosen = await showTimePicker(context: context, initialTime: time, helpText: title);
          if (chosen != null) {
            onChanged(settingKey, chosen.hour * 60 + chosen.minute);
          }
        });
  }
}
