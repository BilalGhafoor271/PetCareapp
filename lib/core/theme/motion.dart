import 'package:flutter/widgets.dart';

/// Motion tokens from the design system ("Motion" card).
class PPMotion {
  PPMotion._();

  /// Tap feedback · 150 ms · scale 0.96
  static const tap = Duration(milliseconds: 150);
  static const tapScale = 0.96;

  /// Cards enter · 450–550 ms · rise 12 px · 80 ms stagger
  static const enter = Duration(milliseconds: 520);
  static const stagger = Duration(milliseconds: 80);
  static const rise = 12.0;

  /// Selection · 180 ms spring, slight overshoot
  static const select = Duration(milliseconds: 180);
  static const spring = Cubic(0.34, 1.4, 0.64, 1);

  /// Sliding thumbs (segmented control, tab pill)
  static const slide = Duration(milliseconds: 500);
  static const slideCurve = Cubic(0.34, 1.18, 0.64, 1);

  /// Ring and charts · 1.6 s draw, first view only
  static const draw = Duration(milliseconds: 1600);
  static const drawCurve = Cubic(0.3, 0.8, 0.2, 1);

  static const standard = Cubic(0.2, 0.8, 0.2, 1);

  /// Reduce Motion: decorative motion off, states still change.
  static bool reduced(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;
}
