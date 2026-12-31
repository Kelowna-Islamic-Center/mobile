import "dart:async";

import "package:flutter/material.dart";

import "package:kelowna_islamic_center/sections/wall_clock/wall_clock_panel.dart";
import "package:kelowna_islamic_center/services/screen_dimmer.dart";

// The black layer of ScreenDimmer on top of every page. Must stay below the stop button.
class DimmingLayer extends StatelessWidget {
  final Widget child;

  const DimmingLayer({super.key, required this.child});

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        child,
        IgnorePointer(
            child: ValueListenableBuilder<int>(
                valueListenable: ScreenDimmer.darkness,
                builder: (context, darkness, _) => AnimatedOpacity(
                    opacity: ScreenDimmer.getLayerOpacity(darkness),
                    duration: const Duration(milliseconds: 300),
                    child: const ColoredBox(color: Colors.black)))),
      ]);
}

// Row to set how dark the night is, on the settings page and on the wall clock. Shows it while the slider moves and a moment longer.
class NightDarknessTile extends StatefulWidget {
  static const Duration _previewTime = Duration(seconds: 2);

  final Widget? leading;
  final String title;
  final int value;
  final bool enabled;
  final ValueChanged<int> onChanged;

  const NightDarknessTile({
    super.key,
    this.leading,
    required this.title,
    required this.value,
    this.enabled = true,
    required this.onChanged,
  });

  @override
  State<NightDarknessTile> createState() => _NightDarknessTileState();
}

class _NightDarknessTileState extends State<NightDarknessTile> {
  bool isDragged = false;
  Timer? timer;

  @override
  void dispose() {
    _endPreview();
    super.dispose();
  }

  void _endPreview() {
    timer?.cancel();
    ScreenDimmer.setPreview(null);
  }

  // Not while a finger holds the slider still
  void _endPreviewSoon() {
    timer?.cancel();
    timer = isDragged ? null : Timer(NightDarknessTile._previewTime, _endPreview);
  }

  @override
  Widget build(BuildContext context) => TransparencyTile(
      leading: widget.leading,
      title: widget.title,
      value: widget.value,
      min: ScreenDimmer.minDarkness,
      max: ScreenDimmer.maxDarkness,
      enabled: widget.enabled,
      onChangeStart: () => isDragged = true,
      onChanged: (value) {
        ScreenDimmer.setPreview(value);
        _endPreviewSoon();
        widget.onChanged(value);
      },
      onChangeEnd: () {
        isDragged = false;
        _endPreviewSoon();
      });
}
