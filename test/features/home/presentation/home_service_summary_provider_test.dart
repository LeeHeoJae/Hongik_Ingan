import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/core/theme/theme.dart';
import 'package:hongik_ingan/features/attendance/application/attendance_controller.dart';
import 'package:hongik_ingan/features/attendance/domain/attendance_submission_result.dart';
import 'package:hongik_ingan/features/attendance/domain/lecture.dart';
import 'package:hongik_ingan/features/auth/application/session_controller.dart';
import 'package:hongik_ingan/features/auth/domain/session_recovery_result.dart';
import 'package:hongik_ingan/features/home/presentation/home_service_summary_provider.dart';
import 'package:hongik_ingan/features/home/presentation/layouts/home_service_workspace.dart';
import 'package:hongik_ingan/features/seat/application/seat_controller.dart';
import 'package:hongik_ingan/features/seat/domain/seat.dart';

void main() {
  test(
    'summary follows recovery phases without advertising stale attendance',
    () {
      final session = _Session();
      final container = ProviderContainer.test(
        overrides: [
          sessionControllerProvider.overrideWith(() => session),
          attendanceProvider.overrideWith(_Attendance.new),
        ],
      );
      final provider = homeServiceSummaryProvider(HomeService.attendance);
      container.listen(provider, (_, _) {});
      for (final phase in SessionRecoveryPhase.values.where(
        (phase) => phase != SessionRecoveryPhase.idle,
      )) {
        session.change(
          SessionState(
            isLoggedIn: true,
            userId: 'STUDENT',
            recoveryPhase: phase,
          ),
        );
        final summary = container.read(provider);
        expect(summary.status, phase.message);
        expect(summary.attentionKey, isNull);
        expect(summary.facts, isEmpty);
      }
    },
  );
  final lecture = Lecture(
    name: 'Synthetic lecture',
    time: '10:00',
    attendanceParams: const {'course': 'synthetic'},
  );
  test(
    'initial fetch and retry after failure do not report an empty result',
    () {
      final session = _Session();
      final attendance = _Attendance();
      final container = ProviderContainer.test(
        overrides: [
          sessionControllerProvider.overrideWith(() => session),
          attendanceProvider.overrideWith(() => attendance),
        ],
      );
      final provider = homeServiceSummaryProvider(HomeService.attendance);
      container.listen(provider, (_, _) {});
      session.change(const SessionState(isLoggedIn: true, userId: 'SYNTHETIC'));
      container.read(provider);
      for (final state in [
        const AttendanceState(phase: AttendancePhase.fetchingLecture),
        const AttendanceState(
          phase: AttendancePhase.fetchingLecture,
          hasCheckedLecture: true,
          isRetryingFailedLecture: true,
        ),
      ]) {
        attendance.change(state);
        expect(container.read(provider).status, '수업 조회 중');
      }
    },
  );
  for (final width in [390.0, 1200.0]) {
    for (final scale in [1.0, 2.0]) {
      for (final currentLecture in [lecture, null]) {
        testWidgets(
          'Attendance refresh keeps auxiliary bounds: $width $scale ${currentLecture != null}',
          (tester) async {
            tester.view.physicalSize = Size(width, 900);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            final session = _Session();
            final attendance = _Attendance();
            await tester.pumpWidget(
              ProviderScope(
                overrides: [
                  sessionControllerProvider.overrideWith(() => session),
                  attendanceProvider.overrideWith(() => attendance),
                ],
                child: MaterialApp(
                  theme: themeData,
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(context)
                        .copyWith(textScaler: TextScaler.linear(scale)),
                    child: child!,
                  ),
                  home: Scaffold(
                    body: SingleChildScrollView(
                      child: HomeServiceWorkspace(
                        headerBuilder: (metrics) => SizedBox(
                          key: const ValueKey('home-page-header'),
                          height: metrics.height,
                        ),
                        viewportHeight: 900,
                        mobile: width < 600,
                        detailBuilder: (_, _) => const SizedBox(height: 180),
                        summaryBuilder: (service, ref) =>
                            service == HomeService.attendance
                            ? ref.watch(homeServiceSummaryProvider(service))
                            : const HomeServiceSummaryData(status: 'Ready'),
                      ),
                    ),
                  ),
                ),
              ),
            );
            session.change(
              const SessionState(isLoggedIn: true, userId: 'SYNTHETIC'),
            );
            await tester.pump();
            attendance.change(
              AttendanceState(
                currentLecture: currentLecture,
                hasCheckedLecture: true,
              ),
            );
            await tester.pumpAndSettle();
            await tester.tap(find.byKey(const ValueKey('home-service-seat')));
            await tester.pumpAndSettle();
            final panel = find.byKey(const ValueKey('home-service-attendance'));
            final before = tester.getRect(panel);
            attendance.change(
              AttendanceState(
                currentLecture: currentLecture,
                hasCheckedLecture: true,
                phase: AttendancePhase.fetchingLecture,
              ),
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 200));
            expect(tester.getRect(panel), before);
            await tester.pumpAndSettle();
            expect(tester.getRect(panel), before);
            if (currentLecture != null) {
              expect(find.text('수업 확인 중'), findsOneWidget);
            }
            attendance.change(
              AttendanceState(
                currentLecture: currentLecture,
                hasCheckedLecture: true,
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.getRect(panel), before);
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }
  for (final result in [
    const AttendanceSubmissionResult.unconfirmed('Check school records'),
    const AttendanceSubmissionResult.sessionExpired('Session expired'),
    const AttendanceSubmissionResult.ssoIntegrationError('SSO failed'),
    const AttendanceSubmissionResult.notice('Server notice'),
  ]) {
    test('summary preserves ${result.status.name} through lecture refresh', () {
      final session = _Session();
      final attendance = _Attendance();
      final container = ProviderContainer(
        overrides: [
          sessionControllerProvider.overrideWith(() => session),
          attendanceProvider.overrideWith(() => attendance),
        ],
      );
      addTearDown(container.dispose);
      final provider = homeServiceSummaryProvider(HomeService.attendance);
      container.listen(provider, (_, _) {});
      session.change(const SessionState(isLoggedIn: true, userId: 'SYNTHETIC'));
      container.read(provider);
      for (final phase in [
        AttendancePhase.fetchingLecture,
        AttendancePhase.idle,
      ]) {
        attendance.change(
          AttendanceState(
            currentLecture: lecture,
            phase: phase,
            hasCheckedLecture: true,
            submissionResult: result,
          ),
        );
        final summary = container.read(provider);
        expect(summary.status, result.isUnconfirmed ? '출결 결과 미확인' : '출결 안내');
        // 처리 여부를 모를 때의 긴 설명은 주 카드에서 보여준다.
        expect(
          summary.secondary,
          result.isUnconfirmed ? isNull : result.message,
        );
        expect(summary.facts, isEmpty);
        expect(summary.attentionKey, isNull);
      }
      attendance.finishAttendanceFlow(attendance.submissionRevision);
      final restored = container.read(provider);
      expect(restored.status, lecture.name);
      expect(restored.facts, isEmpty);
      expect(restored.attentionKey, isNotNull);
    });
  }

  test(
    'stale and expired lectures cannot advertise entry; recovery restores it',
    () {
      final session = _Session();
      final attendance = _Attendance();
      final container = ProviderContainer(
        overrides: [
          sessionControllerProvider.overrideWith(() => session),
          attendanceProvider.overrideWith(() => attendance),
        ],
      );
      addTearDown(container.dispose);
      final provider = homeServiceSummaryProvider(HomeService.attendance);
      container.listen(provider, (_, _) {});
      session.change(const SessionState(isLoggedIn: true, userId: 'SYNTHETIC'));
      container.read(provider);
      for (final state in [
        const AttendanceState(hasCheckedLecture: true, isLectureStale: true),
        AttendanceState(currentLecture: lecture, isLectureStale: true),
        AttendanceState(
          currentLecture: lecture,
          isLectureStale: true,
          error: 'Delayed',
        ),
        AttendanceState(
          currentLecture: lecture,
          sessionExpired: true,
          error: 'Expired',
        ),
      ]) {
        attendance.change(state);
        final summary = container.read(provider);
        expect(summary.facts, isEmpty);
        expect(summary.attentionKey, isNull);
        if (state.currentLecture == null) {
          expect(summary.status, '수업 정보 확인 중');
          expect(summary.secondary, isNull);
        } else if (state.sessionExpired) {
          expect(summary.status, '수업 조회 실패');
          expect(summary.secondary, isNull);
        } else {
          expect(
            summary.status,
            state.error == null ? '수업 정보 확인 중' : '학교 연결 지연',
          );
          expect(summary.secondary, '이전 조회 정보');
        }
      }
      attendance.change(
        AttendanceState(currentLecture: lecture, hasCheckedLecture: true),
      );
      final summary = container.read(provider);
      expect(summary.secondary, lecture.time);
      expect(summary.attentionKey, isNotNull);
    },
  );

  test('seat selection and other buildings do not notify the home summary', () {
    final seats = _Seats();
    final container = ProviderContainer(
      overrides: [seatControllerProvider.overrideWith(() => seats)],
    );
    addTearDown(container.dispose);
    var changes = 0;
    final provider = homeServiceSummaryProvider(HomeService.seat);
    container.listen(provider, (_, _) => changes++, fireImmediately: true);
    expect(container.read(provider).status, '좌석 조회 전');
    seats.change(
      SeatState(
        selectedLocation: SeatLocation.values.last,
        loadingLocations: {SeatLocation.values.last},
      ),
    );
    expect(container.read(provider).status, '좌석 조회 전');
    expect(changes, 1);
    seats.change(SeatState(loadingLocations: {SeatLocation.tBuilding}));
    expect(container.read(provider).status, '좌석 확인 중');
    expect(changes, 2);
  });

  test(
    'login preferences do not notify attendance summary, login progress does',
    () {
      final session = _Session();
      final container = ProviderContainer(
        overrides: [sessionControllerProvider.overrideWith(() => session)],
      );
      addTearDown(container.dispose);
      var changes = 0;
      final provider = homeServiceSummaryProvider(HomeService.attendance);
      container.listen(provider, (_, _) => changes++, fireImmediately: true);
      expect(container.read(provider).status, '로그인 필요');
      expect(container.read(provider).secondary, isNull);
      session.change(const SessionState(rememberMe: true, autoLogin: true));
      expect(container.read(provider).status, '로그인 필요');
      expect(changes, 1);
      session.change(
        const SessionState(
          loginStatus: LoginStatus.checkingSession,
          statusMessage: 'Checking',
        ),
      );
      expect(container.read(provider).secondary, 'Checking');
      expect(changes, 2);
      session.change(
        const SessionState(
          loginStatus: LoginStatus.loggingIn,
          statusMessage: '로그인하고 있어요.',
        ),
      );
      expect(container.read(provider).status, '로그인 확인 중');
      expect(container.read(provider).secondary, isNull);
    },
  );

  test('equivalent visible summaries compare by value including facts', () {
    final first = HomeServiceSummaryData(
      status: 'Ready',
      facts: List.of(const [(label: 'Next', value: 'Refresh')]),
    );
    final second = HomeServiceSummaryData(
      status: 'Ready',
      facts: List.of(const [(label: 'Next', value: 'Refresh')]),
    );
    expect(first, second);
    expect(first.hashCode, second.hashCode);
    expect(first, isNot(const HomeServiceSummaryData(status: 'Changed')));
  });
}

class _Seats extends SeatController {
  @override
  SeatState build() => SeatState();
  void change(SeatState value) => state = value;
}

class _Session extends SessionController {
  @override
  SessionState build() => const SessionState();
  void change(SessionState value) => state = value;
}

class _Attendance extends AttendanceController {
  @override
  AttendanceState build() => const AttendanceState();
  void change(AttendanceState value) => state = value;
}
