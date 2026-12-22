import 'package:hongik_ingan/features/attendance/domain/attendance_submission_result.dart';

enum AttendanceDialogStage { input, processing, result }

class AttendanceDialogState {
  const AttendanceDialogState.input()
    : stage = AttendanceDialogStage.input,
      message = '',
      result = null,
      openSettings = null,
      canRetry = false;

  const AttendanceDialogState.processing(this.message)
    : stage = AttendanceDialogStage.processing,
      result = null,
      openSettings = null,
      canRetry = false;

  const AttendanceDialogState.result(
    AttendanceSubmissionResult value, {
    this.openSettings,
    this.canRetry = false,
  }) : stage = AttendanceDialogStage.result,
       result = value,
       message = '';

  final AttendanceDialogStage stage;
  final String message;
  final AttendanceSubmissionResult? result;

  /// 결과 화면의 주요 행동을 기기 설정 열기로 바꿈.
  final Future<bool> Function()? openSettings;

  /// 전송 전에 실패해 바로 다시 입력할 수 있음.
  final bool canRetry;
}
