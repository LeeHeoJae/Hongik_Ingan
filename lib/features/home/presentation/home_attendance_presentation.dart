import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hongik_ingan/features/attendance/application/attendance_controller.dart';
import 'package:hongik_ingan/features/attendance/domain/attendance_request_record.dart';
import 'package:hongik_ingan/features/home/domain/session_recovery_result.dart';

import 'widgets/home_attendance_density.dart';

/// The displayed snapshot shared by the attendance body and its space budget.
class HomeAttendancePresentation {
  const HomeAttendancePresentation({
    required this.isLoggedIn,
    required this.recovering,
    required this.userId,
    required this.attendance,
    required this.history,
    this.held = false,
    this.recoveryPhase = SessionRecoveryPhase.idle,
    this.sessionLoading = false,
  });

  final bool isLoggedIn;
  final bool recovering;
  final String? userId;
  final AttendanceState attendance;
  final AsyncValue<List<AttendanceRequestRecord>>? history;
  final bool held;
  final SessionRecoveryPhase recoveryPhase;
  final bool sessionLoading;

  // 기록이 없거나 아직 읽는 중이면 제목만 남지 않게 요약 전체를 뺀다.
  bool get showHistory =>
      userId != null &&
      (history?.asData?.value.isNotEmpty ?? history?.hasError ?? false) &&
      attendance.submissionResult == null &&
      (attendance.currentLecture == null || attendance.error != null);

  // Count only gaps rendered by HomeAttendancePanel in this presentation.
  double heightReduction(HomeAttendanceDensity density) {
    var sectionGaps = 0;
    var contentGaps = 1; // Gap before the primary action.
    var itemGaps = 0;
    if (isLoggedIn) {
      sectionGaps++; // Account divider to status.
      if (attendance.hasDisplayLecture) itemGaps++; // Lecture name to time.
      if (showHistory) {
        sectionGaps++; // Status to recent requests.
        if ((history?.asData?.value.length ?? 0) > 1) contentGaps++;
      }
    } else if (!recovering) {
      contentGaps += 2; // Status to ID to password.
      itemGaps++; // Password to login options.
    }
    const regular = HomeAttendanceDensity.regular;
    return density.heightReduction +
        sectionGaps * (regular.sectionGap - density.sectionGap) +
        contentGaps * (regular.contentGap - density.contentGap) +
        itemGaps * (regular.itemGap - density.itemGap);
  }
}

/// Keeps the displayed data stable until the interaction and keyboard close.
class HomeAttendancePresentationHold {
  bool _active = false;
  bool _untilKeyboardCloses = false;
  String? _userId;
  AttendanceState? _attendance;
  AsyncValue<List<AttendanceRequestRecord>>? _history;

  bool get active => _active;
  bool get needsKeyboard => _active || _untilKeyboardCloses;

  void updateInteraction(bool active, HomeAttendancePresentation live) {
    _active = active;
    if (active) {
      _untilKeyboardCloses = true;
      _attendance ??= live.attendance;
      _userId = live.userId;
      if (_userId != null) _history ??= live.history;
    }
  }

  bool resolveKeyboard(double inset) {
    final hold = _active || (_untilKeyboardCloses && inset > 0);
    if (!hold) {
      _attendance = null;
      _history = null;
      _userId = null;
      _untilKeyboardCloses = false;
    }
    return hold;
  }

  HomeAttendancePresentation resolve(HomeAttendancePresentation live) {
    if (!live.isLoggedIn || live.userId != _userId || _attendance == null) {
      return live;
    }
    return HomeAttendancePresentation(
      isLoggedIn: live.isLoggedIn,
      recovering: live.recovering,
      recoveryPhase: live.recoveryPhase,
      sessionLoading: live.sessionLoading,
      userId: live.userId,
      attendance: _attendance!,
      history: _history,
      held: true,
    );
  }
}
