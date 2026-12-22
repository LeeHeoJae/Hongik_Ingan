import 'dart:ui' show Rect;

import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/features/home/presentation/layouts/home_workspace_geometry.dart';
import 'package:hongik_ingan/features/home/presentation/widgets/home_attendance_density.dart';
import 'package:hongik_ingan/features/home/presentation/widgets/home_header.dart';

void main() {
  HomeWorkspaceGeometry mobile(
    double viewportHeight, {
    double mainHeight = 300,
    bool attendance = true,
    double studentCard = 52,
    bool compactHeader = false,
    double width = 358,
  }) => HomeWorkspaceGeometry.mobile(
    width: width,
    viewportHeight: viewportHeight,
    mainHeight: mainHeight,
    attendanceIsPrimary: attendance,
    textScale: 1,
    summaryHeight: 130,
    miniSummaryHeight: 54,
    studentCardHeight: studentCard,
    compactHeader: compactHeader,
  );

  test('phone space left over stays outside the cards', () {
    for (final height in [760.0, 844.0, 1000.0]) {
      final layout = mobile(height);
      expect(layout.main.height, closeTo(300, 0.001));
      expect(layout.first.height, closeTo(130, 0.001));
      expect(layout.height, height);
      expect(layout.studentCard!.top - layout.main.bottom, closeTo(10, 0.001));
      expect(layout.first.top - layout.studentCard!.bottom, closeTo(10, 0.001));
      final above = layout.headerTop - 8;
      final below = height - 12 - layout.first.bottom;
      expect(above / (above + below), closeTo(0.55, 0.001));
    }
  });

  test('a shortage shrinks the header, then the summaries, then the gaps', () {
    HomeWorkspaceGeometry shortest(
      bool Function(HomeWorkspaceGeometry) matches,
    ) {
      for (var height = 900.0; height > 300; height--) {
        final layout = mobile(height);
        if (matches(layout)) return layout;
      }
      fail('never reached');
    }

    final header = shortest((it) => it.header == HomeHeaderMetrics.compact);
    expect(header.miniSummaries, isFalse);
    expect(header.density, HomeAttendanceDensity.regular);
    final summaries = shortest((it) => it.miniSummaries);
    expect(summaries.density, HomeAttendanceDensity.regular);
    expect(summaries.main.height, 300);
    expect(summaries.first.height, 54);
    expect(summaries.height, lessThan(header.height));
    final gaps = shortest((it) => it.density != HomeAttendanceDensity.regular);
    expect(gaps.density, HomeAttendanceDensity.compact);
    expect(gaps.height, lessThan(summaries.height));
  });

  test('attendance keeps its content and scrolls the page', () {
    final layout = mobile(300);
    expect(layout.density, HomeAttendanceDensity.tight);
    expect(
      layout.main.height,
      300 - HomeAttendanceDensity.tight.heightReduction,
    );
    expect(layout.height, greaterThan(300));
  });

  test('details scroll inside the card before the page does', () {
    final fitting = mobile(700, mainHeight: 900, attendance: false);
    expect(fitting.height, 700);
    expect(fitting.first.bottom, 700 - 12);
    final extreme = mobile(300, mainHeight: 900, attendance: false);
    expect(extreme.main.height, HomeWorkspaceGeometry.minimumDetailHeight(1));
    expect(extreme.height, greaterThan(300));
  });

  test('the keyboard and a missing student card free their space', () {
    expect(mobile(900, compactHeader: true).header, HomeHeaderMetrics.compact);
    final web = mobile(844, studentCard: 0);
    expect(web.studentCard, isNull);
    expect(web.first.top - web.main.bottom, 10);
    expect(mobile(844, width: 296).header, HomeHeaderMetrics.narrow);
  });

  HomeWorkspaceGeometry large(
    double width,
    double viewportHeight, {
    double mainHeight = 240,
    bool attendance = true,
  }) => HomeWorkspaceGeometry.large(
    width: width,
    viewportHeight: viewportHeight,
    mainHeight: mainHeight,
    attendanceIsPrimary: attendance,
    textScale: 1,
    firstSummaryHeight: 180,
    secondSummaryHeight: 170,
  );

  test('the main card never moves the header or the side column', () {
    final reference = large(900, 900);
    for (final attendance in [true, false]) {
      for (final mainHeight in [120.0, 300.0, 560.0, 1200.0]) {
        final layout = large(
          900,
          900,
          mainHeight: mainHeight,
          attendance: attendance,
        );
        expect(layout.headerTop, reference.headerTop);
        expect(layout.first, reference.first);
        expect(layout.second, reference.second);
      }
    }
    expect(reference.main.width, 616);
    expect(reference.first.left - reference.main.right, 12);
  });

  test('attendance is centered beside the side column, details are not', () {
    final attendance = large(900, 900);
    final side = Rect.fromLTRB(
      attendance.first.left,
      attendance.first.top,
      attendance.second.right,
      attendance.second.bottom,
    );
    expect(attendance.main.center.dy, side.center.dy);
    expect(large(900, 900, attendance: false).main.top, side.top);
    expect(large(900, 900, mainHeight: 700).main.top, side.top);
  });

  test('portrait tablets put equal summaries below the main card', () {
    final layout = large(680, 1280);
    expect(layout.headerTop, 232);
    expect(layout.first.top - layout.main.bottom, 12);
    expect(layout.first.size, layout.second.size);
    expect(layout.second.right, layout.main.right);
  });

  test('large details fit the window and scroll inside', () {
    for (final width in [680.0, 900.0]) {
      final layout = large(width, 800, mainHeight: 2000, attendance: false);
      expect(layout.height, 800);
      expect(layout.main.bottom, lessThanOrEqualTo(800 - 24));
    }
  });
}
