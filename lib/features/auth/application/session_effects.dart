import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 세션이 바뀔 때 다른 기능이 맞춰야 하는 일.
///
/// auth가 다른 기능을 가져다 쓰지 않도록 여기에는 약속만 두고, 구현은 main에서 넣는다.
abstract interface class SessionEffects {
  /// 출결을 제출하는 중인지. 그동안에는 세션을 다시 확인하지 않는다.
  bool get hasActiveSubmission;

  /// 출결 제출을 시작할 때마다 달라지는 번호.
  int get submissionRevision;

  /// 출결을 다시 조회하기까지 남은 시간.
  Duration get lectureRetryDelay;

  /// 이전 세션에서 받은 출결을 지운다.
  void resetAttendance();

  /// 출결은 남겨 두고, 세션을 확인하지 못한 오래된 정보로 표시한다.
  void markAttendanceUnverified({DateTime? retryNotBefore});

  /// 출결을 조회한다. 세션을 확인하면서 받은 [page]가 있으면 다시 요청하지 않고 쓴다.
  void prefetchLecture([({String body, DateTime receivedAt})? page]);

  /// 체험 모드의 예시 출결로 바꾸거나 되돌린다.
  void useSampleAttendance(bool enabled);

  /// 학생증 서버의 로그인 상태를 지운다.
  void resetStudentCard();

  /// 예약한 좌석 알림을 취소한다. 세션이 만료됐을 때는 부르지 않는다.
  void cancelSeatReminder();
}

final sessionEffectsProvider = Provider<SessionEffects>((ref) {
  throw StateError('sessionEffectsProvider must be overridden in main().');
});
