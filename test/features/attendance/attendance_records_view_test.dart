import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_content_fade.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_segmented_selector.dart';
import 'package:hongik_ingan/core/presentation/widgets/compact_warning_icon.dart';
import 'package:hongik_ingan/core/presentation/widgets/content_loading_skeleton.dart';
import 'package:hongik_ingan/core/navigation/modal_navigation.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/core/theme/theme.dart';
import 'package:hongik_ingan/core/time/campus_clock.dart';
import 'package:hongik_ingan/core/network/school_transport.dart';
import 'package:hongik_ingan/features/attendance/application/attendance_controller.dart';
import 'package:hongik_ingan/features/attendance/application/attendance_history_provider.dart';
import 'package:hongik_ingan/features/attendance/application/attendance_overview_provider.dart';
import 'package:hongik_ingan/features/attendance/data/attendance_history_repository.dart';
import 'package:hongik_ingan/features/attendance/data/attendance_overview_service.dart';
import 'package:hongik_ingan/features/attendance/domain/attendance_overview.dart';
import 'package:hongik_ingan/features/attendance/domain/attendance_request_record.dart';
import 'package:hongik_ingan/features/attendance/presentation/attendance_records_view.dart';
import 'package:hongik_ingan/features/attendance/presentation/attendance_history_view.dart';
import 'package:hongik_ingan/features/attendance/presentation/school_attendance_table.dart';
import 'package:hongik_ingan/features/auth/application/session_controller.dart';

import '../../support/load_app_fonts.dart';
import 'attendance_overview_test.dart' show testCourse, publishedHtml;

const privateCourse = AttendanceCourse(
  key: AttendanceCourseKey(
    year: '2026',
    semester: '2',
    courseCode: '654321',
    section: '1',
  ),
  name: '비공개 테스트 과목',
  category: '학부',
);
const _output = String.fromEnvironment('ATTENDANCE_RECORDS_REVIEW_OUTPUT');

void main() {
  for (final width in [390.0, 1440.0]) {
    for (final reduced in [false, true]) {
      testWidgets('records route respects reduced motion $width $reduced', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(_subject(_Service(), reducedMotion: reduced));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(AttendanceRecordsButton));
        await tester.pump();
        final route = ModalRoute.of(
          tester.element(find.byType(AttendanceRecordsView)),
        )!;
        if (reduced) {
          expect(route.animation!.value, 1);
        } else {
          expect(route.animation!.value, lessThan(1));
        }
        await tester.pumpAndSettle();
        route.navigator!.pop();
        await tester.pump();
        await tester.pump();
        expect(
          find.byType(AttendanceRecordsView),
          reduced ? findsNothing : findsOneWidget,
        );
        await tester.pumpAndSettle();
        expect(find.byType(AttendanceRecordsView), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }
  setUpAll(() async {
    await loadAppFonts();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  for (final scenario in [
    (name: 'mobile', size: const Size(390, 844), scale: 1.0, dark: false),
    (name: 'mobile-dark', size: const Size(390, 844), scale: 1.0, dark: true),
    (name: 'large-text', size: const Size(320, 480), scale: 2.0, dark: false),
    (name: 'desktop', size: const Size(1440, 900), scale: 1.0, dark: false),
  ]) {
    testWidgets('school and requests flow at ${scenario.name}', (tester) async {
      tester.view.physicalSize = scenario.size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final service = _Service();
      final boundary = GlobalKey();
      await tester.pumpWidget(
        _subject(
          service,
          boundary: boundary,
          scale: scenario.scale,
          dark: scenario.dark,
        ),
      );
      await tester.tap(find.byKey(const ValueKey('attendance-history-button')));
      await tester.pumpAndSettle();
      expect(service.courseReads, 1);
      expect(service.detailReads, 2);
      final course = find.textContaining(
        '2026년 2학기 · ${testCourse.codeLabel} · 지각 1',
      );
      expect(course, findsOneWidget);
      final late =
          (tester.widget<Text>(course).textSpan! as TextSpan).children!.last;
      expect(late.toPlainText(), '지각 1');
      expect(
        late.style!.color,
        (scenario.dark ? HongikPalette.dark : HongikPalette.light).warning,
      );
      expect(find.textContaining('결석'), findsNothing);
      expect(find.textContaining('출결표 비공개'), findsOneWidget);
      await _capture(tester, boundary, '${scenario.name}-courses');
      await tester.tap(
        find.byKey(ValueKey('attendance-course-${testCourse.key.id}')),
      );
      await tester.pumpAndSettle();
      expect(find.text('미입력'), findsOneWidget);
      expect(find.text('출석'), findsOneWidget);
      await _capture(tester, boundary, '${scenario.name}-published');
      final tableScroll = find.byKey(
        PageStorageKey('attendance-detail-${testCourse.key.id}'),
      );
      final entryOffset = tester
          .widget<SingleChildScrollView>(tableScroll)
          .controller!
          .offset;
      await tester.drag(tableScroll, const Offset(0, -180));
      await tester.pumpAndSettle();
      final offset = tester
          .widget<SingleChildScrollView>(tableScroll)
          .controller!
          .offset;
      final horizontal = find.byKey(
        const PageStorageKey('attendance-table-horizontal'),
      );
      final heading = find.byKey(const ValueKey('attendance-table-heading'));
      await tester.drag(heading, const Offset(-120, 0));
      await tester.pumpAndSettle();
      final horizontalOffset = tester
          .widget<SingleChildScrollView>(horizontal)
          .controller!
          .offset;
      await tester.tap(find.text('요청 기록'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('학교 출결'));
      await tester.pumpAndSettle();
      expect(find.text('새로운 서버 표시'), findsOneWidget);
      expect(service.detailReads, 2);
      expect(
        tester.widget<SingleChildScrollView>(tableScroll).controller!.offset,
        offset,
      );
      expect(
        tester.widget<SingleChildScrollView>(horizontal).controller!.offset,
        horizontalOffset,
      );
      await tester.tap(find.bySemanticsLabel('과목 목록'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(ValueKey('attendance-course-${testCourse.key.id}')),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<SingleChildScrollView>(tableScroll).controller!.offset,
        closeTo(entryOffset, 0.01),
      );
      expect(
        tester.widget<SingleChildScrollView>(horizontal).controller!.offset,
        closeTo(horizontalOffset, 0.01),
      );
      expect(
        tester.widget<SingleChildScrollView>(heading).controller!.offset,
        closeTo(horizontalOffset, 0.01),
      );
      await tester.tap(find.bySemanticsLabel('과목 목록'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(privateCourse.name));
      await tester.tap(find.text(privateCourse.name));
      await tester.pumpAndSettle();
      expect(find.text('학교에서 출결표를 공개하지 않았어요'), findsOneWidget);
      await _capture(tester, boundary, '${scenario.name}-private');
      final action = find.text('이 과목의 요청 기록 보기');
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('이 과목의 서버 응답'),
        120,
        scrollable: find
            .descendant(
              of: find.byType(AttendanceHistoryView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('이 과목의 서버 응답'), findsOneWidget);
      expect(find.text('이전 기록'), findsNothing);
      expect(find.textContaining('이 과목의 요청이에요'), findsNothing);
      expect(find.textContaining('${privateCourse.name}\n'), findsNothing);
      await _capture(tester, boundary, '${scenario.name}-requests');
      await tester.tap(find.text('전체 요청 기록'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('이전 기록'),
        180,
        scrollable: find
            .descendant(
              of: find.byType(AttendanceHistoryView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('이전 기록'), findsOneWidget);
      if (scenario.size.width < 960 && scenario.size.height >= 600) {
        expect(find.bySemanticsLabel('닫기'), findsNothing);
        await tester.binding.handlePopRoute();
      } else {
        await tester.tap(find.bySemanticsLabel('닫기'));
      }
      await tester.pumpAndSettle();
      expect(find.byType(AttendanceRecordsView), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('semester matrix stays read-only at ${scenario.name}', (
      tester,
    ) async {
      tester.view.physicalSize = scenario.size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final boundary = GlobalKey();
      final entries = [
        for (var week = 1; week <= 15; week++)
          for (final schedule in ['화7', '목7', '금7'])
            SchoolAttendanceEntry(
              week: week,
              schedule: schedule,
              lectureLabel: week <= 6 ? _lectureLabel(week, schedule) : '미입력',
              status: week > 6
                  ? '-'
                  : week == 3 && schedule == '목7'
                  ? '지각'
                  : '출석',
            ),
      ];
      final service = _Service(
        detail: SchoolAttendanceDetail(
          course: testCourse,
          isPublished: true,
          entries: entries,
        ),
      );
      await tester.pumpWidget(
        _subject(
          service,
          boundary: boundary,
          scale: scenario.scale,
          dark: scenario.dark,
        ),
      );
      await tester.tap(find.byKey(const ValueKey('attendance-history-button')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(ValueKey('attendance-course-${testCourse.key.id}')),
      );
      await tester.pumpAndSettle();
      final current = find.byKey(const ValueKey('attendance-cell-6-화7-0'));
      final tableScroll = find.byKey(
        PageStorageKey('attendance-detail-${testCourse.key.id}'),
      );
      final viewport = tester.getRect(tableScroll);
      _expectCentered(tester, 6);
      expect(tester.getRect(current).top, greaterThanOrEqualTo(viewport.top));
      expect(
        tester.getRect(current).bottom,
        lessThanOrEqualTo(viewport.bottom),
      );
      await _capture(tester, boundary, '${scenario.name}-semester');
      await tester.tap(current);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(
        find.byKey(const ValueKey('attendance-entry-detail')),
        findsNothing,
      );
      expect(tester.getRect(tableScroll), viewport);
      _expectCentered(tester, 6);
      await tester.tap(find.byKey(const ValueKey('attendance-week-jump')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('attendance-entry-detail')),
        findsNothing,
      );
      _expectCentered(tester, 6);
      expect(
        find.text('이번 주'),
        scenario.scale > 1 ? findsOneWidget : findsNWidgets(2),
      );
      await _capture(tester, boundary, '${scenario.name}-current-week');

      await tester.drag(tableScroll, const Offset(0, -140));
      await tester.pumpAndSettle();
      final readingOffset = tester
          .widget<SingleChildScrollView>(tableScroll)
          .controller!
          .offset;
      await tester.tap(find.text('요청 기록'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('학교 출결'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<SingleChildScrollView>(tableScroll).controller!.offset,
        readingOffset,
      );
      await tester.tap(find.bySemanticsLabel('학교 출결 새로고침'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<SingleChildScrollView>(tableScroll).controller!.offset,
        readingOffset,
      );
      expect(service.detailReads, 3);
      await tester.tap(find.bySemanticsLabel('과목 목록'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(ValueKey('attendance-course-${testCourse.key.id}')),
      );
      await tester.pumpAndSettle();
      _expectCentered(tester, 6);
      expect(service.detailReads, 3);
      expect(tester.takeException(), isNull);
    });
  }

  for (final scenario in [
    (name: 'mobile', size: const Size(390, 844), scale: 1.0),
    (name: 'large-text', size: const Size(320, 480), scale: 2.0),
    (name: 'desktop', size: const Size(1440, 900), scale: 1.0),
  ]) {
    for (final dark in [false, true]) {
      testWidgets('records header stays fixed across tabs: '
          '${scenario.name}, dark=$dark', (tester) async {
        tester.view.physicalSize = scenario.size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final service = _Service();
        await tester.pumpWidget(
          _subject(
            service,
            scale: scenario.scale,
            dark: dark,
            initialTab: AttendanceRecordsTab.requests,
          ),
        );
        await tester.tap(find.text('열기'));
        await tester.pumpAndSettle();
        expect(service.courseReads, 0);

        final elements = [
          find.byIcon(Icons.history_rounded).first,
          find.text('출결 내역'),
          find.byType(AppSegmentedSelector<AttendanceRecordsTab>),
        ];
        final bounds = [
          for (final element in elements) tester.getRect(element),
        ];
        final selectorElement = tester.element(elements.last);
        final indicator = find.descendant(
          of: elements.last,
          matching: find.byKey(const ValueKey('app-segmented-selection')),
        );
        void expectStableHeader() {
          for (var index = 0; index < elements.length; index++) {
            expect(
              tester.getRect(elements[index]),
              bounds[index],
              reason: 'Header element $index moved when switching tabs',
            );
          }
          expect(tester.takeException(), isNull);
        }

        for (var cycle = 0; cycle < 2; cycle++) {
          for (final tab in ['학교 출결', '요청 기록']) {
            final start = tester.getRect(indicator);
            final targetX = tester.getCenter(find.text(tab)).dx;
            await tester.tap(find.text(tab));
            await tester.pump();
            expect(tester.element(elements.last), same(selectorElement));
            expect(tester.getRect(indicator), start);
            expectStableHeader();
            await tester.pump(const Duration(milliseconds: 90));
            expect(
              tester.getCenter(indicator).dx,
              inExclusiveRange(
                start.center.dx < targetX ? start.center.dx : targetX,
                start.center.dx > targetX ? start.center.dx : targetX,
              ),
            );
            expectStableHeader();
            await tester.pumpAndSettle();
            expect(tester.getCenter(indicator).dx, closeTo(targetX, 0.01));
            expectStableHeader();
            expect(
              find.bySemanticsLabel('학교 출결 새로고침'),
              tab == '학교 출결' ? findsOneWidget : findsNothing,
            );
          }
        }
        expect(service.courseReads, 1);
      });
    }
  }

  for (final dark in [false, true]) {
    testWidgets('record shortcut tooltip waits 500ms with dark=$dark', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(_subject(_Service(), dark: dark));
      await tester.pumpAndSettle();
      final shortcut = find.byKey(const ValueKey('attendance-history-button'));
      final mouse = await tester.createGesture(
        kind: ui.PointerDeviceKind.mouse,
      );
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(shortcut));
      await tester.pump(const Duration(milliseconds: 499));
      expect(find.text('출결 내역'), findsNothing);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('출결 내역'), findsOneWidget);
      await mouse.moveTo(Offset.zero);
      await tester.pumpAndSettle();
      expect(find.text('출결 내역'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('refresh stays accessible without a hover tooltip', (
    tester,
  ) async {
    final service = _Service();
    await tester.pumpWidget(_subject(service));
    await tester.tap(find.byKey(const ValueKey('attendance-history-button')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(ValueKey('attendance-course-${testCourse.key.id}')),
    );
    await tester.pumpAndSettle();
    final refresh = find.bySemanticsLabel('학교 출결 새로고침');
    final mouse = await tester.createGesture(kind: ui.PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(refresh));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(find.text('학교 출결 새로고침'), findsNothing);
    expect(find.byTooltip('학교 출결 새로고침'), findsNothing);
    final jump = find.byKey(const ValueKey('attendance-week-jump'));
    await mouse.moveTo(tester.getCenter(jump));
    await tester.pumpAndSettle();
    expect(find.text('학교 출결 새로고침'), findsNothing);
    await tester.tap(jump);
    await tester.pumpAndSettle();
    expect(service.detailReads, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('request shortcut does not fetch school data until selected', (
    tester,
  ) async {
    final service = _Service();
    await tester.pumpWidget(
      _subject(service, initialTab: AttendanceRecordsTab.requests),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    expect(service.courseReads, 0);
    await tester.tap(find.text('학교 출결'));
    await tester.pumpAndSettle();
    expect(service.courseReads, 1);
  });

  testWidgets('course list shows checking, failure and refreshed status', (
    tester,
  ) async {
    final gate = Completer<void>();
    final service = _Service()
      ..firstGate = gate
      ..failId = privateCourse.key.id;
    await tester.pumpWidget(_subject(service));
    await tester.tap(find.byKey(const ValueKey('attendance-history-button')));
    await tester.pumpAndSettle();
    expect(find.textContaining('출결표 확인 중'), findsNWidgets(2));

    gate.complete();
    await tester.pumpAndSettle();
    expect(find.textContaining('출결표 확인 중'), findsNothing);
    expect(find.textContaining('출결표 공개'), findsNothing);
    expect(find.textContaining('출결표 확인 실패'), findsOneWidget);
    service.failId = null;
    await tester.tap(find.bySemanticsLabel('학교 출결 새로고침'));
    await tester.pumpAndSettle();
    expect(service.courseReads, 2);
    expect(find.textContaining('출결표 확인 실패'), findsNothing);
    expect(find.textContaining('출결표 비공개'), findsOneWidget);
  });

  for (final reduced in [false, true]) {
    testWidgets('first load fades in once per tab, reduced motion $reduced', (
      tester,
    ) async {
      // 가장 가까운 페이드부터 바깥 순서.
      List<double> fades(Finder content) => tester
          .widgetList<FadeTransition>(
            find.descendant(
              of: find.ancestor(
                of: content,
                matching: find.byType(AppContentFade),
              ),
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is FadeTransition &&
                    find
                        .descendant(
                          of: find.byWidget(widget),
                          matching: content,
                        )
                        .evaluate()
                        .isNotEmpty,
              ),
            ),
          )
          .map((fade) => fade.opacity.value)
          .toList();

      Future<void> expectFade(Completer<void> gate, Finder content) async {
        expect(find.byType(ContentLoadingSkeleton), findsOneWidget);
        expect(content, findsNothing);
        gate.complete();
        await tester.pump();
        await tester.pump();
        expect(content, findsOneWidget);
        final started = fades(content);
        expect(started.where((value) => value < 1), hasLength(reduced ? 0 : 1));
        await tester.pump(const Duration(milliseconds: 60));
        await tester.pump(const Duration(milliseconds: 60));
        expect(fades(content), everyElement(1));
      }

      final courseGate = Completer<void>();
      final detailGate = Completer<void>();
      final service = _Service()
        ..courseGate = courseGate
        ..firstGate = detailGate;
      final historyGate = Completer<void>();
      final history = _History()..loadGate = historyGate;
      await tester.pumpWidget(
        _subject(service, history: history, reducedMotion: reduced),
      );
      await tester.tap(find.byKey(const ValueKey('attendance-history-button')));
      await tester.pumpAndSettle();
      final row = find.byKey(
        ValueKey('attendance-course-${testCourse.key.id}'),
      );
      await expectFade(courseGate, row);

      await tester.tap(row);
      await tester.pumpAndSettle();
      await expectFade(detailGate, find.byType(SchoolAttendanceTable));

      await tester.tap(find.text('요청 기록'));
      await tester.pumpAndSettle();
      await expectFade(historyGate, find.text('이 과목의 서버 응답'));

      // 이미 보이는 기록을 갱신할 때는 다시 흐려지지 않는다.
      ProviderScope.containerOf(
        tester.element(find.byType(AttendanceRecordsView)),
      ).invalidate(attendanceHistoryProvider('student'));
      for (var frame = 0; frame < 4; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(fades(find.text('이 과목의 서버 응답')), everyElement(1));
      }
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('failed detail refresh keeps the table and offers a retry', (
    tester,
  ) async {
    final service = _Service();
    await tester.pumpWidget(_subject(service));
    await tester.tap(find.byKey(const ValueKey('attendance-history-button')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(ValueKey('attendance-course-${testCourse.key.id}')),
    );
    await tester.pumpAndSettle();

    service.failId = testCourse.key.id;
    await tester.tap(find.bySemanticsLabel('학교 출결 새로고침'));
    await tester.pumpAndSettle();
    expect(find.byType(SchoolAttendanceTable), findsOneWidget);
    expect(find.byType(CompactWarningIcon), findsOneWidget);

    service.failId = null;
    await tester.tap(find.byType(CompactWarningIcon));
    await tester.pumpAndSettle();
    expect(find.byType(SchoolAttendanceTable), findsOneWidget);
    expect(find.byType(CompactWarningIcon), findsNothing);
  });

  testWidgets('loaded requests stay visible through refresh and tab changes', (
    tester,
  ) async {
    final history = _History();
    final service = _Service();
    final boundary = GlobalKey();
    await tester.pumpWidget(
      _subject(
        service,
        boundary: boundary,
        history: history,
        initialTab: AttendanceRecordsTab.requests,
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    expect(find.text('이 과목의 서버 응답'), findsOneWidget);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AttendanceRecordsView)),
    );
    final gate = history.loadGate = Completer<void>();
    container.invalidate(attendanceHistoryProvider('student'));
    await tester.pump();
    expect(find.text('이 과목의 서버 응답'), findsOneWidget);
    expect(find.byType(ContentLoadingSkeleton), findsNothing);
    await tester.tap(find.text('학교 출결'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    await _capture(tester, boundary, 'selection-middle');
    await tester.pumpAndSettle();
    await tester.tap(find.text('요청 기록'));
    await tester.pump();
    expect(find.text('이 과목의 서버 응답'), findsOneWidget);
    expect(find.byType(ContentLoadingSkeleton), findsNothing);
    gate.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'system back returns to course list before dismissing mobile records',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final service = _Service();
      await tester.pumpWidget(_subject(service));
      await tester.tap(find.byKey(const ValueKey('attendance-history-button')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(ValueKey('attendance-course-${testCourse.key.id}')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SchoolAttendanceTable), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(AttendanceRecordsView), findsOneWidget);
      expect(find.byType(SchoolAttendanceTable), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(AttendanceRecordsView), findsNothing);
    },
  );

  for (final width in [390.0, 1440.0]) {
    for (final tab in AttendanceRecordsTab.values) {
      testWidgets('browser back dismisses $tab records at width $width', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final navigation = ModalNavigation(
          navigatorKey: GlobalKey<NavigatorState>(),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () =>
                    showAttendanceRecords(context, 'student', initialTab: tab),
                child: const Text('Open records'),
              ),
            ),
          ),
        );
        final history = ModalRouteInformationProvider(
          initialRouteInformation: RouteInformation(uri: Uri.parse('/')),
        );
        addTearDown(navigation.dispose);
        addTearDown(history.dispose);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              attendanceOverviewServiceProvider.overrideWithValue(_Service()),
              attendanceHistoryRepositoryProvider.overrideWithValue(_History()),
              sessionControllerProvider.overrideWith(_Session.new),
              attendanceProvider.overrideWith(_Attendance.new),
            ],
            child: MaterialApp.router(
              routerDelegate: navigation,
              routeInformationProvider: history,
              routeInformationParser: const ModalRouteInformationParser(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final home = navigation.currentConfiguration;
        await tester.tap(find.text('Open records'));
        await tester.pumpAndSettle();
        expect(find.byType(AttendanceRecordsView), findsOneWidget);
        await history.didPushRouteInformation(home);
        await tester.pumpAndSettle();
        expect(find.byType(AttendanceRecordsView), findsNothing);
        expect(find.text('Open records'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('account switch closes the combined view immediately', (
    tester,
  ) async {
    final service = _Service();
    final session = _Session();
    await tester.pumpWidget(_subject(service, session: session));
    await tester.tap(find.byKey(const ValueKey('attendance-history-button')));
    await tester.pumpAndSettle();
    session.show(const SessionState(isLoggedIn: true, userId: 'other'));
    await tester.pumpAndSettle();
    expect(find.byType(AttendanceRecordsView), findsNothing);
    expect(find.text('테스트 과목'), findsNothing);
  });

  testWidgets('account switch closes the short-screen read-only table', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = _Session();
    await tester.pumpWidget(_subject(_Service(), session: session, scale: 2));
    await tester.tap(find.byKey(const ValueKey('attendance-history-button')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(ValueKey('attendance-course-${testCourse.key.id}')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('attendance-cell-2-화2-0')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(SchoolAttendanceTable), findsOneWidget);
    session.show(const SessionState(isLoggedIn: true, userId: 'other'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(AttendanceRecordsView), findsNothing);
    expect(find.byType(SchoolAttendanceTable), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _capture(WidgetTester tester, GlobalKey key, String name) async {
  if (_output.isEmpty) return;
  final boundary =
      key.currentContext!.findRenderObject() as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final file = File('$_output/$name.png');
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

void _expectCentered(WidgetTester tester, int week) {
  final viewport = tester.getRect(
    find.byKey(PageStorageKey('attendance-detail-${testCourse.key.id}')),
  );
  final row = tester.getRect(find.byKey(ValueKey('attendance-week-$week')));
  expect(row.center.dy, closeTo(viewport.center.dy, 0.1));
}

String _lectureLabel(int week, String schedule) {
  final offset = switch (schedule[0]) {
    '화' => 1,
    '목' => 3,
    _ => 4,
  };
  final date = DateTime.utc(
    2026,
    8,
    31,
  ).add(Duration(days: (week - 1) * 7 + offset));
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '$month/$day(${schedule[0]}) / 테스트 교수';
}

Widget _subject(
  _Service service, {
  GlobalKey? boundary,
  double scale = 1,
  bool dark = false,
  bool reducedMotion = false,
  _Session? session,
  AttendanceRecordsTab initialTab = AttendanceRecordsTab.school,
  AttendanceHistoryRepository? history,
}) => RepaintBoundary(
  key: boundary,
  child: ProviderScope(
    overrides: [
      campusClockProvider.overrideWithValue(
        () => DateTime.utc(2026, 10, 9, 12),
      ),
      attendanceOverviewServiceProvider.overrideWithValue(service),
      attendanceHistoryRepositoryProvider.overrideWithValue(
        history ?? _History(),
      ),
      sessionControllerProvider.overrideWith(() => session ?? _Session()),
      attendanceProvider.overrideWith(_Attendance.new),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: dark ? darkThemeData : themeData,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: reducedMotion,
        ),
        child: child!,
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => initialTab == AttendanceRecordsTab.school
              ? const Align(
                  alignment: Alignment.topRight,
                  child: AttendanceRecordsButton(),
                )
              : TextButton(
                  onPressed: () => showAttendanceRecords(
                    context,
                    'student',
                    initialTab: initialTab,
                  ),
                  child: const Text('열기'),
                ),
        ),
      ),
    ),
  ),
);

class _Session extends SessionController {
  @override
  SessionState build() =>
      const SessionState(isLoggedIn: true, userId: 'student');
  void show(SessionState value) => state = value;
}

class _Attendance extends AttendanceController {
  @override
  AttendanceState build() => const AttendanceState();
}

class _Service extends AttendanceOverviewService {
  _Service({this.detail}) : super(_UnusedTransport());
  final SchoolAttendanceDetail? detail;
  int courseReads = 0;
  int detailReads = 0;
  Completer<void>? courseGate;
  Completer<void>? firstGate;
  String? failId;
  @override
  Future<List<AttendanceCourse>> fetchCourses() async {
    courseReads++;
    await courseGate?.future;
    return [testCourse, privateCourse];
  }

  @override
  Future<SchoolAttendanceDetail> fetchDetail(AttendanceCourse course) async {
    detailReads++;
    if (course.key.id == testCourse.key.id) await firstGate?.future;
    if (course.key.id == failId) {
      throw const AttendanceOverviewException('조회 실패');
    }
    return course.key.id == privateCourse.key.id
        ? SchoolAttendanceDetail(course: course, isPublished: false)
        : detail == null
        ? AttendanceOverviewService.parseDetail(publishedHtml, course)
        : SchoolAttendanceDetail(
            course: detail!.course,
            isPublished: detail!.isPublished,
            entries: detail!.entries,
          );
  }
}

class _UnusedTransport extends Fake implements SchoolHttpTransport {}

class _History extends AttendanceHistoryRepository {
  Completer<void>? loadGate;
  @override
  Future<List<AttendanceRequestRecord>> load(String userId) async {
    await loadGate?.future;
    return [
      AttendanceRequestRecord(
        id: 'new',
        lectureName: privateCourse.name,
        requestedAt: DateTime.utc(2026, 10, 9, 1),
        authCode: '0123',
        courseKey: privateCourse.key,
        hasServerResponse: true,
        message: '이 과목의 서버 응답',
      ),
      AttendanceRequestRecord(
        id: 'old',
        lectureName: '이전 기록',
        requestedAt: DateTime.utc(2026, 10, 8, 1),
        authCode: '4321',
        hasServerResponse: true,
        message: '이전 요청의 서버 응답',
      ),
    ];
  }
}
