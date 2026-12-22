import 'package:flutter/widgets.dart';

enum HomeAttendanceDensity {
  regular(12, 8),
  compact(10, 6),
  tight(8, 4);

  const HomeAttendanceDensity(this.verticalPadding, this.headingGap);

  final double verticalPadding;
  final double headingGap;

  double get sectionGap => switch (this) {
    regular => 8,
    compact => 6,
    tight => 4,
  };

  double get contentGap => switch (this) {
    regular => 8,
    compact => 6,
    tight => 4,
  };

  double get itemGap => switch (this) {
    regular => 4,
    compact => 2,
    tight => 0,
  };

  double get heightReduction =>
      2 * (regular.verticalPadding - verticalPadding) +
      regular.headingGap -
      headingGap;
}

/// Inner padding shared by the three service panels.
EdgeInsets homePanelPadding(
  BuildContext context, [
  HomeAttendanceDensity density = HomeAttendanceDensity.regular,
]) => MediaQuery.sizeOf(context).width < 600
    ? EdgeInsets.fromLTRB(
        14,
        density.verticalPadding,
        14,
        density.verticalPadding + 2,
      )
    : const EdgeInsets.fromLTRB(18, 14, 18, 16);

class HomeAttendanceDensityScope extends InheritedWidget {
  const HomeAttendanceDensityScope({
    super.key,
    required this.density,
    required super.child,
  });

  final HomeAttendanceDensity density;

  static HomeAttendanceDensity of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<HomeAttendanceDensityScope>()
          ?.density ??
      HomeAttendanceDensity.regular;

  @override
  bool updateShouldNotify(HomeAttendanceDensityScope oldWidget) =>
      density != oldWidget.density;
}
