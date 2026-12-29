import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hongik_ingan/features/attendance/application/attendance_controller.dart';
import 'package:hongik_ingan/features/attendance/application/attendance_data_source.dart';
import 'package:hongik_ingan/features/attendance/debug/attendance_test_environment.dart';
import 'package:hongik_ingan/features/auth/application/session_effects.dart';
import 'package:hongik_ingan/features/seat/application/seat_assignment_provider.dart';
import 'package:hongik_ingan/features/student_card/application/student_card_provider.dart';

/// 세션의 변화를 출결, 학생증, 좌석 알림에 전한다.
class AppSessionEffects implements SessionEffects {
  const AppSessionEffects(this._ref);

  final Ref _ref;

  AttendanceController get _attendance =>
      _ref.read(attendanceProvider.notifier);

  @override
  bool get hasActiveSubmission => _attendance.hasActiveSubmission;

  @override
  int get submissionRevision => _attendance.submissionRevision;

  @override
  Duration get lectureRetryDelay => _attendance.lectureRetryDelay;

  @override
  void resetAttendance() => _attendance.resetSession();

  @override
  void markAttendanceUnverified({DateTime? retryNotBefore}) =>
      _attendance.markSessionUnverified(retryNotBefore: retryNotBefore);

  @override
  void prefetchLecture([({String body, DateTime receivedAt})? page]) {
    final attendance = _attendance;
    if (page != null &&
        attendance.useAttendancePage(page.body, page.receivedAt)) {
      return;
    }
    unawaited(attendance.fetchLecture(forceRefresh: page != null));
  }

  @override
  void useSampleAttendance(bool enabled) => _ref
      .read(attendanceDataSourceOverrideProvider.notifier)
      .setSource(
        enabled
            ? createAttendanceFixtureSource(AttendanceTestTransport())
            : null,
      );

  @override
  void resetStudentCard() =>
      unawaited(_ref.read(studentCardClientProvider).resetSession());

  @override
  void cancelSeatReminder() =>
      unawaited(_ref.read(seatReminderSchedulerProvider).cancel());
}
