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

  // Whether a new value flips into place or is simply shown
  final bool isAnimated;

  const FlipCard({
    super.key,
    required this.value,
    required this.width,
    required this.color,
    this.isAnimated = true,
  });

  @override
  State<FlipCard> createState() => _FlipCardState();
}

class _FlipCardState extends State<FlipCard> with SingleTickerProviderStateMixin {
  static const Color _flapColor = Color(0xFF2A2A2A);

  late final AnimationController _controller =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 600), value: 1);
  late String _oldValue = widget.value;

  double get _unit => widget.width / FlipCard.widthUnits;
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
                        color: const Color(0xFFC9C9C9))))));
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

  // The moving half, turned around the split line with its free edge towards the viewer
  Widget _buildFlap(double progress) {
    bool isTop = progress < 0.5;
    double angle = isTop
        ? Curves.easeIn.transform(progress * 2) * pi / 2
        : (Curves.easeOut.transform(progress * 2 - 1) - 1) * pi / 2;

    return Align(
        alignment: isTop ? Alignment.topCenter : Alignment.bottomCenter,
        child: Transform(
            key: const ValueKey("flap"),
            alignment: isTop ? Alignment.bottomCenter : Alignment.topCenter,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 1 / (_unit * 140))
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
            bool isFlipping = _controller.value < 1;
            return Stack(clipBehavior: Clip.none, children: [
              Align(
                  alignment: Alignment.topCenter,
                  child: _buildHalf(widget.value, isTop: true, color: widget.color)),
              Align(
                  alignment: Alignment.bottomCenter,
                  child: _buildHalf(isFlipping ? _oldValue : widget.value, isTop: false, color: widget.color)),
              if (isFlipping) _buildFlap(_controller.value),
              Center(
                  child: Container(
                      height: max(2, _unit * 0.45), color: Colors.black)),
            ]);
          }));
}
