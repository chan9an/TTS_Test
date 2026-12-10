import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

abstract final class AppMotion {
  /// Used where a spring can't drive the motion (such as `animateTo` on a
  /// scroll view, or implicit widgets).
  static const Curve fallbackCurve = Curves.easeOutCubic;
}

/// Scales its child to 0.97 while pressed and springs back on release, using
/// the M3 standard fast spatial spring. It snaps without animating when the
/// system disables animations.
class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.child});

  static const double pressedScale = 0.97;

  final Widget child;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> with SingleTickerProviderStateMixin {
  late final AnimationController _scale = AnimationController.unbounded(vsync: this, value: 1);

  void _springTo(double target) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _scale.value = target;
      return;
    }
    _scale.animateWith(SpringSimulation(Springs.standardFastSpatial, _scale.value, target, _scale.velocity));
  }

  @override
  void dispose() {
    _scale.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => _springTo(PressScale.pressedScale),
        onPointerUp: (_) => _springTo(1),
        onPointerCancel: (_) => _springTo(1),
        child: ScaleTransition(scale: _scale, child: widget.child),
      );
}
