import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:hongik_ingan/core/haptics/app_haptics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/core/theme/theme.dart';
import 'package:hongik_ingan/features/attendance/application/attendance_controller.dart';
import 'package:hongik_ingan/features/attendance/domain/attendance_submission_result.dart';
import 'package:hongik_ingan/features/attendance/domain/lecture.dart';
import 'package:hongik_ingan/features/attendance/presentation/attendance_code_form.dart';
import 'package:hongik_ingan/features/attendance/presentation/attendance_result_dialog.dart';
import 'package:hongik_ingan/features/attendance/presentation/attendance_section.dart';
import 'package:hongik_ingan/features/auth/application/session_controller.dart';

void main() {
  testWidgets('opens cached lecture input without a forced refresh', (
    tester,
  ) async {
    final controller = _Attendance();
    await tester.pumpWidget(_subject(controller, _Session(), []));
    await tester.pumpAndSettle();
    expect(controller.fetches, [false]);
    controller.fetches.clear();

    await tester.tap(find.widgetWithText(ElevatedButton, '출결 번호 입력'));
    await tester.pumpAndSettle();
    expect(find.byType(AttendanceCodeDialog), findsOneWidget);
    expect(controller.fetches, isEmpty);

    await tester.tap(find.bySemanticsLabel('닫기'));
    await tester.pumpAndSettle();
  });

  testWidgets('scrollbar follows the final height during stage transitions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = _Attendance();
    await tester.pumpWidget(_subject(controller, _Session(), []));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, '출결 번호 입력'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '1234');
    await tester.pump();
    await tester.tap(find.widgetWithText(ElevatedButton, '제출'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    bool allowsScrollbar() {
      final scrollbar = tester.widget<Scrollbar>(
        find.descendant(
          of: find.byType(AttendanceCodeDialog),
          matching: find.byType(Scrollbar),
        ),
      );
      final scrollable = tester.state<ScrollableState>(
        find
            .descendant(
              of: find.byType(AttendanceCodeDialog),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      return scrollbar.notificationPredicate!(
        ScrollUpdateNotification(
          metrics: scrollable.position,
          context: scrollable.context,
          scrollDelta: 0,
        ),
      );
    }

    expect(allowsScrollbar(), isFalse);
    controller.location.complete();
    controller.result.complete(
      AttendanceSubmissionResult.failure(
        List.filled(100, 'Long server message.').join(' '),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(allowsScrollbar(), isTrue);
    await tester.pumpAndSettle();
    final scrollable = tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byType(AttendanceCodeDialog),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(scrollable.position.maxScrollExtent, greaterThan(0));
    await tester.drag(
      find.byKey(const ValueKey('attendance-code-scroll-body')),
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();
    expect(scrollable.position.pixels, greaterThan(0));
    await tester.tap(find.bySemanticsLabel('닫기'));
    await tester.pumpAndSettle();
  });

  for (final result in [
    const AttendanceSubmissionResult.notice('출석확인이 완료되었습니다.[출석]'),
    const AttendanceSubmissionResult.notice('인증번호가 일치하지 않습니다.'),
    const AttendanceSubmissionResult.notice('Other server notice'),
    const AttendanceSubmissionResult.unconfirmed('Response unavailable'),
    const AttendanceSubmissionResult.failure('Connection failed'),
  ]) {
    testWidgets('haptics follow the classified outcome: ${result.message}', (
      tester,
    ) async {
      AppHaptics.instance.setActive(true);
      AppHaptics.instance.cancel();
      final effects = <String>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          effects.add(call.arguments as String);
        }
        return null;
      });
      addTearDown(() {
        AppHaptics.instance.cancel();
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      });
      final controller = _Attendance();
      await tester.pumpWidget(_subject(controller, _Session(), []));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, '출결 번호 입력'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '1234');
      await tester.pump();
      await tester.tap(find.widgetWithText(ElevatedButton, '제출'));
      await tester.pump(const Duration(milliseconds: 240));
      effects.clear();
      AppHaptics.instance.cancel();
      controller.location.complete();
      controller.result.complete(result);
      await tester.pumpAndSettle();
      expect(effects, switch (result.outcome) {
        AttendanceOutcome.success => ['HapticFeedbackType.lightImpact'],
        AttendanceOutcome.failure => [
          'HapticFeedbackType.lightImpact',
          'HapticFeedbackType.lightImpact',
        ],
        AttendanceOutcome.unknown => <String>[],
      });
      expect(
        find.widgetWithText(
          ElevatedButton,
          result.outcome == AttendanceOutcome.failure ? '다시 입력' : '확인',
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(AttendanceResultDialog),
          matching: find.text(result.message),
        ),
        findsOneWidget,
      );
      await tester.tap(find.bySemanticsLabel('닫기'));
      await tester.pumpAndSettle();
    });
  }

  for (final width in [390.0, 768.0, 1440.0]) {
    for (final outcome in ['fast', 'slow', 'location-error', 'unconfirmed']) {
      testWidgets('one attendance surface: $width $outcome', (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final controller = _Attendance();
        final session = _Session();
        final holds = <bool>[];
        await tester.pumpWidget(_subject(controller, session, holds));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ElevatedButton, '출결 번호 입력'));
        await tester.pumpAndSettle();
        final surface = tester.element(find.byType(AttendanceCodeDialog));
        final route = ModalRoute.of(surface);
        expect(holds, [true]);
        await tester.enterText(find.byType(TextField), '1234');
        await tester.pump();
        final action = tester.element(
          find.widgetWithText(ElevatedButton, '제출'),
        );
        final actionWidth = tester
            .getSize(find.widgetWithText(ElevatedButton, '제출'))
            .width;
        final close = tester.element(find.bySemanticsLabel('닫기'));
        if (outcome == 'fast') {
          controller.location.complete();
          controller.result.complete(
            const AttendanceSubmissionResult.notice('Server notice'),
          );
        }
        await tester.tap(find.widgetWithText(ElevatedButton, '제출'));
        await tester.pump();
        expect(controller.submissions, 1);
        expect(
          tester.element(find.byType(AttendanceCodeDialog)),
          same(surface),
        );
        expect(ModalRoute.of(surface), same(route));
        if (outcome != 'fast') {
          await tester.pump(const Duration(milliseconds: 240));
          expect(find.text('위치를 확인하고 있어요.'), findsOneWidget);
          expect(find.byType(TextField), findsNothing);
          expect(
            tester.element(find.widgetWithText(ElevatedButton, '처리 중')),
            same(action),
          );
          expect(
            tester
                .widget<ElevatedButton>(
                  find.widgetWithText(ElevatedButton, '처리 중'),
                )
                .onPressed,
            isNull,
          );
          expect(tester.element(find.bySemanticsLabel('닫기')), same(close));
          await tester.binding.handlePopRoute();
          await tester.pump();
          expect(find.byType(AttendanceCodeDialog), findsOneWidget);
          if (outcome == 'location-error') {
            controller.location.completeError(
              Exception('Location unavailable'),
            );
          } else {
            controller.location.complete();
            await tester.pump();
            expect(find.text('출결 번호를 제출하고 있어요.'), findsOneWidget);
            controller.result.complete(
              outcome == 'unconfirmed'
                  ? const AttendanceSubmissionResult.unconfirmed(
                      'Check school records',
                    )
                  : const AttendanceSubmissionResult.notice('Server notice'),
            );
          }
        }
        await tester.pumpAndSettle();
        expect(
          tester.element(find.byType(AttendanceCodeDialog)),
          same(surface),
        );
        expect(ModalRoute.of(surface), same(route));
        expect(find.byType(AttendanceResultDialog), findsOneWidget);
        expect(holds, [true]);
        final result = tester
            .widget<AttendanceResultDialog>(find.byType(AttendanceResultDialog))
            .result;
        expect(
          result.message,
          outcome == 'location-error'
              ? 'Location unavailable'
              : outcome == 'unconfirmed'
              ? 'Check school records'
              : 'Server notice',
        );
        final confirm = find.widgetWithText(
          ElevatedButton,
          outcome == 'location-error' ? '다시 입력' : '확인',
        );
        expect(tester.element(confirm), same(action));
        expect(tester.getSize(confirm).width, actionWidth);
        expect(tester.element(find.bySemanticsLabel('닫기')), same(close));
        await tester.tap(find.bySemanticsLabel('닫기'));
        await tester.pumpAndSettle();
        expect(find.byType(AttendanceCodeDialog), findsNothing);
        expect(holds, [true, false]);
        expect(controller.submissions, 1);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final declined in [false, true]) {
    testWidgets('retry after a location error, declined: $declined', (
      tester,
    ) async {
      final controller = _Attendance();
      final holds = <bool>[];
      await tester.pumpWidget(_subject(controller, _Session(), holds));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, '출결 번호 입력'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '1234');
      await tester.pump();
      await tester.tap(find.widgetWithText(ElevatedButton, '제출'));
      await tester.pump(const Duration(milliseconds: 240));
      controller.location.completeError(Exception('Location unavailable'));
      await tester.pumpAndSettle();

      controller.location = Completer<void>();
      controller.declineNext = declined;
      await tester.tap(find.widgetWithText(ElevatedButton, '다시 입력'));
      await tester.pumpAndSettle();

      if (!declined) {
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          isEmpty,
        );
        await tester.enterText(find.byType(TextField), '5678');
        await tester.pump();
        await tester.tap(find.widgetWithText(ElevatedButton, '제출'));
        await tester.pump(const Duration(milliseconds: 240));
        expect(controller.submissions, 2);
        controller.location.complete();
        controller.result.complete(
          const AttendanceSubmissionResult.notice('Server notice'),
        );
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byType(AttendanceResultDialog),
            matching: find.text('Server notice'),
          ),
          findsOneWidget,
        );
        await tester.tap(find.bySemanticsLabel('닫기'));
        await tester.pumpAndSettle();
      }

      expect(find.byType(AttendanceCodeDialog), findsNothing);
      expect(find.text('Location unavailable'), findsNothing);
      expect(holds, [true, false]);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'cancel and account changes do not leave a pending attendance window',
    (tester) async {
      final controller = _Attendance();
      final session = _Session();
      final holds = <bool>[];
      await tester.pumpWidget(_subject(controller, session, holds));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, '출결 번호 입력'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('닫기'));
      await tester.pumpAndSettle();
      expect(controller.submissions, 0);
      expect(holds, [true, false]);
      await tester.tap(find.widgetWithText(ElevatedButton, '출결 번호 입력'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '1234');
      await tester.pump();
      await tester.tap(find.widgetWithText(ElevatedButton, '제출'));
      await tester.pump(const Duration(milliseconds: 240));
      session.signOut();
      await tester.pumpAndSettle();
      expect(find.byType(AttendanceCodeDialog), findsNothing);
      controller.location.complete();
      await tester.pumpAndSettle();
      expect(find.byType(AttendanceResultDialog), findsNothing);
      expect(holds.last, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('reduced motion shows even a long result in the same surface', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 620);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = _Attendance();
    await tester.pumpWidget(
      _subject(controller, _Session(), [], reduceMotion: true, textScale: 2),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, '출결 번호 입력'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '1234');
    await tester.pump();
    controller.location.complete();
    controller.result.complete(
      AttendanceSubmissionResult.failure(
        List.filled(100, 'Long server message.').join(' '),
      ),
    );
    await tester.tap(find.widgetWithText(ElevatedButton, '제출'));
    await tester.pumpAndSettle();
    final confirm = find.widgetWithText(ElevatedButton, '확인');
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(find.byType(AttendanceCodeDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

Widget _subject(
  _Attendance attendance,
  _Session session,
  List<bool> holds, {
  bool reduceMotion = false,
  double textScale = 1,
}) => ProviderScope(
  overrides: [
    attendanceProvider.overrideWith(() => attendance),
    sessionControllerProvider.overrideWith(() => session),
  ],
  child: MaterialApp(
    theme: themeData,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        disableAnimations: reduceMotion,
        textScaler: TextScaler.linear(textScale),
      ),
      child: child!,
    ),
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 500,
          child: SingleChildScrollView(
            child: AttendanceSection(onInteractionChanged: holds.add),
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
  void signOut() => state = const SessionState();
}

class _Attendance extends AttendanceController {
  var location = Completer<void>();
  var declineNext = false;
  final result = Completer<AttendanceSubmissionResult>();
  var submissions = 0;
  final fetches = <bool>[];
  @override
  AttendanceState build() => AttendanceState(
    hasCheckedLecture: true,
    currentLecture: Lecture(
      name: 'Lecture',
      time: '12:00',
      attendanceParams: {},
    ),
  );
  @override
  Future<void> fetchLecture({
    bool forceRefresh = false,
    bool isAutomatic = false,
  }) async => fetches.add(forceRefresh);
  @override
  Future<AttendanceSubmissionResult?> performAttendance({
    required Future<String?> Function() requestAuthCode,
    required bool Function() canContinue,
    String? userId,
    Future<bool> Function(AttendanceSubmissionResult)? confirmUnconfirmedRetry,
    Future<bool> Function()? confirmLocationPermission,
  }) async {
    // 재시도 확인을 취소한 경우처럼 입력 없이 끝낸다.
    if (declineNext) return null;
    final code = await requestAuthCode();
    if (code == null || !canContinue()) return null;
    submissions++;
    state = state.copyWith(phase: AttendancePhase.locating);
    await location.future;
    if (!canContinue()) return null;
    state = state.copyWith(phase: AttendancePhase.submitting);
    final response = await result.future;
    if (!canContinue()) return null;
    state = AttendanceState(
      hasCheckedLecture: true,
      submissionResult: response,
    );
    return response;
  }
}
