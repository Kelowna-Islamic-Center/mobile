import "dart:async";

import "package:firebase_messaging/firebase_messaging.dart";
import "package:flutter/foundation.dart";
import "package:flutter/gestures.dart";
import "package:intl/date_symbol_data_local.dart";
import "package:flutter/material.dart";
import "package:shared_preferences/shared_preferences.dart";

import "package:kelowna_islamic_center/sections/alert_pause.dart";
import "package:kelowna_islamic_center/sections/announcements/announcements_view.dart";
import "package:kelowna_islamic_center/sections/prayer/prayer_view.dart";
import "package:kelowna_islamic_center/sections/settings/settings_view.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_panel.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_prayer_times.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_settings.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_view.dart";
import "package:kelowna_islamic_center/services/kelowna_timezone.dart";
import "package:kelowna_islamic_center/services/screen_dimmer.dart";
import "package:kelowna_islamic_center/services/wall_display_service.dart";

import "package:kelowna_islamic_center/l10n/app_localizations.dart";

class HomeScreenView extends StatefulWidget {
  const HomeScreenView({super.key});

  @override
  State<HomeScreenView> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreenView> {
  int currentIndex = 0;
  SharedPreferences? prefs;

  // Size of the screen when the wall clock appeared, null while it isn't showing
  Size? wallClockStartSize;
  // Last size of the standard screen. Keeps its layout while it is hidden, because switching the layout of PrayerView
  // out of sight breaks Flutter's semantics.
  Size? standardScreenSize;

  @override
  void initState() {
    super.initState();
    initializeDateFormatting();
    setupNotificationInteractions();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    SharedPreferences loadedPrefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() => prefs = loadedPrefs);
    }
  }

  // Notification click handler
  Future<void> setupNotificationInteractions() async {
    
    RemoteMessage? initialMessage = await FirebaseMessaging.instance.getInitialMessage();

    if (initialMessage != null) {
      _navigateToAnnouncements(initialMessage);
    }

    FirebaseMessaging.onMessageOpenedApp.listen(_navigateToAnnouncements);
  }

  void _navigateToAnnouncements(RemoteMessage message) {
    if (mounted && message.data["notificationType"] == "announcements") {
      setState(() => currentIndex = 1);
    }
  }


  final sections = const [
    PrayerView(),
    AnnouncementsView(),
    SettingsView(),
  ];

  // The wall clock settings if it should show now, otherwise null.
  // They are read on every build, so a change in the settings tab applies when returning to the prayer times.
  WallClockSettings? _wallClockFor(Size size) {
    SharedPreferences? prefs = this.prefs;
    Size? startSize = wallClockStartSize;

    // The wall clock is not available on iOS yet
    if (prefs != null && currentIndex == 0 && defaultTargetPlatform == TargetPlatform.android) {
      WallClockSettings settings = WallClockSettings.fromPrefs(prefs);
      // Same rule as the side by side layout of PrayerView
      bool isLandscape = size.width >= 560 && size.width > size.height;
      // Hiding the phone's bars can make an almost square window taller than wide. Without this it would switch back and forth forever.
      bool onlyBarsHidden = startSize != null && size.width == startSize.width && size.height <= startSize.height + 100;

      if (settings.isEnabled && (isLandscape || onlyBarsHidden)) {
        wallClockStartSize = (startSize?.width == size.width) ? startSize : size;
        return settings;
      }
    }

    wallClockStartSize = null;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      WallClockSettings? wallClock = _wallClockFor(constraints.biggest);
      if (wallClock == null) {
        standardScreenSize = constraints.biggest;
      }
      Size standardSize = standardScreenSize ?? constraints.biggest;

      return Stack(fit: StackFit.expand, children: [
        // Stays in the tree behind the wall clock, so that rotating back finds it as it was left
        Visibility(
          visible: wallClock == null,
          maintainState: true,
          child: OverflowBox(
            minWidth: standardSize.width,
            maxWidth: standardSize.width,
            minHeight: standardSize.height,
            maxHeight: standardSize.height,
            child: _buildStandardScreen(),
          ),
        ),
        if (wallClock != null)
          WallClockScreen(
            settings: wallClock,
            onTabSelected: (index) => setState(() => currentIndex = index),
            onSettingsChanged: () => setState(() {}),
          ),
      ]);
    });
  }

  Widget _buildStandardScreen() {
    return Scaffold(
      body: SafeArea(child: sections[currentIndex]),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        currentIndex: currentIndex,
        onTap: (index) => setState(() => currentIndex = index), 
        items: [
            BottomNavigationBarItem(
              icon: const Icon(Icons.mosque_rounded), 
              label: AppLocalizations.of(context)!.prayerTimes
            ),
            BottomNavigationBarItem(
              icon: const Icon(Icons.notifications_rounded), 
              label: AppLocalizations.of(context)!.announcements
            ),
            BottomNavigationBarItem(
              icon: const Icon(Icons.settings), 
              label: AppLocalizations.of(context)!.settings
            ),
        ]
      ),
    );
  }
}

enum _WallClockPanelType { clock, nextPrayer, prayerTimes, sky, pause }

// The wall clock without the phone's bars. A tap on the clock, the moon, the next prayer
// or the title above the times shows the choices for it.
// A tap anywhere else shows a menu to get to the other tabs.
class WallClockScreen extends StatefulWidget {
  final WallClockSettings settings;
  final ValueChanged<int> onTabSelected;
  // After a change was saved
  final VoidCallback onSettingsChanged;
  // Replaced in tests
  final DateTime Function() now;

  const WallClockScreen({
    super.key,
    required this.settings,
    required this.onTabSelected,
    required this.onSettingsChanged,
    this.now = KelownaTimezone.now,
  });

  @override
  State<WallClockScreen> createState() => _WallClockScreenState();
}

class _WallClockScreenState extends State<WallClockScreen> with WidgetsBindingObserver {
  bool isMenuVisible = false;
  final GlobalKey menuKey = GlobalKey();
  double menuHeight = 0;
  Timer? menuTimer;
  _WallClockPanelType? panel;
  Timer? panelTimer;

  bool isCurrentRoute = false;
  bool isFullScreen = false;
  bool isScreenKeptOn = false;

  Map<String, PrayerMinutes> prayerTimes = const {};
  // Runs after a touch, the screen is bright until it ends
  Timer? brightTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Every touch, also of the stop button on top of this page
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointerEvent);
  }

  void _onPointerEvent(PointerEvent event) {
    if (event is PointerDownEvent) {
      _stayBright();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Called again when another page opens on top or closes
    isCurrentRoute = ModalRoute.isCurrentOf(context) ?? true;
    _updateDisplay();
  }

  @override
  void didUpdateWidget(WallClockScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _updateDisplay();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && isFullScreen) {
      // The bars may have come back while the app was in the background
      WallDisplayService.setFullScreen(true);
    }
    _updateDisplay();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointerEvent);
    menuTimer?.cancel();
    panelTimer?.cancel();
    brightTimer?.cancel();
    isCurrentRoute = false;
    _updateDisplay();
    super.dispose();
  }

  void _updateDisplay() {
    // Inactive still counts, e.g. when the other app of a split screen is being used
    bool isAppVisible = switch (WidgetsBinding.instance.lifecycleState) {
      null || AppLifecycleState.resumed || AppLifecycleState.inactive => true,
      _ => false,
    };

    if (isFullScreen != isCurrentRoute) {
      isFullScreen = isCurrentRoute;
      WallDisplayService.setFullScreen(isFullScreen);
    }

    if (isScreenKeptOn != (isCurrentRoute && isAppVisible)) {
      isScreenKeptOn = !isScreenKeptOn;
      WallDisplayService.setKeepScreenOn(isScreenKeptOn);
    }

    bool isDim = isScreenKeptOn && !isMenuVisible && panel == null && brightTimer?.isActive != true &&
        widget.settings.night.isNight(widget.now(), isha: prayerTimes["isha"]?.athan, fajr: prayerTimes["fajr"]?.athan);
    ScreenDimmer.setNight(isDim ? widget.settings.nightDarkness : 0);
  }

  // After each touch, so that the night doesn't start under the user's finger either
  void _stayBright() {
    brightTimer?.cancel();
    brightTimer = Timer(const Duration(seconds: 30), _updateDisplay);
    _updateDisplay();
  }

  void _setMenuVisible(bool isVisible) {
    menuTimer?.cancel();
    // Already has its size while it's hidden
    menuHeight = menuKey.currentContext?.size?.height ?? 0;
    setState(() => isMenuVisible = isVisible);
    _updateDisplay();

    // With a screen reader it takes longer to reach the menu, so it stays until it's closed
    if (isVisible && !MediaQuery.accessibleNavigationOf(context)) {
      menuTimer = Timer(const Duration(seconds: 4), () => _setMenuVisible(false));
    }
  }

  // Opens a panel or closes it with null. It also closes by itself, so that it doesn't stay on the wall.
  void _setPanel(_WallClockPanelType? type) {
    panelTimer?.cancel();
    if (type != null) {
      _setMenuVisible(false);
    }
    setState(() => panel = type);
    _updateDisplay();

    if (type != null && !MediaQuery.accessibleNavigationOf(context)) {
      panelTimer = Timer(const Duration(seconds: 20), () => _setPanel(null));
    }
  }

  // Saves a choice made on the wall clock itself, the same one as on the settings page
  Future<void> _changeSetting(String key, dynamic value) async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    await switch (value) {
      bool _ => prefs.setBool(key, value),
      int _ => prefs.setInt(key, value),
      _ => prefs.setString(key, value),
    };
    if (!mounted) {
      return;
    }

    widget.onSettingsChanged();
    if (panel != null) {
      _setPanel(panel);
    } else if (isMenuVisible) {
      _setMenuVisible(true);
    }
  }

  Widget _buildPanel(AppLocalizations l10n, _WallClockPanelType type) => WallClockPanel(
        title: switch (type) {
          _WallClockPanelType.clock => l10n.wallClockHeading,
          _WallClockPanelType.nextPrayer => l10n.wallClockAccent,
          _WallClockPanelType.prayerTimes => l10n.prayerTimes,
          _WallClockPanelType.sky => l10n.wallClockSky,
          _WallClockPanelType.pause => l10n.pauseAlerts,
        },
        onClose: () {
          _stayBright();
          _setPanel(null);
        },
        child: switch (type) {
          _WallClockPanelType.clock => WallClockClockChoices(settings: widget.settings, onChanged: _changeSetting),
          _WallClockPanelType.nextPrayer => Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: WallClockColorChoices<WallClockAccent>(
                  selected: widget.settings.accent,
                  options: {
                    for (WallClockAccent accent in WallClockAccent.values) accent: accent.gradient,
                  },
                  onSelected: (accent) {
                    _setPanel(null);
                    _changeSetting(WallClockSettings.accentKey, accent.name);
                  })),
          _WallClockPanelType.prayerTimes => WallClockPrayerTimesChoices(settings: widget.settings, onChanged: _changeSetting),
          _WallClockPanelType.sky => WallClockSkyChoices(settings: widget.settings, onChanged: _changeSetting),
          _WallClockPanelType.pause => Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: AlertPauseChoices(onChanged: () => _setPanel(null))),
        },
      );

  void _toggleMenu() {
    // For a screen reader, which doesn't touch the screen itself
    _stayBright();
    _setMenuVisible(!isMenuVisible);
  }

  Widget _buildMenu(AppLocalizations l10n) {
    // The tabs, and the pause
    List<String> labels = [l10n.prayerTimes, l10n.announcements, l10n.settings, l10n.pauseAlerts];
    double width = MediaQuery.sizeOf(context).width;

    return Material(
      key: menuKey,
      color: const Color(0xFF141A15),
      child: SafeArea(
        top: false,
        child: Row(children: [
          for (int index = 0; index < labels.length; index++)
            Expanded(
              child: Semantics(
                button: true,
                selected: index == 0,
                child: InkWell(
                  onTap: () => switch (index) {
                    0 => _setMenuVisible(false),
                    3 => _setPanel(_WallClockPanelType.pause),
                    _ => widget.onTabSelected(index),
                  },
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: width * 0.015),
                    child: Center(
                      heightFactor: 1,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(labels[index],
                            style: TextStyle(
                                fontSize: (width * 0.017).clamp(14, 32),
                                fontWeight: index == 0 ? FontWeight.bold : FontWeight.normal,
                                color: index == 0 ? const Color(0xFF7DDC94) : const Color(0xFFB9C0B8))),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    AppLocalizations l10n = AppLocalizations.of(context)!;

    return Material(
      color: Colors.black,
      child: Stack(fit: StackFit.expand, children: [
        Semantics(
          container: true,
          // Keeps the prayer times readable one by one
          explicitChildNodes: true,
          button: true,
          label: isMenuVisible ? l10n.wallClockHideMenu : l10n.wallClockShowMenu,
          onTap: _toggleMenu,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: _toggleMenu,
            child: WallClockView(
              settings: widget.settings,
              menuHeight: isMenuVisible ? menuHeight : 0,
              now: widget.now,
              onTimesChanged: (times) {
                prayerTimes = times;
                _updateDisplay();
              },
              // The alert icons come and go with the menu, using one keeps both a little longer
              onAlertChanged: isMenuVisible ? () => _setMenuVisible(true) : null,
              onClockTap: () => _setPanel(_WallClockPanelType.clock),
              onSkyTap: () => _setPanel(_WallClockPanelType.sky),
              onNextPrayerTap: () => _setPanel(_WallClockPanelType.nextPrayer),
              onTitleTap: () => _setPanel(_WallClockPanelType.prayerTimes),
            ),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: ExcludeFocus(
            excluding: !isMenuVisible,
            child: ExcludeSemantics(
              excluding: !isMenuVisible,
              child: IgnorePointer(
                ignoring: !isMenuVisible,
                child: AnimatedSlide(
                  offset: Offset(0, isMenuVisible ? 0 : 1.05),
                  duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 250),
                  curve: Curves.ease,
                  child: _buildMenu(l10n),
                ),
              ),
            ),
          ),
        ),
        if (panel != null) _buildPanel(l10n, panel!),
        // The first touch in the dark only brightens. A screen reader still reaches everything below.
        ListenableBuilder(
          listenable: ScreenDimmer.darkness,
          builder: (context, _) => IgnorePointer(ignoring: !ScreenDimmer.isNight, child: const AbsorbPointer(child: SizedBox.expand())),
        ),
      ]),
    );
  }
}
