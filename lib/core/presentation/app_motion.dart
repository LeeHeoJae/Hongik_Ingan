import 'package:flutter/animation.dart';

/// Shared timing for content changes and coordinated home layout transitions.
abstract final class AppMotion {
  static const contentDuration = Duration(milliseconds: 220);
  static const layoutDuration = Duration(milliseconds: 320);

  /// Short enough for quick day/building browsing while staying readable.
  static const resizeDuration = Duration(milliseconds: 300);

  /// Fast initial response with a gentle landing for direct user actions.
  static const snappyEaseOut = Cubic(0.22, 1, 0.36, 1);

  static const layoutIncomingCurve = Interval(
    0.2,
    0.7,
    curve: Curves.easeInOutCubic,
  );
  static const layoutOutgoingCurve = Interval(
    0,
    0.35,
    curve: Curves.easeOutCubic,
  );

  // AnimatedSwitcher reverses its outgoing animation from 1 to 0.
  static const layoutSwitchOutCurve = Interval(
    0.65,
    1,
    curve: Curves.easeInCubic,
  );
}
