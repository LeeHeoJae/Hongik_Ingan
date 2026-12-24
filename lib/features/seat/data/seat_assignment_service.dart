import 'package:hongik_ingan/core/time/campus_clock.dart';

import '../../student_card/data/heyoung_student_card_client.dart';
import '../../student_card/domain/student_card_models.dart';
import '../domain/seat_assignment.dart';
import 'seat_assignment_parser.dart';

/// Looks up the signed-in student's reading room seat assignment from
/// Heyoung's push notification inbox (`HMS0102S01`).
class SeatAssignmentService {
  SeatAssignmentService({
    required this._heyoungClient,
    DateTime Function()? now,
  }) : _now = now ?? currentCampusTime;

  final HeyoungStudentCardClient _heyoungClient;
  final DateTime Function() _now;

  static const _pushLookbackDays = 3;

  Future<SeatAssignment> fetchAssignment({
    required String studentId,
    required String password,
  }) async {
    final now = _now();
    final endDate = campusDateKey(now);
    final startDate = campusDateKey(
      now.subtract(const Duration(days: _pushLookbackDays)),
    );
    final List<HeyoungPushMessage> messages;
    try {
      messages = await _heyoungClient.fetchPushMessages(
        studentId: studentId,
        password: password,
        startDate: startDate,
        endDate: endDate,
        filter: isLibrarySeatPushMessage,
      );
    } on StudentCardFailure catch (error) {
      throw _mapFailure(error);
    }

    return parseSeatAssignmentFromMessages(messages: messages, now: now);
  }

  SeatAssignmentException _mapFailure(StudentCardFailure failure) {
    final (kind, message) = switch (failure.kind) {
      StudentCardFailureKind.credentialsRequired => (
        SeatAssignmentFailureKind.credentialsRequired,
        '로그아웃한 뒤 정보 저장을 켜고 다시 로그인해 주세요.',
      ),
      StudentCardFailureKind.authenticationFailed => (
        SeatAssignmentFailureKind.authRejected,
        '헤이영 로그인을 완료하지 못했어요. 다시 시도해 주세요.',
      ),
      StudentCardFailureKind.networkError => (
        SeatAssignmentFailureKind.networkError,
        '헤이영 서버와 통신하지 못했어요.',
      ),
      StudentCardFailureKind.protocolError => (
        SeatAssignmentFailureKind.parseError,
        '좌석 배정 정보를 불러오지 못했어요. 잠시 후 다시 시도해 주세요.',
      ),
    };
    return SeatAssignmentException(
      kind: kind,
      message: message,
      debugDetail: failure.debugDetail,
    );
  }
}
