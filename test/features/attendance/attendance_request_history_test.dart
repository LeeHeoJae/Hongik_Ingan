import 'dart:async';
import 'dart:convert';

import '../../support/request_history_launcher.dart';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hongik_ingan/features/attendance/application/timetable_provider.dart';
import 'package:hongik_ingan/core/network/school_request_options.dart';
import 'package:hongik_ingan/core/network/school_transport.dart';
import 'package:hongik_ingan/core/network/school_transport_provider.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_dialog.dart';
import 'package:hongik_ingan/core/theme/theme.dart';
import 'package:hongik_ingan/features/attendance/application/attendance_controller.dart';
import 'package:hongik_ingan/features/attendance/application/attendance_history_provider.dart';
import 'package:hongik_ingan/features/attendance/data/attendance_history_repository.dart';
import 'package:hongik_ingan/features/attendance/domain/attendance_request_record.dart';
import 'package:hongik_ingan/features/attendance/domain/attendance_submission_result.dart';
import 'package:hongik_ingan/features/attendance/presentation/attendance_section.dart';
import 'package:hongik_ingan/features/attendance/presentation/attendance_history_view.dart';
import 'package:hongik_ingan/features/attendance/presentation/attendance_result_dialog.dart';
import 'package:hongik_ingan/features/auth/application/session_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('classifies only known attendance messages', () {
    expect(
      const AttendanceSubmissionResult.notice('출석확인이 완료되었습니다.[출석]').outcome,
      AttendanceOutcome.success,
    );
    expect(
      const AttendanceSubmissionResult.notice('인증번호가 일치하지 않습니다.').outcome,
      AttendanceOutcome.failure,
    );
    expect(
      const AttendanceSubmissionResult.notice('인증번호가 올바르지 않아요.').outcome,
      AttendanceOutcome.unknown,
    );
    expect(
      const AttendanceSubmissionResult.unconfirmed('출석확인이 완료되었습니다.[출석]')
          .outcome,
      AttendanceOutcome.unknown,
    );
  });

  test('restores only the latest 20 requests per account', () async {
    final repository = AttendanceHistoryRepository();
    await repository.save('second', _record(99));
    await Future.wait([
      for (var index = 0; index < 25; index++)
        repository.save('first', _record(index)),
    ]);
    final stored = await SharedPreferences.getInstance();
    SharedPreferences.setMockInitialValues({
      for (final key in stored.getKeys()) key: stored.get(key)!,
    });
    final restored = AttendanceHistoryRepository();
    final first = await restored.load('first');
    expect(first, hasLength(20));
    expect(first.first.id, '24');
    expect(first.last.id, '5');
    expect(first.first.authCode, '0123');
    expect(first.first.requestedAt.isUtc, isTrue);
    expect((await restored.load('second')).single.id, '99');
    expect(await restored.load('third'), isEmpty);
    final prefs = await SharedPreferences.getInstance();
    final encoded = prefs.getString('attendance_history_v1:FIRST')!;
    expect(encoded, isNot(contains('latitude')));
    expect(encoded, isNot(contains('attendanceParams')));
  });

  test('updates a request without merging separate retries', () async {
    final repository = AttendanceHistoryRepository();
    final request = _record(1);
    await Future.wait([
      repository.save('student', request),
      repository.save(
        'student',
        request.withResult(
          const AttendanceSubmissionResult.notice('인증번호가 올바르지 않아요.'),
        ),
      ),
      repository.save('student', _record(2)),
    ]);
    final records = await repository.load('student');
    expect(records, hasLength(2));
    expect(records.last.hasServerResponse, isTrue);
    expect(records.last.message, '인증번호가 올바르지 않아요.');
    expect(records.first.hasServerResponse, isFalse);
  });

  test('recovers from corrupt JSON and skips malformed rows without losing valid records', () async {
    final valid = _record(2).toJson();
    SharedPreferences.setMockInitialValues({
      'attendance_history_v1:broken': '{',
      'attendance_history_v1:partial':
          '[${jsonEncode(valid)},{"id":123},"invalid"]',
    });
    final repository = AttendanceHistoryRepository();
    expect(await repository.load('broken'), isEmpty);
    await repository.save('broken', _record(1));
    expect((await repository.load('broken')).single.id, '1');
    expect((await repository.load('partial')).single.id, '2');
  });

  test('keeps one history regardless of student ID letter case', () async {
    // 예전 버전은 소문자로 입력한 학번을 그대로 이름에 썼다.
    SharedPreferences.setMockInitialValues({
      'attendance_history_v1:c000000': jsonEncode([_record(1).toJson()]),
      'attendance_history_v1:C000000': jsonEncode([_record(2).toJson()]),
    });
    final repository = AttendanceHistoryRepository();
    Future<List<String>> ids(String userId) async => [
      for (final record in await repository.load(userId)) record.id,
    ];
    expect(await ids('C000000'), ['2', '1']);

    await repository.save('c000000', _record(3));
    expect(await ids('C000000'), ['3', '2', '1']);
    expect(await ids('c000000'), ['3', '2', '1']);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), {'attendance_history_v1:C000000'});
  });

  test(
    'records the sent lecture, timestamp, number and server refusal verbatim',
    () async {
      final h = _harness();
      await h.controller.fetchLecture();
      final result = await h.controller.performAttendance(
        userId: 'student',
        requestAuthCode: () async => '0123',
        canContinue: () => true,
      );
      final records = await h.repository.load('student');
      expect(result?.message, '인증번호가 올바르지 않아요.');
      expect(records, hasLength(1));
      expect(records.single.lectureName, '검증된 수업');
      expect(records.single.requestedAt, DateTime.utc(2026, 10, 4, 1, 2, 3));
      expect(records.single.authCode, '0123');
      expect(records.single.hasServerResponse, isTrue);
      expect(records.single.message, result?.message);
      await h.controller.fetchLecture();
      expect(await h.repository.load('student'), hasLength(1));
    },
  );

  test('does not record cancelled input or location failure', () async {
    final h = _harness(locationFails: true);
    await h.controller.fetchLecture();
    await h.controller.performAttendance(
      userId: 'student',
      requestAuthCode: () async => null,
      canContinue: () => true,
    );
    await expectLater(
      h.controller.performAttendance(
        userId: 'student',
        requestAuthCode: () async => '0123',
        canContinue: () => true,
      ),
      throwsException,
    );
    expect(h.transport.submissions, 0);
    expect(await h.repository.load('student'), isEmpty);
  });

  test('keeps an unknown result after a network error', () async {
    final h = _harness();
    h.transport.failSubmission = true;
    await h.controller.fetchLecture();
    await h.controller.performAttendance(
      userId: 'student',
      requestAuthCode: () async => '0123',
      canContinue: () => true,
    );
    final record = (await h.repository.load('student')).single;
    expect(record.hasServerResponse, isFalse);
    expect(record.isUnconfirmed, isTrue);
    expect(record.message, contains('출결 처리 여부를 확인하지 못했어요.'));
  });

  test('keeps in-flight and late results under the originating account after logout', () async {
    final h = _harness();
    final response = Completer<Response<String>>();
    h.transport.pendingSubmission = response;
    await h.controller.fetchLecture();
    final submission = h.controller.performAttendance(
      userId: 'first',
      requestAuthCode: () async => '0123',
      canContinue: () => true,
    );
    await Future<void>.delayed(Duration.zero);
    expect(
      (await h.repository.load('first')).single.hasServerResponse,
      isFalse,
    );
    h.controller.resetSession();
    response.complete(_response("<script>alert('이미 출석했어요.')</script>"));
    expect(await submission, isNull);
    expect((await h.repository.load('first')).single.message, '이미 출석했어요.');
    expect(await h.repository.load('second'), isEmpty);
  });

  test(
    'blocked or failed storage does not delay attendance completion',
    () async {
      final repository = _BlockedRepository();
      final h = _harness(repository: repository);
      await h.controller.fetchLecture();
      final result = await h.controller.performAttendance(
        userId: 'student',
        requestAuthCode: () async => '0123',
        canContinue: () => true,
      );
      expect(result?.message, '인증번호가 올바르지 않아요.');
      expect(h.transport.submissions, 1);
      expect(repository.attempts, 2);
      repository.gate.complete();
      await Future<void>.delayed(Duration.zero);
    },
  );

  testWidgets(
    'first submit tap with keyboard open sends and records one request',
    (tester) async {
      tester.view.physicalSize = const Size(390, 520);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      final h = _harness();
      await tester.pumpWidget(_flowSubject(h.container));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, '출결 번호 입력'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 320);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '0705');
      await tester.pump();
      final submit = find.widgetWithText(ElevatedButton, '제출');
      expect(submit.hitTestable(), findsOneWidget);
      expect(tester.getRect(submit).bottom, lessThanOrEqualTo(200));
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(h.transport.submissions, 1);
      expect((h.transport.lastPayload as Map)['key'], '0705');
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('닫기'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('attendance-history-button')));
      await tester.pumpAndSettle();
      expect(find.text('출결 번호  0705'), findsOneWidget);
      expect(find.text('학교 안내'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('server notice allows a fresh code and records both requests', (
    tester,
  ) async {
    final h = _harness();
    h.transport.submissionBody = "<script>alert('인증번호가 일치하지 않습니다.')</script>";
    await tester.pumpWidget(_flowSubject(h.container));
    await tester.pumpAndSettle();
    await _submitThroughUi(tester, '0123');
    final route = ModalRoute.of(
      tester.element(find.byType(AttendanceResultDialog)),
    );
    final requests = h.transport.lectureRequests;
    expect(
      find.descendant(
        of: find.byType(AttendanceResultDialog),
        matching: find.text('인증번호가 일치하지 않습니다.'),
      ),
      findsOneWidget,
    );
    expect(find.text('확인'), findsNothing);
    await tester.tap(find.widgetWithText(ElevatedButton, '다시 입력'));
    await tester.pumpAndSettle();
    expect(h.transport.submissions, 1);
    expect(h.transport.lectureRequests, requests);
    expect(ModalRoute.of(tester.element(find.byType(TextField))), same(route));
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '',
    );
    await tester.enterText(find.byType(TextField), '4567');
    await tester.pump();
    h.transport.submissionBody = "<script>alert('출석확인이 완료되었습니다.[출석]')</script>";
    await tester.tap(find.widgetWithText(ElevatedButton, '제출'));
    await tester.pumpAndSettle();
    expect(h.transport.submissions, 2);
    expect(find.widgetWithText(ElevatedButton, '확인'), findsOneWidget);
    expect(find.widgetWithText(ElevatedButton, '다시 입력'), findsNothing);
    expect((h.transport.lastPayload as Map)['key'], '4567');
    final records = await h.repository.load('student');
    expect(
      records.map((record) => record.authCode),
      containsAll(['0123', '4567']),
    );
    await tester.tap(find.widgetWithText(ElevatedButton, '확인'));
    await tester.pumpAndSettle();
  });

  testWidgets('logout closes the retry input without another submission', (
    tester,
  ) async {
    final h = _harness();
    h.transport.submissionBody = "<script>alert('인증번호가 일치하지 않습니다.')</script>";
    await tester.pumpWidget(_flowSubject(h.container));
    await tester.pumpAndSettle();
    await _submitThroughUi(tester, '0123');
    await tester.tap(find.widgetWithText(ElevatedButton, '다시 입력'));
    await tester.pumpAndSettle();
    (h.container.read(sessionControllerProvider.notifier) as _FlowSession)
        .endSession();
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(h.transport.submissions, 1);
  });

  for (final scenario in [
    (
      name: 'success',
      body: "<script>alert('출석이 완료됐어요.')</script>",
      message: '출석이 완료됐어요.',
      response: true,
      networkError: false,
    ),
    (
      name: 'refusal',
      body: "<script>alert('인증번호가 올바르지 않아요.')</script>",
      message: '인증번호가 올바르지 않아요.',
      response: true,
      networkError: false,
    ),
    (
      name: 'unknown response',
      body: '<html>unexpected</html>',
      message: '출결 처리 여부를 확인하지 못했어요. 학교 출결 내역을 확인한 뒤 다시 입력해 주세요.',
      response: false,
      networkError: false,
    ),
    (
      name: 'network failure',
      body: '',
      message: '네트워크 오류로 출결 처리 여부를 확인하지 못했어요. 학교 출결 내역을 확인한 뒤 다시 입력해 주세요.',
      response: false,
      networkError: true,
    ),
  ]) {
    testWidgets(
      'code submission through the UI is saved and readable: ${scenario.name}',
      (tester) async {
        final h = _harness();
        h.transport.submissionBody = scenario.body;
        h.transport.failSubmission = scenario.networkError;
        await tester.pumpWidget(_flowSubject(h.container));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ElevatedButton, '출결 번호 입력'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '0123');
        await tester.pump();
        await tester.tap(find.widgetWithText(ElevatedButton, '제출'));
        await tester.pumpAndSettle();
        expect(h.transport.submissions, 1);
        if (!scenario.response) {
          expect(find.text('다시 입력'), findsNothing);
        }
        expect((h.transport.lastPayload as Map)['key'], '0123');
        expect(
          find.descendant(
            of: find.byType(AttendanceResultDialog),
            matching: find.text(scenario.message),
          ),
          findsOneWidget,
        );
        await tester.tap(find.bySemanticsLabel('닫기'));
        await tester.pumpAndSettle();
        expect(find.text(scenario.message), findsNothing);
        expect(find.text('출결 번호 입력'), findsOneWidget);
        expect(find.text('이전 조회 정보'), findsNothing);
        expect(find.text('수업 다시 확인'), findsNothing);
        expect(h.container.read(attendanceProvider).submissionResult, isNull);
        await tester.tap(
          find.byKey(const ValueKey('attendance-history-button')),
        );
        await tester.pumpAndSettle();
        expect(find.text('검증된 수업'), findsWidgets);
        expect(find.text('요청 시각  2026년 10월 4일 10:02:03'), findsOneWidget);
        expect(find.text('출결 번호  0123'), findsOneWidget);
        expect(
          find.text(scenario.response ? '학교 안내' : '결과 미확인'),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(AttendanceHistoryView),
            matching: find.text(scenario.message),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  for (final followUp in ['empty', 'failure', 'next lecture']) {
    testWidgets('closing the result returns to $followUp without another GET', (
      tester,
    ) async {
      final h = _harness();
      await tester.pumpWidget(_flowSubject(h.container));
      await tester.pumpAndSettle();
      await _submitThroughUi(
        tester,
        '0123',
        beforeSubmit: () {
          if (followUp == 'empty') {
            h.transport.lectureBody = '<table><tbody></tbody></table>';
          } else if (followUp == 'failure') {
            h.transport.failLecture = true;
          } else {
            h.transport.lectureBody = h.transport.lectureBody.replaceFirst(
              '검증된 수업',
              'Next lecture',
            );
          }
        },
      );
      final requests = h.transport.lectureRequests;
      expect(find.byType(AttendanceResultDialog), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('닫기'));
      await tester.pumpAndSettle();
      expect(h.transport.lectureRequests, requests + 1);
      expect(h.transport.submissions, 1);
      expect(h.container.read(attendanceProvider).submissionResult, isNull);
      expect(find.text('수업 다시 확인'), findsNothing);
      if (followUp == 'empty') {
        expect(find.text('출결 가능한 수업이 없어요'), findsOneWidget);
        expect(find.text('수업 새로고침'), findsOneWidget);
      } else if (followUp == 'failure') {
        expect(find.text('수업 정보 확인 중'), findsOneWidget);
        expect(find.text('출결 서버에 연결하지 못했어요.'), findsNothing);
        expect(find.text('출결 번호 입력'), findsNothing);
        expect(find.text('수업 새로고침'), findsOneWidget);
      } else {
        expect(find.text('Next lecture'), findsOneWidget);
        expect(find.text('출결 번호 입력'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
      h.container.read(attendanceProvider.notifier).resetSession();
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('a late lecture response cannot restore a dismissed result', (
    tester,
  ) async {
    final h = _harness();
    h.transport.submissionBody = "<script>alert('출석이 완료됐어요.')</script>";
    final lecture = Completer<Response<String>>();
    await tester.pumpWidget(_flowSubject(h.container));
    await tester.pumpAndSettle();
    await _submitThroughUi(
      tester,
      '0123',
      beforeSubmit: () {
        h.transport.pendingLecture = lecture;
      },
    );
    expect(find.byType(AttendanceResultDialog), findsOneWidget);
    final requests = h.transport.lectureRequests;
    await tester.tap(find.bySemanticsLabel('닫기'));
    await tester.pumpAndSettle();
    expect(find.text('출석이 완료됐어요.'), findsNothing);
    expect(h.container.read(attendanceProvider).submissionResult, isNull);
    expect(
      h.container.read(attendanceProvider).phase,
      AttendancePhase.fetchingLecture,
    );
    expect(h.transport.lectureRequests, requests + 1);
    lecture.complete(_response(h.transport.lectureBody));
    await tester.pumpAndSettle();
    expect(find.text('출석이 완료됐어요.'), findsNothing);
    expect(find.text('출결 번호 입력'), findsOneWidget);
    expect(h.container.read(attendanceProvider).submissionResult, isNull);
    expect(h.transport.submissions, 1);
    await tester.tap(find.widgetWithText(ElevatedButton, '출결 번호 입력'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(
      find.byKey(const ValueKey('attendance-retry-confirmation')),
      findsNothing,
    );
    expect(h.transport.submissions, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final close in ['close button', 'system back']) {
    testWidgets('$close also ends the current result notice', (tester) async {
      final h = _harness();
      await tester.pumpWidget(_flowSubject(h.container));
      await tester.pumpAndSettle();
      await _submitThroughUi(tester, '0123');
      if (close == 'close button') {
        await tester.tap(find.bySemanticsLabel('닫기'));
      } else {
        await tester.binding.handlePopRoute();
      }
      await tester.pumpAndSettle();
      expect(find.byType(AttendanceResultDialog), findsNothing);
      expect(find.text('출결 번호 입력'), findsOneWidget);
      expect(h.container.read(attendanceProvider).submissionResult, isNull);
      expect(h.transport.submissions, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('reopening attendance reuses a recent lecture result', (
    tester,
  ) async {
    final h = _harness();
    await tester.pumpWidget(_flowSubject(h.container));
    await tester.pumpAndSettle();
    await _submitThroughUi(tester, '0123');
    await tester.tap(find.bySemanticsLabel('닫기'));
    await tester.pumpAndSettle();
    final requests = h.transport.lectureRequests;
    await tester.pumpWidget(const SizedBox.shrink());
    h.transport.lectureBody = '<table><tbody></tbody></table>';
    await tester.pumpWidget(_flowSubject(h.container));
    await tester.pumpAndSettle();
    expect(h.transport.lectureRequests, requests);
    expect(find.text('출결 번호 입력'), findsOneWidget);
    expect(h.transport.submissions, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('history updates while submission keeps its dialog open', (
    tester,
  ) async {
    final h = _harness();
    final response = Completer<Response<String>>();
    h.transport.pendingSubmission = response;
    await tester.pumpWidget(_flowSubject(h.container));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, '출결 번호 입력'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '0123');
    await tester.pump();
    await tester.tap(find.widgetWithText(ElevatedButton, '제출'));
    await tester.pump(const Duration(milliseconds: 260));
    expect(h.transport.submissions, 1);
    expect(
      tester
          .widget<ElevatedButton>(
            find.widgetWithText(ElevatedButton, '출결 제출 중'),
          )
          .onPressed,
      isNull,
    );
    expect(find.text('출결 번호를 제출하고 있어요.'), findsOneWidget);
    final pending = await h.repository.load('student');
    expect(pending, hasLength(1));
    expect(pending.single.hasKnownResult, isFalse);
    response.complete(_response("<script>alert('출석이 완료됐어요.')</script>"));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('닫기'));
    await tester.pumpAndSettle();
    final historyButton = find.byKey(
      const ValueKey('attendance-history-button'),
    );
    await tester.ensureVisible(historyButton);
    await tester.tap(historyButton);
    await tester.pumpAndSettle();
    expect(find.text('학교 안내'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AttendanceHistoryView),
        matching: find.text('출석이 완료됐어요.'),
      ),
      findsOneWidget,
    );
    expect(find.text('결과 미확인'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('finishing an older flow cannot clear a newer result', () async {
    final h = _harness();
    await h.controller.fetchLecture();
    await h.controller.performAttendance(
      requestAuthCode: () async => '0123',
      canContinue: () => true,
    );
    final previousRevision = h.controller.submissionRevision;
    h.controller.finishAttendanceFlow(previousRevision);
    await h.controller.fetchLecture(forceRefresh: true);
    final result = await h.controller.performAttendance(
      requestAuthCode: () async => '4567',
      canContinue: () => true,
    );
    h.controller.finishAttendanceFlow(previousRevision);
    expect(h.container.read(attendanceProvider).submissionResult, same(result));
    h.controller.finishAttendanceFlow(h.controller.submissionRevision);
    expect(h.container.read(attendanceProvider).submissionResult, isNull);
  });

  test(
    'a response after container disposal still updates the stored request',
    () async {
      final h = _harness();
      final response = Completer<Response<String>>();
      h.transport.pendingSubmission = response;
      await h.controller.fetchLecture();
      final submission = h.controller.performAttendance(
        userId: 'student',
        requestAuthCode: () async => '0123',
        canContinue: () => true,
      );
      await Future<void>.delayed(Duration.zero);
      expect(await h.repository.load('student'), hasLength(1));
      h.container.dispose();
      response.complete(_response("<script>alert('출석이 완료됐어요.')</script>"));
      expect(await submission, isNull);
      expect((await h.repository.load('student')).single.message, '출석이 완료됐어요.');
    },
  );
  test('uncertain HTTP response survives storage and older records remain readable', () async {
    final repository = AttendanceHistoryRepository();
    final uncertain = _record(1).withResult(
      const AttendanceSubmissionResult.unconfirmed(
        'Unrecognized response',
        hasServerResponse: true,
      ),
    );
    await repository.save('student', uncertain);
    final restored = (await AttendanceHistoryRepository().load('student'))
        .single;
    expect(restored.hasServerResponse, isTrue);
    expect(restored.isUnconfirmed, isTrue);
    expect(restored.hasKnownResult, isFalse);
    final legacyJson = uncertain.toJson()..remove('isUnconfirmed');
    final legacy = AttendanceRequestRecord.fromJson(legacyJson);
    expect(legacy.isUnconfirmed, isFalse);
    expect(legacy.hasKnownResult, isTrue);
  });

  for (final scenario in [
    (size: const Size(390, 844), scale: 1.0),
    (size: const Size(320, 480), scale: 2.0),
  ]) {
    testWidgets(
      'uncertain retry requires explicit confirmation at ${scenario.size} scale ${scenario.scale}',
      (tester) async {
        tester.view.physicalSize = scenario.size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final h = _harness();
        h.transport.failSubmission = true;
        await tester.pumpWidget(
          _flowSubject(h.container, scale: scenario.scale),
        );
        await tester.pumpAndSettle();
        await _submitThroughUi(tester, '0123');
        expect(h.transport.submissions, 1);
        await tester.tap(find.text('확인'));
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(
          _flowSubject(h.container, scale: scenario.scale),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.widgetWithText(ElevatedButton, '출결 번호 입력'),
        );
        await tester.tap(find.widgetWithText(ElevatedButton, '출결 번호 입력'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('attendance-retry-confirmation')),
          findsOneWidget,
        );
        final confirmation = find.byType(AppDialog);
        expect(confirmation, findsOneWidget);
        final surface = find.descendant(
          of: confirmation,
          matching: find.byType(Material),
        );
        expect(
          tester.getBottomLeft(surface.first).dy,
          closeTo(scenario.size.height - 56, 1),
        );
        expect(find.byType(TextField), findsNothing);
        expect(h.transport.submissions, 1);
        await tester.tap(find.text('취소'));
        await tester.pumpAndSettle();
        expect(h.transport.submissions, 1);
        await tester.tap(find.widgetWithText(ElevatedButton, '출결 번호 입력'));
        await tester.pumpAndSettle();
        h.transport.failSubmission = false;
        await tester.tap(find.text('다시 입력'));
        await tester.pumpAndSettle();
        expect(h.transport.submissions, 1);
        await tester.enterText(find.byType(TextField), '4567');
        await tester.pump();
        await tester.ensureVisible(find.widgetWithText(ElevatedButton, '제출'));
        await tester.tap(find.widgetWithText(ElevatedButton, '제출'));
        await tester.pumpAndSettle();
        expect(h.transport.submissions, 2);
        final records = await h.repository.load('student');
        expect(records, hasLength(2));
        expect(records.first.isUnconfirmed, isFalse);
        expect(records.last.isUnconfirmed, isTrue);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets('logout closes retry confirmation without another POST', (
    tester,
  ) async {
    final h = _harness();
    h.transport.failSubmission = true;
    await tester.pumpWidget(_flowSubject(h.container));
    await tester.pumpAndSettle();
    await _submitThroughUi(tester, '0123');
    await tester.tap(find.text('확인'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, '출결 번호 입력'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('attendance-retry-confirmation')),
      findsOneWidget,
    );
    (h.container.read(sessionControllerProvider.notifier) as _FlowSession)
        .endSession();
    h.controller.resetSession();
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('attendance-retry-confirmation')),
      findsNothing,
    );
    expect(h.transport.submissions, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

Future<void> _submitThroughUi(
  WidgetTester tester,
  String code, {
  VoidCallback? beforeSubmit,
}) async {
  final enter = find.widgetWithText(ElevatedButton, '출결 번호 입력');
  await tester.ensureVisible(enter);
  await tester.tap(enter);
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), code);
  await tester.pump();
  final submit = find.widgetWithText(ElevatedButton, '제출');
  await tester.ensureVisible(submit);
  beforeSubmit?.call();
  await tester.tap(submit);
  await tester.pumpAndSettle();
}

Widget _flowSubject(ProviderContainer container, {double scale = 1}) =>
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: themeData,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const Scaffold(
          body: SingleChildScrollView(
            padding: EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: RequestHistoryLauncher(),
                ),
                AttendanceSection(),
              ],
            ),
          ),
        ),
      ),
    );

class _FlowSession extends SessionController {
  void endSession() => state = state.copyWith(isLoggedIn: false);
  @override
  SessionState build() =>
      const SessionState(isLoggedIn: true, userId: 'student');
}

AttendanceRequestRecord _record(int index) => AttendanceRequestRecord(
  id: '$index',
  lectureName: '수업 $index',
  requestedAt: DateTime.utc(2026, 10, 4, 1, index),
  authCode: '0123',
);

({
  ProviderContainer container,
  AttendanceController controller,
  AttendanceHistoryRepository repository,
  _Transport transport,
})
_harness({
  bool locationFails = false,
  AttendanceHistoryRepository? repository,
}) {
  final transport = _Transport();
  final history = repository ?? AttendanceHistoryRepository();
  final now = DateTime.utc(2026, 10, 4, 1, 2, 3);
  final container = ProviderContainer.test(
    overrides: [
      schoolTransportProvider.overrideWithValue(transport),
      sessionControllerProvider.overrideWith(_FlowSession.new),
      timetableProvider.overrideWithBuild((_, _) => const []),
      attendanceHistoryRepositoryProvider.overrideWithValue(history),
      attendanceProvider.overrideWith(
        () => AttendanceController(
          now: () => now,
          locationProvider: () async {
            if (locationFails) throw Exception('위치를 가져오지 못했어요.');
            return Position(
              latitude: 37,
              longitude: 126,
              timestamp: now,
              accuracy: 0,
              altitude: 0,
              altitudeAccuracy: 0,
              heading: 0,
              headingAccuracy: 0,
              speed: 0,
              speedAccuracy: 0,
            );
          },
        ),
      ),
    ],
  );
  return (
    container: container,
    controller: container.read(attendanceProvider.notifier),
    repository: history,
    transport: transport,
  );
}

class _BlockedRepository extends AttendanceHistoryRepository {
  final gate = Completer<void>();
  int attempts = 0;
  @override
  Future<void> save(String userId, AttendanceRequestRecord record) async {
    attempts++;
    await gate.future;
    throw StateError('Storage unavailable');
  }
}

Response<String> _response(String data) => Response<String>(
  data: data,
  statusCode: 200,
  requestOptions: RequestOptions(
    path: 'https://at.hongik.ac.kr/stud02_proc.jsp',
  ),
);

class _Transport implements SchoolTransport {
  int submissions = 0;
  int lectureRequests = 0;
  bool failSubmission = false;
  bool failLecture = false;
  Object? lastPayload;
  String submissionBody = "<script>alert('인증번호가 올바르지 않아요.')</script>";
  Completer<Response<String>>? pendingSubmission;
  Completer<Response<String>>? pendingLecture;
  String lectureBody = '''<table><tbody><tr>
<td>1</td><td>2</td><td>검증된 수업</td><td>Room</td><td>10:00</td>
<td><form action="stud02.jsp"><input name="lecture" value="1"></form></td>
</tr></tbody></table>''';
  @override
  Future<Response<T>> get<T>(
    String target, {
    Map<String, dynamic>? queryParameters,
    SchoolRequestOptions options = const SchoolRequestOptions(),
  }) async {
    lectureRequests++;
    if (failLecture) {
      throw DioException(
        requestOptions: RequestOptions(path: target),
        type: DioExceptionType.connectionError,
      );
    }
    return (await pendingLecture?.future ?? _response(lectureBody))
        as Response<T>;
  }

  @override
  Future<Response<T>> post<T>(
    String target, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    SchoolRequestOptions options = const SchoolRequestOptions(),
  }) async {
    submissions++;
    lastPayload = data;
    if (failSubmission) {
      throw DioException(
        requestOptions: RequestOptions(path: target),
        type: DioExceptionType.connectionError,
      );
    }
    return (await pendingSubmission?.future ?? _response(submissionBody))
        as Response<T>;
  }

  @override
  Future<void> clearAuthSession() async {}
  @override
  Future<bool> hasAuthSession() async => true;
  @override
  Future<bool> hasCookie(Uri target, String name) async => true;
  @override
  Future<void> saveAuthCookies(List<Cookie> cookies) async {}
}
