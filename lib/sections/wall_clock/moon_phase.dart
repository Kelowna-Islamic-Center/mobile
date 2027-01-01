import "dart:math";

import "package:flutter/material.dart";

import "package:kelowna_islamic_center/l10n/app_localizations.dart";

class MoonPhase {
  // Kept for half a day before and after the exact moment, the phases in between last about a week
  static const double _mainPhaseDegrees = 6.1;

  // 0 at new moon, 90 at first quarter, 180 at full moon and 270 at last quarter
  final double degrees;

  const MoonPhase(this.degrees);

  // Good to about half a degree, or an hour. Formula 48.4 of Jean Meeus, "Astronomical Algorithms".
  factory MoonPhase.at(DateTime time) {
    double centuries = time.difference(DateTime.utc(2000, 1, 1, 12)).inSeconds / (36525 * Duration.secondsPerDay);
    double elongation = _radians(297.8501921 + 445267.1114034 * centuries);
    double sunAnomaly = _radians(357.5291092 + 35999.0502909 * centuries);
    double moonAnomaly = _radians(134.9633964 + 477198.8675055 * centuries);
    double degrees = elongation * 180 / pi +
        6.289 * sin(moonAnomaly) -
        2.100 * sin(sunAnomaly) +
        1.274 * sin(2 * elongation - moonAnomaly) +
        0.658 * sin(2 * elongation) +
        0.214 * sin(2 * moonAnomaly) +
        0.110 * sin(elongation);
    return MoonPhase(degrees % 360);
  }

  static double _radians(double degrees) => (degrees % 360) * pi / 180;

  // Share of the visible side that is lit
  double get illumination => (1 - cos(degrees * pi / 180)) / 2;

  String getName(AppLocalizations l10n) {
    int quarter = (degrees / 90).round();
    if ((degrees - quarter * 90).abs() <= _mainPhaseDegrees) {
      return [l10n.moonNew, l10n.moonFirstQuarter, l10n.moonFull, l10n.moonLastQuarter][quarter % 4];
    }
    return [l10n.moonWaxingCrescent, l10n.moonWaxingGibbous, l10n.moonWaningGibbous, l10n.moonWaningCrescent][degrees ~/ 90];
  }
}

// A photo of the full moon with the shadow of the given phase, as seen from the northern half of the earth.
class MoonPicture extends StatelessWidget {
  final MoonPhase phase;
  final double size;

  const MoonPicture({super.key, required this.phase, required this.size});

  @override
  Widget build(BuildContext context) => SizedBox.square(
      dimension: size,
      child: ClipOval(
          child: CustomPaint(
              foregroundPainter: _MoonShadowPainter(phase.degrees),
              // NASA's Scientific Visualization Studio, https://svs.gsfc.nasa.gov/5187
              child: const Image(
                  image: AssetImage("assets/images/moon.jpg"),
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.medium,
                  excludeFromSemantics: true))));
}

class _MoonShadowPainter extends CustomPainter {
  final double degrees;

  const _MoonShadowPainter(this.degrees);

  @override
  void paint(Canvas canvas, Size size) {
    double radius = size.width / 2;
    canvas.translate(radius, radius);
    // The waning moon is the mirror image of the waxing one, whose shadow is on the left
    bool isWaning = degrees > 180;
    if (isWaning) {
      canvas.scale(-1, 1);
    }

    // Where the shadow ends in the middle of the disc: at the right edge for a new moon, at the left edge for a full moon
    double end = radius * cos((isWaning ? 360 - degrees : degrees) * pi / 180);
    // Wider than the disc on the outside, so that the soft edge is only seen where the light begins
    double outside = radius * 1.1;
    Path shadow = Path()
      ..moveTo(0, -radius)
      ..lineTo(0, -outside)
      ..lineTo(-outside, -outside)
      ..lineTo(-outside, outside)
      ..lineTo(0, outside)
      ..lineTo(0, radius)
      ..arcTo(Rect.fromCenter(center: Offset.zero, width: max(end.abs(), 0.01) * 2, height: radius * 2),
          pi / 2, end > 0 ? -pi : pi, false)
      ..close();
    canvas.drawPath(
        shadow,
        Paint()
          // The dark side stays just visible
          ..color = const Color(0xE6000000)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius * 0.025));
  }

  @override
  bool shouldRepaint(_MoonShadowPainter oldDelegate) => oldDelegate.degrees != degrees;
}
