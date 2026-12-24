import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hongik_ingan/features/attendance/application/timetable_provider.dart';
import 'package:hongik_ingan/features/attendance/domain/class_period.dart';
import 'package:hongik_ingan/features/attendance/application/attendance_controller.dart';
import 'package:hongik_ingan/features/home/application/home_controller.dart';
import 'package:hongik_ingan/features/cafeteria_menu/application/cafeteria_menu_controller.dart';
import 'package:hongik_ingan/features/cafeteria_menu/application/meal_choice_controller.dart';
import 'package:hongik_ingan/core/time/campus_clock.dart';
import 'package:hongik_ingan/features/seat/application/seat_controller.dart';
import 'package:hongik_ingan/features/seat/domain/seat.dart';

import 'layouts/home_service_workspace.dart';
import 'widgets/home_campus_summary.dart';

final homeServiceSummaryProvider = Provider.autoDispose
    .family<HomeServiceSummaryData, HomeService>((summaryRef, service) {
      switch (service) {
        case HomeService.attendance:
          final home = summaryRef.watch(
            homeControllerProvider.select(
              (state) => (
                isLoggedIn: state.isLoggedIn,
                isLoading: state.isLoading,
                loginStatus: state.loginStatus,
                statusMessage: state.statusMessage,
                recoveryPhase: state.recoveryPhase,
              ),
            ),
          );
          if (!home.isLoggedIn) {
            return HomeServiceSummaryData(
              status: home.isLoading ? '로그인 확인 중' : '로그인 필요',
              // 직접 로그인할 때의 안내는 위 상태와 같은 말이다.
              secondary:
                  home.isLoading && home.loginStatus != LoginStatus.loggingIn
                  ? home.statusMessage
                  : null,
            );
          }
          final attendance = summaryRef.watch(
            attendanceProvider.select(
              (state) => (
                phase: state.phase,
                error: state.error,
                currentLecture: state.currentLecture,
                hasCheckedLecture: state.hasCheckedLecture,
                isRetryingFailedLecture: state.isRetryingFailedLecture,
                submissionResult: state.submissionResult,
                isLectureStale: state.isLectureStale,
                sessionExpired: state.sessionExpired,
              ),
            ),
          );
          final result = attendance.submissionResult;
          if (result != null) {
            return HomeServiceSummaryData(
              status: result.isUnconfirmed ? '출결 결과 미확인' : '출결 안내',
              secondary: result.message,
              facts: const [(label: '다음 동작', value: '수업 다시 확인')],
            );
          }
          if (home.recoveryPhase.message case final message?) {
            return HomeServiceSummaryData(
              status: message,
              secondary: attendance.currentLecture != null ? '이전 조회 정보' : null,
            );
          }
          if (attendance.isLectureStale && !attendance.sessionExpired) {
            return HomeServiceSummaryData(
              status: attendance.error == null ? '수업 정보 확인 중' : '학교 연결 지연',
              secondary:
                  attendance.error ??
                  (attendance.currentLecture != null
                      ? '이전 조회 정보'
                      : '현재 수업을 확인하고 있어요.'),
              facts: const [(label: '다음 동작', value: '수업 새로고침')],
            );
          }
          if (attendance.phase == AttendancePhase.fetchingLecture &&
              (!attendance.hasCheckedLecture ||
                  attendance.isRetryingFailedLecture)) {
            return const HomeServiceSummaryData(
              status: '수업 조회 중',
              secondary: '현재 수업을 확인하고 있어요.',
            );
          }
          if (attendance.error != null || attendance.sessionExpired) {
            return HomeServiceSummaryData(
              status: '수업 조회 실패',
              secondary: attendance.error ?? '출결 서버 세션이 만료됐어요.',
              facts: const [(label: '다음 동작', value: '다시 시도')],
            );
          }
          if (attendance.phase != AttendancePhase.idle &&
              attendance.phase != AttendancePhase.fetchingLecture) {
            final progress = switch (attendance.phase) {
              AttendancePhase.enteringCode => '번호 입력 중',
              AttendancePhase.locating => '위치 확인 중',
              AttendancePhase.submitting => '출결 제출 중',
              _ => '출결 진행 중',
            };
            return HomeServiceSummaryData(
              status: progress,
              secondary: attendance.currentLecture?.name,
            );
          }
          final lecture = attendance.currentLecture;
          if (lecture != null) {
            final refreshing =
                attendance.phase == AttendancePhase.fetchingLecture;
            final parameterNames = lecture.attendanceParams.keys.toList()
              ..sort();
            return HomeServiceSummaryData(
              eyebrow: refreshing ? '수업 확인 중' : '출결 가능',
              brief: refreshing ? null : '출결 가능 · ${lecture.name}',
              attentionKey: refreshing
                  ? null
                  : jsonEncode([
                      lecture.name,
                      lecture.time,
                      for (final name in parameterNames)
                        [name, lecture.attendanceParams[name]],
                    ]),
              status: lecture.name,
              secondary: lecture.time,
              facts: const [(label: '다음 동작', value: '출결 번호 입력')],
            );
          }
          final schedule = classScheduleFor(
            summaryRef.watch(timetableProvider),
            summaryRef.read(campusClockProvider)(),
          );
          return HomeServiceSummaryData(
            status: attendance.hasCheckedLecture ? '출결 가능한 수업 없음' : '수업 확인 전',
            schedule: attendance.hasCheckedLecture ? schedule : null,
            secondary: attendance.hasCheckedLecture ? schedule?.label : null,
          );
        case HomeService.seat:
          const location = SeatLocation.tBuilding;
          final seat = summaryRef.watch(
            seatControllerProvider.select(
              (state) => (
                status: state.statuses[location],
                error: state.errors[location],
                loading: state.loadingLocations.contains(location),
              ),
            ),
          );
          return HomeCampusSummary.seats(
            status: seat.status,
            error: seat.error,
            loading: seat.loading,
          );
        case HomeService.menu:
          final menu = summaryRef.watch(
            cafeteriaMenuControllerProvider.select(
              (state) => (menus: state.menus, isLoading: state.isLoading),
            ),
          );
          final now = summaryRef.watch(homeCampusTimeProvider);
          final summary = HomeCampusSummary.menu(
            menu.menus,
            now,
            isLoading: menu.isLoading,
          );
          if (!summary.hasMenuChoices) return summary;
          final date = campusDateKey(now);
          final poll = summaryRef.watch(
            mealChoiceProvider(date).select((state) => state.poll),
          );
          return HomeCampusSummary.menu(
            menu.menus,
            now,
            isLoading: menu.isLoading,
            poll: poll,
          );
      }
    });
