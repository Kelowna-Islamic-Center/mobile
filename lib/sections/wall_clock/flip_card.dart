import "dart:math";

import "package:flutter/material.dart";

// One card of the flip clock. When the value changes, the top half folds down and then the bottom half lands.
class FlipCard extends StatefulWidget {
  // Shape of the card and its digits, in shares of the wall clock's width at the large size
  static const double widthUnits = 34.3;
  static const double heightUnits = 44.2;

  final String value;
  final double width;
  final Color color;
  final Color textColor;

  // Whether a new value flips into place or is simply shown
  final bool isAnimated;

  const FlipCard({
    super.key,
    required this.value,
    required this.width,
    required this.color,
    required this.textColor,
    this.isAnimated = true,
  });

  @override
  State<FlipCard> createState() => _FlipCardState();
}

class _FlipCardState extends State<FlipCard> with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 600), value: 1);
  late String _oldValue = widget.value;

  double get _unit => widget.width / FlipCard.widthUnits;
  // A little lighter than the card
  Color get _flapColor => Color.lerp(widget.color.withValues(alpha: 1), Colors.white, 0.035)!.withValues(alpha: widget.color.a);
  // Fades along with a very transparent card
  Color get _lineColor => Colors.black.withValues(alpha: min(1, widget.color.a / 0.8));

  double get _height => _unit * FlipCard.heightUnits;

  @override
  void didUpdateWidget(FlipCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value == oldWidget.value) {
      return;
    }

    _oldValue = oldWidget.value;
    if (widget.isAnimated) {
      _controller.forward(from: 0);
    } else {
      _controller.value = 1;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  // The digits of a whole card, of which each half shows its own part
  Widget _buildDigits(String value) {
    double fontSize = _unit * 35;
    return SizedBox(
        height: _height,
        child: Align(
            alignment: Alignment.topCenter,
            // The digits are 0.7 em high, this puts their middle on the split line
            child: Baseline(
                baseline: _height / 2 + fontSize * 0.35,
                baselineType: TextBaseline.alphabetic,
                child: Text(value,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                        fontFamily: "BebasNeue",
                        fontSize: fontSize,
                        fontWeight: FontWeight.normal,
                        height: 1,
                        color: widget.textColor)))));
  }

  Widget _buildHalf(String value, {required bool isTop, required Color color}) {
    Radius radius = Radius.circular(_unit * 3);
    return SizedBox(
        width: widget.width,
        height: _height / 2,
        child: ClipRRect(
            borderRadius: isTop
                ? BorderRadius.vertical(top: radius)
                : BorderRadius.vertical(bottom: radius),
            child: ColoredBox(
                color: color,
                child: OverflowBox(
                    alignment: isTop ? Alignment.topCenter : Alignment.bottomCenter,
                    minHeight: _height,
                    maxHeight: _height,
                    child: _buildDigits(value)))));
  }

  double get _perspective => 1 / (_unit * 140);

  static double _getAngle(double progress) => progress < 0.5
      ? Curves.easeIn.transform(progress * 2) * pi / 2
      : (Curves.easeOut.transform(progress * 2 - 1) - 1) * pi / 2;

  // The part of a half that the moving half doesn't cover, as both would be visible on a transparent card
  Widget _clipCovered(Widget half, double progress, {required bool isTop}) {
    double angle = _getAngle(progress).abs();
    double covered = _height / 2 * cos(angle) / (1 - _height / 2 * sin(angle) * _perspective);
    return ClipRect(clipper: _FreePartClipper(covered, isTop: isTop), child: half);
  }

  // The moving half, turned around the split line with its free edge towards the viewer
  Widget _buildFlap(double progress) {
    bool isTop = progress < 0.5;
    double angle = _getAngle(progress);

    return Align(
        alignment: isTop ? Alignment.topCenter : Alignment.bottomCenter,
        child: Transform(
            key: const ValueKey("flap"),
            alignment: isTop ? Alignment.bottomCenter : Alignment.topCenter,
            transform: Matrix4.identity()
              ..setEntry(3, 2, _perspective)
              ..rotateX(angle),
            child: _buildHalf(isTop ? _oldValue : widget.value, isTop: isTop, color: _flapColor)));
  }

  @override
  Widget build(BuildContext context) => SizedBox(
      width: widget.width,
      height: _height,
      child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            double progress = _controller.value;
            bool isFlipping = progress < 1;
            Widget top = _buildHalf(widget.value, isTop: true, color: widget.color);
            Widget bottom = _buildHalf(isFlipping ? _oldValue : widget.value, isTop: false, color: widget.color);
            return Stack(clipBehavior: Clip.none, children: [
              Align(
                  alignment: Alignment.topCenter,
                  child: progress < 0.5 ? _clipCovered(top, progress, isTop: true) : top),
              Align(
                  alignment: Alignment.bottomCenter,
                  child: isFlipping && progress >= 0.5 ? _clipCovered(bottom, progress, isTop: false) : bottom),
              if (isFlipping) _buildFlap(progress),
              Center(
                  child: Container(
                      height: max(2, _unit * 0.45), color: _lineColor)),
            ]);
          }));
}

// Leaves out the given height at the split line
class _FreePartClipper extends CustomClipper<Rect> {
  final double covered;
  final bool isTop;

  const _FreePartClipper(this.covered, {required this.isTop});

  @override
  Rect getClip(Size size) {
    double free = max(0, size.height - covered);
    return Rect.fromLTWH(0, isTop ? 0 : size.height - free, size.width, free);
  }

  @override
  bool shouldReclip(_FreePartClipper oldClipper) => covered != oldClipper.covered || isTop != oldClipper.isTop;
}
