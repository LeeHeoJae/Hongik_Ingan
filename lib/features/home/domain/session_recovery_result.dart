enum SessionRecoveryResult {
  restored,
  temporarilyUnavailable,
  retryableFailure,
  loginRequired,
  securityCodeRequired,
  cancelled;

  bool get isRestored => this == restored;
}

enum SessionRecoveryPhase {
  idle,
  restoringSession,
  loggingIn,
  verifyingLecture,
  unavailable,
  credentialsUnavailable,
  credentialsRejected;

  bool get isActive => switch (this) {
    restoringSession || loggingIn || verifyingLecture => true,
    _ => false,
  };

  /// 상태 제목으로 쓰므로 마침표를 붙이지 않는다.
  String? get message => switch (this) {
    idle => null,
    restoringSession => '학교 연결을 복구하고 있어요',
    loggingIn => '로그인 연결을 복구하고 있어요',
    verifyingLecture => '수업 정보를 확인하고 있어요',
    unavailable => '학교 연결을 복구하지 못했어요',
    credentialsUnavailable => '자동 로그인에 사용할 정보가 없어요',
    credentialsRejected => '로그인 정보를 다시 확인해야 해요',
  };
}
