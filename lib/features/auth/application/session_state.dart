part of 'session_controller.dart';

enum LoginStatus {
  required,
  checkingSession,
  loggingIn,
  automaticLogin,
  recoveringSession,
  securityCodeRequired,
  verifyingSecurityCode,
  failed,
  expired,
  verificationFailed,
}

@immutable
class SessionState {
  const SessionState({
    this.isLoggedIn = false,
    this.loginStatus = LoginStatus.required,
    this.statusMessage = '서비스를 이용하려면 로그인해 주세요.',
    this.rememberMe = false,
    this.autoLogin = false,
    this.userId,
    this.recoveryPhase = SessionRecoveryPhase.idle,
    this.updateCheck = const UpdateCheckResult.idle(),
  });

  bool get isLoading => switch (loginStatus) {
    LoginStatus.checkingSession ||
    LoginStatus.loggingIn ||
    LoginStatus.verifyingSecurityCode ||
    LoginStatus.automaticLogin ||
    LoginStatus.recoveringSession => true,
    _ => false,
  };

  bool get isSecurityCodeStage =>
      loginStatus == LoginStatus.securityCodeRequired ||
      loginStatus == LoginStatus.verifyingSecurityCode;

  final bool isLoggedIn;
  final LoginStatus loginStatus;
  final String statusMessage;
  final bool rememberMe;
  final bool autoLogin;
  final String? userId;
  final SessionRecoveryPhase recoveryPhase;
  final UpdateCheckResult updateCheck;

  SessionState copyWith({
    bool? isLoggedIn,
    LoginStatus? loginStatus,
    String? statusMessage,
    bool? rememberMe,
    bool? autoLogin,
    String? userId,
    SessionRecoveryPhase? recoveryPhase,
    UpdateCheckResult? updateCheck,
  }) {
    return SessionState(
      isLoggedIn: isLoggedIn ?? this.isLoggedIn,
      loginStatus: loginStatus ?? this.loginStatus,
      statusMessage: statusMessage ?? this.statusMessage,
      rememberMe: rememberMe ?? this.rememberMe,
      autoLogin: autoLogin ?? this.autoLogin,
      userId: userId ?? this.userId,
      recoveryPhase: recoveryPhase ?? this.recoveryPhase,
      updateCheck: updateCheck ?? this.updateCheck,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SessionState &&
          isLoggedIn == other.isLoggedIn &&
          loginStatus == other.loginStatus &&
          statusMessage == other.statusMessage &&
          rememberMe == other.rememberMe &&
          autoLogin == other.autoLogin &&
          userId == other.userId &&
          recoveryPhase == other.recoveryPhase &&
          updateCheck == other.updateCheck;

  @override
  int get hashCode => Object.hash(
    isLoggedIn,
    loginStatus,
    statusMessage,
    rememberMe,
    autoLogin,
    userId,
    recoveryPhase,
    updateCheck,
  );
}
