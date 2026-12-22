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

  Future<SeatAssignment> fetchAssignment({
    required String studentId,
    required String password,
  }) async {
    final now = _now();
    final endDate = campusDateKey(now);
    final startDate = campusDateKey(now.subtract(const Duration(days: 30)));
    final List<HeyoungPushMessage> messages;
    try {
      messages = await _heyoungClient.fetchPushMessages(
        studentId: studentId,
        password: password,
        startDate: startDate,
        endDate: endDate,
      );
    } on StudentCardFailure catch (error) {
      throw _mapFailure(error);
    }

    return parseSeatAssignmentFromMessages(messages: messages, now: now);
  }

  SeatAssignmentException _mapFailure(StudentCardFailure failure) {
    final kind = switch (failure.kind) {
      StudentCardFailureKind.credentialsRequired =>
        SeatAssignmentFailureKind.credentialsRequired,
      StudentCardFailureKind.authenticationFailed =>
        SeatAssignmentFailureKind.authRejected,
      StudentCardFailureKind.networkError =>
        SeatAssignmentFailureKind.networkError,
      StudentCardFailureKind.protocolError =>
        SeatAssignmentFailureKind.parseError,
    };
    return SeatAssignmentException(
      kind: kind,
      message: failure.message,
      debugDetail: failure.debugDetail,
    );
  }
}
