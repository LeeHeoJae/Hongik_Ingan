import 'dart:math' as math;
import 'dart:ui' show Rect;

import '../widgets/home_attendance_density.dart';
import '../widgets/home_header.dart';

/// Where the header, the main card and the auxiliary cards go.
///
/// The main card is as tall as its content. Space left over stays outside the
/// cards, and a shortage takes from the header and the summaries first.
class HomeWorkspaceGeometry {
  const HomeWorkspaceGeometry._({
    required this.header,
    required this.headerTop,
    required this.main,
    required this.first,
    required this.second,
    required this.height,
    this.studentCard,
    this.miniSummaries = false,
    this.density = HomeAttendanceDensity.regular,
  });

  /// Main card, student card button and two summaries stacked near the thumb.
  factory HomeWorkspaceGeometry.mobile({
    required double width,
    required double viewportHeight,
    required double mainHeight,
    required bool attendanceIsPrimary,
    required double textScale,
    required double summaryHeight,
    required double miniSummaryHeight,
    double studentCardHeight = 0,
    bool compactHeader = false,
    double Function(HomeAttendanceDensity)? attendanceHeightReduction,
  }) {
    const top = 8.0;
    const bottom = 12.0;
    const gap = 10.0;
    const summaryGap = 12.0;
    final regularHeader = width < 320
        ? HomeHeaderMetrics.narrow
        : HomeHeaderMetrics.mobile;
    final studentCardExtent = studentCardHeight == 0
        ? 0.0
        : studentCardHeight + gap;
    double reduction(HomeAttendanceDensity density) => attendanceIsPrimary
        ? attendanceHeightReduction?.call(density) ?? density.heightReduction
        : 0;

    // Try the roomiest arrangement first. Only the last ones touch the content.
    final candidates = [
      if (!compactHeader) (regularHeader, false, HomeAttendanceDensity.regular),
      (HomeHeaderMetrics.compact, false, HomeAttendanceDensity.regular),
      (HomeHeaderMetrics.compact, true, HomeAttendanceDensity.regular),
      if (attendanceIsPrimary) ...[
        (HomeHeaderMetrics.compact, true, HomeAttendanceDensity.compact),
        (HomeHeaderMetrics.compact, true, HomeAttendanceDensity.tight),
      ],
    ];
    late HomeHeaderMetrics header;
    late bool mini;
    late HomeAttendanceDensity density;
    var chrome = 0.0;
    var main = 0.0;
    for (final candidate in candidates) {
      (header, mini, density) = candidate;
      main = math.max(0, mainHeight - reduction(density));
      chrome =
          top +
          header.height +
          header.gapBelow +
          studentCardExtent +
          gap +
          (mini ? miniSummaryHeight : summaryHeight) +
          bottom;
      if (chrome + main <= viewportHeight) break;
    }
    if (!attendanceIsPrimary && chrome + main > viewportHeight) {
      // Menus and seats scroll inside the card so the header stays in reach.
      main = math.min(
        main,
        math.max(minimumDetailHeight(textScale), viewportHeight - chrome),
      );
    }
    final auxHeight = mini ? miniSummaryHeight : summaryHeight;
    final spare = math.max(0.0, viewportHeight - chrome - main);
    final headerTop = top + spare * 0.55;
    final mainTop = headerTop + header.height + header.gapBelow;
    final auxTop = mainTop + main + gap + studentCardExtent;
    final auxWidth = (width - summaryGap) / 2;
    return HomeWorkspaceGeometry._(
      header: header,
      headerTop: headerTop,
      main: Rect.fromLTWH(0, mainTop, width, main),
      studentCard: studentCardHeight == 0
          ? null
          : Rect.fromLTWH(0, mainTop + main + gap, width, studentCardHeight),
      first: Rect.fromLTWH(0, auxTop, auxWidth, auxHeight),
      second: Rect.fromLTWH(auxWidth + summaryGap, auxTop, auxWidth, auxHeight),
      height: math.max(viewportHeight, chrome + main),
      miniSummaries: mini,
      density: density,
    );
  }

  /// Header centered above the cards. The side column never follows the main
  /// card's height, so opening another menu leaves it where it was.
  factory HomeWorkspaceGeometry.large({
    required double width,
    required double viewportHeight,
    required double mainHeight,
    required bool attendanceIsPrimary,
    required double textScale,
    required double firstSummaryHeight,
    required double secondSummaryHeight,
    bool compactHeader = false,
  }) {
    const bottom = 24.0;
    const gap = cardGap;
    final wide = usesSideColumn(width);
    final header = compactHeader || viewportHeight < 600
        ? HomeHeaderMetrics.compact
        : wide
        ? HomeHeaderMetrics.wide
        : HomeHeaderMetrics.stacked;
    final sideHeight = firstSummaryHeight + gap + secondSummaryHeight;
    final auxHeight = math.max(firstSummaryHeight, secondSummaryHeight);

    var headerTop = (viewportHeight * 0.34 - 188).clamp(16.0, 232.0);
    var headerGap = header.gapBelow;
    var content = wide ? sideHeight : mainHeight + gap + auxHeight;
    var shortage =
        headerTop +
        header.height +
        headerGap +
        content +
        bottom -
        viewportHeight;
    if (shortage > 0) {
      final fromTop = math.min(shortage, headerTop - 16);
      headerTop -= fromTop;
      shortage -= fromTop;
      headerGap -= math.min(shortage, math.max(0, headerGap - 16));
    }
    final cardsTop = headerTop + header.height + headerGap;

    var main = mainHeight;
    if (!attendanceIsPrimary) {
      main = math.min(
        main,
        math.max(
          minimumDetailHeight(textScale),
          viewportHeight - cardsTop - bottom - (wide ? 0 : gap + auxHeight),
        ),
      );
    }
    if (wide) {
      final mainWidth = mainWidthFor(width);
      final mainTop =
          cardsTop +
          (attendanceIsPrimary ? math.max(0.0, (sideHeight - main) / 2) : 0);
      return HomeWorkspaceGeometry._(
        header: header,
        headerTop: headerTop,
        main: Rect.fromLTWH(0, mainTop, mainWidth, main),
        first: Rect.fromLTWH(
          mainWidth + gap,
          cardsTop,
          sideWidth,
          firstSummaryHeight,
        ),
        second: Rect.fromLTWH(
          mainWidth + gap,
          cardsTop + firstSummaryHeight + gap,
          sideWidth,
          secondSummaryHeight,
        ),
        height: math.max(
          viewportHeight,
          math.max(mainTop + main, cardsTop + sideHeight) + bottom,
        ),
      );
    }
    content = main + gap + auxHeight;
    final auxWidth = (width - gap) / 2;
    final auxTop = cardsTop + main + gap;
    return HomeWorkspaceGeometry._(
      header: header,
      headerTop: headerTop,
      main: Rect.fromLTWH(0, cardsTop, width, main),
      first: Rect.fromLTWH(0, auxTop, auxWidth, auxHeight),
      second: Rect.fromLTWH(auxWidth + gap, auxTop, auxWidth, auxHeight),
      height: math.max(viewportHeight, cardsTop + content + bottom),
    );
  }

  /// Shows a shorter main card without moving anything around it.
  HomeWorkspaceGeometry withMainHeight(double value) => HomeWorkspaceGeometry._(
    header: header,
    headerTop: headerTop,
    main: Rect.fromLTWH(
      main.left,
      main.top,
      main.width,
      math.min(main.height, value),
    ),
    studentCard: studentCard,
    first: first,
    second: second,
    height: height,
    miniSummaries: miniSummaries,
    density: density,
  );

  static const cardGap = 12.0;
  static const sideWidth = 272.0;

  /// Below this the main card would be too narrow beside the side column.
  static bool usesSideColumn(double width) => width >= 880;

  static double mainWidthFor(double width) =>
      usesSideColumn(width) ? width - sideWidth - cardGap : width;

  /// Widest the page grows: two columns, or one readable column.
  static double maximumWidthFor(double available) =>
      usesSideColumn(available) ? 900 : 680;

  /// Enough of a scrolling card to be useful on a very short screen.
  static double minimumDetailHeight(double textScale) =>
      180.0 + math.max(0.0, textScale - 1) * 80;

  final HomeHeaderMetrics header;
  final double headerTop;
  final Rect main;
  final Rect? studentCard;
  final Rect first;
  final Rect second;
  final double height;
  final bool miniSummaries;
  final HomeAttendanceDensity density;
}
