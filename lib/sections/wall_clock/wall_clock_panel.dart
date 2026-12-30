import "package:flutter/material.dart";

import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_settings.dart";

String getAccentName(AppLocalizations l10n, WallClockAccent accent) => switch (accent) {
      WallClockAccent.green => l10n.colorGreen,
      WallClockAccent.blue => l10n.colorBlue,
      WallClockAccent.purple => l10n.colorPurple,
      WallClockAccent.red => l10n.colorRed,
      WallClockAccent.orange => l10n.colorOrange,
      WallClockAccent.gray => l10n.colorGray,
    };

String getTextColorName(AppLocalizations l10n, WallClockTextColor color) => switch (color) {
      WallClockTextColor.gray => l10n.colorGray,
      WallClockTextColor.white => l10n.colorWhite,
      WallClockTextColor.yellow => l10n.colorYellow,
      WallClockTextColor.green => l10n.colorGreen,
      WallClockTextColor.blue => l10n.colorBlue,
      WallClockTextColor.orange => l10n.colorOrange,
    };

// A small window on top of the wall clock. Not a dialog, because the phone's bars would come back behind it.
class WallClockPanel extends StatelessWidget {
  final String title;
  final VoidCallback onClose;
  final Widget child;

  const WallClockPanel({super.key, required this.title, required this.onClose, required this.child});

  @override
  Widget build(BuildContext context) => PopScope(
      // The back button closes it, rather than the app
      canPop: false,
      onPopInvokedWithResult: (didPop, result) => didPop ? null : onClose(),
      child: BlockSemantics(
          child: Stack(fit: StackFit.expand, children: [
        GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: onClose,
            child: const ColoredBox(color: Color(0x33000000))),
        SafeArea(
            child: Center(
                child: Theme(
                    data: ThemeData(
                        brightness: Brightness.dark,
                        colorSchemeSeed: const Color(0xFF14803C),
                        fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily),
                    child: Semantics(
                        scopesRoute: true,
                        namesRoute: true,
                        explicitChildNodes: true,
                        label: title,
                        child: Container(
                            constraints: const BoxConstraints(maxWidth: 440),
                            margin: const EdgeInsets.all(12),
                            child: Material(
                                color: const Color(0xFF1B211C),
                                borderRadius: BorderRadius.circular(20),
                                clipBehavior: Clip.antiAlias,
                                child: SingleChildScrollView(
                                    padding: const EdgeInsets.symmetric(vertical: 8),
                                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                                      ListTile(
                                          title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
                                          trailing: IconButton(
                                              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                                              onPressed: onClose,
                                              icon: const Icon(Icons.close_rounded))),
                                      child,
                                    ])))))))),
      ])));
}

// Colors to choose from, each with its name for a screen reader
class WallClockColorChoices<T extends Enum> extends StatelessWidget {
  final T selected;
  final Map<T, ({String name, Gradient gradient})> options;
  final ValueChanged<T> onSelected;
  // On top of the colors
  final Color checkColor;

  const WallClockColorChoices({
    super.key,
    required this.selected,
    required this.options,
    required this.onSelected,
    this.checkColor = Colors.white,
  });

  @override
  Widget build(BuildContext context) => Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
        for (MapEntry<T, ({String name, Gradient gradient})> option in options.entries)
          Semantics(
              button: true,
              selected: option.key == selected,
              child: Tooltip(
                  message: option.value.name,
                  child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => onSelected(option.key),
                      child: Container(
                          width: 56,
                          height: 56,
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: option.key == selected ? Colors.white : Colors.transparent, width: 2)),
                          child: DecoratedBox(
                              decoration: BoxDecoration(borderRadius: BorderRadius.circular(11), gradient: option.value.gradient),
                              child: option.key == selected ? Icon(Icons.check_rounded, color: checkColor) : null))))),
      ]);
}

// Base for choices that stay open for more than one change
abstract class _WallClockChoices extends StatelessWidget {
  final WallClockSettings settings;
  final void Function(String key, dynamic value) onChanged;

  const _WallClockChoices({super.key, required this.settings, required this.onChanged});

  // The title above the choice, so that both fit on a phone
  Widget _addTitle(String title, Widget choice) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [Text(title), choice]));

  Widget _buildChoice<T extends Enum>(String title, String settingKey, {required T selected, required Map<T, String> options}) => _addTitle(
      title,
      SegmentedButton<T>(
          segments: [
            for (MapEntry<T, String> option in options.entries) ButtonSegment<T>(value: option.key, label: Text(option.value)),
          ],
          selected: {selected},
          onSelectionChanged: (values) => onChanged(settingKey, values.first.name)));

  Widget _buildSwitch(String title, String settingKey, bool value) =>
      SwitchListTile(title: Text(title), value: value, onChanged: (newValue) => onChanged(settingKey, newValue));
}

// The prayer times: their side, their color and what is shown with them
class WallClockPrayerTimesChoices extends _WallClockChoices {
  const WallClockPrayerTimesChoices({super.key, required super.settings, required super.onChanged});

  @override
  Widget build(BuildContext context) {
    AppLocalizations l10n = AppLocalizations.of(context)!;

    return Column(children: [
      _buildChoice(l10n.wallClockSide, WallClockSettings.sideKey,
          selected: settings.side.resolve(Directionality.of(context)),
          options: {WallClockSide.left: l10n.wallClockSideLeft, WallClockSide.right: l10n.wallClockSideRight}),
      _addTitle(
          l10n.wallClockTextColor,
          WallClockColorChoices<WallClockTextColor>(
              selected: settings.textColor,
              options: {
                for (WallClockTextColor color in WallClockTextColor.values)
                  color: (name: getTextColorName(l10n, color), gradient: LinearGradient(colors: [color.color, color.color])),
              },
              checkColor: Colors.black,
              onSelected: (color) => onChanged(WallClockSettings.textColorKey, color.name))),
      _buildSwitch(l10n.wallClockShowIqamah, WallClockSettings.showIqamahKey, settings.showIqamah),
      _buildSwitch(l10n.wallClockShowMoon, WallClockSettings.showMoonKey, settings.showMoon),
      _buildSwitch(l10n.wallClockShowHijriDate, WallClockSettings.showHijriDateKey, settings.showHijriDate),
    ]);
  }
}

// The moon and the Hijri date
class WallClockSkyChoices extends _WallClockChoices {
  const WallClockSkyChoices({super.key, required super.settings, required super.onChanged});

  @override
  Widget build(BuildContext context) {
    AppLocalizations l10n = AppLocalizations.of(context)!;

    return Column(children: [
      _buildChoice(l10n.wallClockSkyPosition, WallClockSettings.skyPositionKey,
          selected: settings.skyPosition,
          options: {WallClockSkyPosition.above: l10n.wallClockSkyAbove, WallClockSkyPosition.below: l10n.wallClockSkyBelow}),
      if (settings.showMoon)
        _buildChoice(l10n.wallClockMoonSize, WallClockSettings.moonSizeKey,
            selected: settings.moonSize,
            options: {
              WallClockMoonSize.small: l10n.wallClockSizeSmall,
              WallClockMoonSize.medium: l10n.wallClockSizeMedium,
              WallClockMoonSize.large: l10n.wallClockSizeLarge,
            }),
      _buildSwitch(l10n.wallClockShowMoon, WallClockSettings.showMoonKey, settings.showMoon),
      _buildSwitch(l10n.wallClockShowHijriDate, WallClockSettings.showHijriDateKey, settings.showHijriDate),
    ]);
  }
}
