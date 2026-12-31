import "package:flutter/material.dart";

import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:kelowna_islamic_center/sections/wall_clock/night_dimming.dart";
import "package:kelowna_islamic_center/sections/wall_clock/night_schedule.dart";
import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_settings.dart";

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
  final Map<T, Gradient> options;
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
  Widget build(BuildContext context) => Wrap(alignment: WrapAlignment.center, spacing: 4, runSpacing: 4, children: [
        for (MapEntry<T, Gradient> option in options.entries)
          Semantics(
              button: true,
              selected: option.key == selected,
              child: Tooltip(
                  message: AppLocalizations.of(context)!.colorName(option.key.name),
                  child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => onSelected(option.key),
                      child: Container(
                          width: 48,
                          height: 48,
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: option.key == selected ? Colors.white : Colors.transparent, width: 2)),
                          child: DecoratedBox(
                              decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(9),
                                  // For the colors that are as dark as the panel
                                  border: Border.all(color: Colors.white30),
                                  gradient: option.value),
                              child: option.key == selected ? Icon(Icons.check_rounded, color: checkColor) : null))))),
      ]);
}

LinearGradient getPlainGradient(Color color) => LinearGradient(colors: [color, color]);

// Row to set a transparency or the like in percent, also for the settings page
class TransparencyTile extends StatefulWidget {
  static const int _step = 5;

  final Widget? leading;
  final String title;
  final int value;
  final int min;
  final int max;
  final bool enabled;
  final VoidCallback? onChangeStart;
  final ValueChanged<int> onChanged;
  final VoidCallback? onChangeEnd;

  const TransparencyTile({
    super.key,
    this.leading,
    required this.title,
    required this.value,
    this.min = 0,
    required this.max,
    this.enabled = true,
    this.onChangeStart,
    required this.onChanged,
    this.onChangeEnd,
  });

  @override
  State<TransparencyTile> createState() => _TransparencyTileState();
}

class _TransparencyTileState extends State<TransparencyTile> {
  // While it is dragged, as the new value takes a moment to be saved
  int? dragged;

  @override
  Widget build(BuildContext context) {
    int value = dragged ?? widget.value;

    return ListTile(
        enabled: widget.enabled,
        leading: widget.leading,
        title: Row(spacing: 16, children: [
          Expanded(child: Text(widget.title)),
          ExcludeSemantics(child: Text("$value%", textDirection: TextDirection.ltr)),
        ]),
        subtitle: Semantics(
            label: widget.title,
            child: Slider(
                value: value.toDouble(),
                min: widget.min.toDouble(),
                max: widget.max.toDouble(),
                divisions: (widget.max - widget.min) ~/ TransparencyTile._step,
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
                semanticFormatterCallback: (value) => "${value.round()}%",
                onChanged: widget.enabled
                    ? (newValue) {
                        setState(() => dragged = newValue.round());
                        widget.onChanged(newValue.round());
                      }
                    : null,
                onChangeStart: (value) => widget.onChangeStart?.call(),
                onChangeEnd: (value) {
                  setState(() => dragged = null);
                  widget.onChangeEnd?.call();
                })));
  }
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
          // The check mark would leave too little room for the longer names
          showSelectedIcon: options.length < 4,
          selected: {selected},
          onSelectionChanged: (values) => onChanged(settingKey, values.first.name)));

  Widget _buildTextColors(String title, String settingKey, WallClockTextColor selected) => _addTitle(
      title,
      WallClockColorChoices<WallClockTextColor>(
          selected: selected,
          options: {for (WallClockTextColor color in WallClockTextColor.values) color: getPlainGradient(color.color)},
          checkColor: Colors.black,
          onSelected: (color) => onChanged(settingKey, color.name)));

  Widget _buildSwitch(String title, String settingKey, bool value) =>
      SwitchListTile(title: Text(title), value: value, onChanged: (newValue) => onChanged(settingKey, newValue));
}

// The flip clock
class WallClockClockChoices extends _WallClockChoices {
  const WallClockClockChoices({super.key, required super.settings, required super.onChanged});

  @override
  Widget build(BuildContext context) {
    AppLocalizations l10n = AppLocalizations.of(context)!;

    return Column(children: [
      _buildChoice(l10n.wallClockSize, WallClockSettings.sizeKey,
          selected: settings.size,
          options: {
            WallClockSize.small: l10n.wallClockSizeSmall,
            WallClockSize.medium: l10n.wallClockSizeMedium,
            WallClockSize.large: l10n.wallClockSizeLarge,
          }),
      _buildTextColors(l10n.wallClockClockTextColor, WallClockSettings.clockTextColorKey, settings.clockTextColor),
      _addTitle(
          l10n.wallClockCardColor,
          WallClockColorChoices<WallClockCardColor>(
              selected: settings.cardColor,
              options: {for (WallClockCardColor color in WallClockCardColor.values) color: getPlainGradient(color.color)},
              onSelected: (color) => onChanged(WallClockSettings.cardColorKey, color.name))),
      TransparencyTile(
          title: l10n.wallClockCardTransparency,
          value: settings.cardTransparency,
          max: WallClockSettings.maxCardTransparency,
          onChanged: (value) => onChanged(WallClockSettings.cardTransparencyKey, value)),
      _buildSwitch(l10n.wallClockShowSeconds, WallClockSettings.showSecondsKey, settings.showSeconds),
      _buildSwitch(l10n.wallClockShowDate, WallClockSettings.showDateKey, settings.showDate),
      _buildChoice(l10n.wallClockNight, WallClockSettings.nightModeKey,
          selected: settings.night.mode,
          options: {
            NightMode.off: l10n.wallClockNightOff,
            NightMode.hours: l10n.wallClockNightHours,
            NightMode.prayers: l10n.wallClockNightPrayers,
          }),
      if (settings.night.mode != NightMode.off)
        NightDarknessTile(
            title: l10n.wallClockNightDarkness,
            value: settings.nightDarkness,
            onChanged: (value) => onChanged(WallClockSettings.nightDarknessKey, value)),
    ]);
  }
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
      _buildTextColors(l10n.wallClockTextColor, WallClockSettings.textColorKey, settings.textColor),
      TransparencyTile(
          title: l10n.wallClockTimesTransparency,
          value: settings.timesTransparency,
          max: WallClockSettings.maxTimesTransparency,
          onChanged: (value) => onChanged(WallClockSettings.timesTransparencyKey, value)),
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
      if (settings.showMoon || settings.showHijriDate)
        _buildChoice(l10n.wallClockMoonSize, WallClockSettings.moonSizeKey,
            selected: settings.moonSize,
            options: {
              WallClockMoonSize.small: l10n.wallClockSizeSmall,
              WallClockMoonSize.medium: l10n.wallClockSizeMedium,
              WallClockMoonSize.large: l10n.wallClockSizeLarge,
              WallClockMoonSize.extraLarge: l10n.wallClockSizeExtraLarge,
            }),
      _buildSwitch(l10n.wallClockShowMoon, WallClockSettings.showMoonKey, settings.showMoon),
      _buildSwitch(l10n.wallClockShowHijriDate, WallClockSettings.showHijriDateKey, settings.showHijriDate),
    ]);
  }
}
