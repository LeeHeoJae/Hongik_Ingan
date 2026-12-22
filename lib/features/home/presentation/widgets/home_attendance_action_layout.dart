import 'package:material_ui/material_ui.dart';

import 'home_attendance_density.dart';

/// The heading is outside the information column but part of the button's card.
class HomeAttendanceActionScope extends InheritedWidget {
  const HomeAttendanceActionScope({
    super.key,
    required this.bodyTop,
    required this.bottomPadding,
    required super.child,
  });

  final double bodyTop;
  final double bottomPadding;

  static double bodyTopOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<HomeAttendanceActionScope>()
          ?.bodyTop ??
      0;

  static double bottomPaddingOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<HomeAttendanceActionScope>()
          ?.bottomPadding ??
      0;

  @override
  bool updateShouldNotify(HomeAttendanceActionScope oldWidget) =>
      bodyTop != oldWidget.bodyTop || bottomPadding != oldWidget.bottomPadding;
}

class HomeAttendanceCardScope extends InheritedWidget {
  const HomeAttendanceCardScope({
    super.key,
    required this.height,
    required super.child,
  });

  final double height;

  static double? heightOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<HomeAttendanceCardScope>()
      ?.height;

  @override
  bool updateShouldNotify(HomeAttendanceCardScope oldWidget) =>
      height != oldWidget.height;
}

/// Puts the action below the content, or beside it on a wide enough card.
class HomeAttendanceActionLayout extends StatelessWidget {
  const HomeAttendanceActionLayout({
    super.key,
    required this.content,
    required this.action,
    this.footer,
  });

  final Widget content;
  final Widget action;

  /// Full-width content between a stacked action and [content].
  final Widget? footer;

  static const _actionWidth = 184.0;

  /// Follows the card, not the screen, so tablets in portrait use it too.
  static bool usesSideAction(BuildContext context, double width) =>
      MediaQuery.sizeOf(context).width >= 600 &&
      width >= 480 &&
      MediaQuery.textScalerOf(context).scale(14) <= 19;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final beside = usesSideAction(context, constraints.maxWidth);
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (beside)
            Row(
              children: [
                Expanded(child: content),
                const SizedBox(width: 20),
                SizedBox(width: _actionWidth, child: action),
              ],
            )
          else
            content,
          ?footer,
          if (!beside) ...[
            SizedBox(height: HomeAttendanceDensityScope.of(context).contentGap),
            action,
          ],
        ],
      );
    },
  );
}
