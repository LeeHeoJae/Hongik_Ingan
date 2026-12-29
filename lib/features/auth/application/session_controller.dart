import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:hongik_ingan/core/app_config.dart';
import 'package:hongik_ingan/core/logging/logger.dart';
import 'package:hongik_ingan/core/logging/startup_timeline.dart';
import 'package:hongik_ingan/core/network/school_transport.dart';
import 'package:hongik_ingan/core/network/school_transport_provider.dart';
import 'package:hongik_ingan/core/user_dao.dart';
import 'package:hongik_ingan/features/attendance/application/attendance_controller.dart';
import 'package:hongik_ingan/features/attendance/application/attendance_data_source.dart';
import 'package:hongik_ingan/features/attendance/debug/attendance_test_environment.dart';
import 'package:hongik_ingan/features/auth/application/automatic_relogin_policy.dart';
import 'package:hongik_ingan/features/auth/application/credential_operation_queue.dart';
import 'package:hongik_ingan/features/demo/demo_mode.dart';
import 'package:hongik_ingan/features/auth/data/auth_service.dart';
import 'package:hongik_ingan/features/auth/domain/session_status.dart';
import 'package:hongik_ingan/features/auth/domain/login_result.dart';
import 'package:hongik_ingan/features/auth/domain/session_recovery_result.dart';
import 'package:hongik_ingan/features/seat/application/seat_assignment_provider.dart';
import 'package:hongik_ingan/features/student_card/application/student_card_provider.dart';
import 'package:hongik_ingan/features/update/check_update.dart';
import 'package:hongik_ingan/features/update/application/update_check_coordinator.dart';
import 'package:hongik_ingan/features/update/domain/update_check_result.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'session_controller.g.dart';
part 'session_state.dart';

@Riverpod(keepAlive: true)
class SessionController extends _$SessionController {
  SessionController({
    AppConfig? appConfig,
    UserDao? userDao,
    Future<UpdateCheckResult> Function()? updateChecker,
    DateTime Function()? now,
  }) : _appConfig = appConfig ?? AppConfig(),
       _userDao = userDao ?? UserDao(),
       _checkUpdate = updateChecker ?? checkUpdate,
       _now = now ?? DateTime.now;

  late final SchoolTransport _transport;
  late final AuthService _authService;
  final AppConfig _appConfig;
  final UserDao _userDao;
  final Future<UpdateCheckResult> Function() _checkUpdate;
  final DateTime Function() _now;
  late final _updateChecks = UpdateCheckCoordinator(
    checkUpdate: _checkUpdate,
    currentResult: () => state.updateCheck,
    isBusy: () => state.isLoading,
    isActive: () => ref.mounted,
    applyResult: (result) => state = state.copyWith(updateCheck: result),
  );
  int _authGeneration = 0;
  Future<SessionRecoveryResult>? _sessionRecoveryInFlight;
  Future<void>? _sessionClearInFlight;
  final _credentialOperations = CredentialOperationQueue();
  int _credentialRevision = 0;
  (String, String)? _sessionCredentials;
  (String, String)? _pendingSecurityCodeCredentials;
  late final _relogin = AutomaticReloginPolicy(_now);

  DateTime? get automaticReloginRetryAt => _relogin.retryAt;

  void _resetAutomaticRelogin() => _relogin.reset();

  @override
  SessionState build() {
    _transport = ref.watch(schoolTransportProvider);
    _authService = AuthService(_transport, now: _now, reloginAttempts: 3);
    ref.onDispose(() {
      _updateChecks.dispose();
      _sessionCredentials = null;
      _pendingSecurityCodeCredentials = null;
      _authService.invalidateLoginPagePreparation();
    });
    // 로그인 여부나 사용자 ID가 변경되면 출결 상태 초기화
    listenSelf((previous, next) {
      if (previous != null &&
          (previous.isLoggedIn != next.isLoggedIn ||
              previous.userId != next.userId)) {
        if (!next.isLoggedIn ||
            _sessionCredentials?.$1.toUpperCase() !=
                next.userId?.toUpperCase()) {
          _sessionCredentials = null;
        }
        if (!next.isLoggedIn || previous.userId != next.userId) {
          _resetAutomaticRelogin();
          unawaited(ref.read(studentCardClientProvider).resetSession());
        }
        ref.read(attendanceProvider.notifier).resetSession();
      }
    });

    return SessionState(
      rememberMe: _appConfig.rememberMe,
      autoLogin: _appConfig.autoLogin,
      userId: _appConfig.savedId,
    );
  }

  Future<(String?, String?)> initializeApp() async {
    await _appConfig.init();
    StartupTimeline.mark('configLoaded');
    if (!ref.mounted) return (null, null);
    state = state.copyWith(
      rememberMe: _appConfig.rememberMe,
      autoLogin: _appConfig.autoLogin,
      userId: _appConfig.savedId,
    );

    return (_appConfig.savedId, _appConfig.savedPw);
  }

  /// 첫 화면을 기다리지 않고 저장된 설정 확인과 세션 복원을 시작한다.
  ///
  /// main에서 runApp 전에 한 번 부른다. 화면은 [initialRestore]로 결과를 기다린다.
  void beginInitialRestore() {
    if (_initialRestore != null) return;
    final restore = () async {
      final saved = await initializeApp();
      if (!ref.mounted) return;
      await restoreInitialSession(saved.$1 ?? '', saved.$2 ?? '');
    }();
    _initialRestore = restore;
    // 오류는 화면 쪽에서 initialRestore를 기다릴 때 전달된다.
    restore.ignore();
  }

  Future<void>? _initialRestore;

  /// [beginInitialRestore]로 이미 시작한 초기 복원. 시작하지 않았으면 null.
  Future<void>? get initialRestore => _initialRestore;

  Future<void> restoreInitialSession(String id, String pw) async {
    if (!ref.mounted) return;
    if (state.autoLogin) {
      await restoreSessionOrLogin(id, pw);
    } else {
      scheduleUpdateCheck();
    }
  }

  /// 앱 시작 시 저장된 인증 정보를 이용해 초기 로그인 상태를 결정.
  Future<void> restoreSessionOrLogin(String id, String pw) async {
    _authService.invalidateLoginPagePreparation();
    _sessionRecoveryInFlight = null;
    _sessionCredentials = null;
    _resetAutomaticRelogin();
    final generation = ++_authGeneration;
    state = state.copyWith(
      loginStatus: LoginStatus.checkingSession,
      statusMessage: '저장된 로그인 정보를 확인하고 있어요.',
      recoveryPhase: SessionRecoveryPhase.idle,
      userId: id.isEmpty ? state.userId : id,
    );
    final hasCookies = await _transport.hasAuthSession();
    if (!ref.mounted || generation != _authGeneration) return;
    if (hasCookies) {
      ({String body, DateTime receivedAt})? attendancePage;
      void capturePage(String body) =>
          attendancePage = (body: body, receivedAt: _now());
      StartupTimeline.mark('sessionCheckStart');
      final status = await _authService.checkSessionStatus(
        onAttendancePage: capturePage,
      );
      StartupTimeline.mark('sessionCheckDone');
      if (!ref.mounted || generation != _authGeneration) return;
      switch (status) {
        case SessionStatus.valid:
          _appConfig.clearSavedPassword();
          state = state.copyWith(
            isLoggedIn: true,
            loginStatus: LoginStatus.required,
            statusMessage: '저장된 세션으로 로그인했어요.',
            userId: id.isEmpty ? state.userId : id,
          );
          _prefetchLecture(attendancePage);
          scheduleUpdateCheck(delay: const Duration(seconds: 2));
          return;
        case SessionStatus.expired:
        case SessionStatus.integrationError:
          final recovered = await _shareSessionRecovery(
            _recoverAttendanceSession(
              resumeCredentials: (id, pw),
              startingUp: true,
              onAttendancePage: capturePage,
            ),
          );
          if (!ref.mounted || generation != _authGeneration) return;
          if (recovered == SessionRecoveryResult.securityCodeRequired) return;
          if (recovered.isRestored || _relogin.retryAt != null) {
            _appConfig.clearSavedPassword();
            // Keep the saved account context while a transport retry is pending.
            state = state.copyWith(
              isLoggedIn: true,
              loginStatus: LoginStatus.required,
            );
            ref
                .read(attendanceProvider.notifier)
                .markSessionUnverified(retryNotBefore: _relogin.retryAt);
            if (recovered.isRestored) _prefetchLecture(attendancePage);
            scheduleUpdateCheck(delay: const Duration(seconds: 2));
            return;
          }
          final expiredWithoutCredentials =
              status == SessionStatus.expired &&
              state.recoveryPhase ==
                  SessionRecoveryPhase.credentialsUnavailable;
          if (expiredWithoutCredentials) await _clearAuthSession();
          if (!ref.mounted || generation != _authGeneration) return;
          state = state.copyWith(
            isLoggedIn: false,
            loginStatus: expiredWithoutCredentials
                ? LoginStatus.expired
                : LoginStatus.verificationFailed,
            statusMessage: switch (state.recoveryPhase) {
              SessionRecoveryPhase.credentialsUnavailable ||
              SessionRecoveryPhase.credentialsRejected =>
                '${state.recoveryPhase.message}.',
              _ => '학교 연결을 복구하지 못했어요. 잠시 후 다시 시도해 주세요.',
            },
          );
          return;
        case SessionStatus.unknown:
          state = state.copyWith(
            isLoggedIn: false,
            loginStatus: LoginStatus.verificationFailed,
            statusMessage: '네트워크 연결을 확인하고 다시 시도해 주세요.',
          );
          return;
      }
    }
    if (!ref.mounted || generation != _authGeneration) return;

    if (state.rememberMe && id.isNotEmpty && pw.isNotEmpty) {
      await _login(id, pw, automatic: true);
      return;
    }

    state = state.copyWith(
      isLoggedIn: false,
      loginStatus: hasCookies ? LoginStatus.expired : LoginStatus.required,
      statusMessage: hasCookies
          ? '세션이 만료됐어요. 다시 로그인해 주세요.'
          : '서비스를 이용하려면 로그인해 주세요.',
    );
    scheduleUpdateCheck();
  }

  /// 업데이트 체크를 스케줄링.
  ///
  /// 로그인에 비해 중요도가 낮기 때문에 로그인 중에는 업데이트 체크를 뒤로 미룬다.
  void scheduleUpdateCheck({Duration delay = const Duration(seconds: 8)}) =>
      _updateChecks.schedule(delay: delay);

  Future<void> prepareLoginPage({bool Function()? canContinue}) async {
    final generation = _authGeneration;
    final clearing = _sessionClearInFlight;
    if (clearing != null) {
      try {
        await clearing;
      } catch (_) {
        return;
      }
    }
    if (!ref.mounted ||
        generation != _authGeneration ||
        (canContinue != null && !canContinue()) ||
        state.isLoggedIn ||
        state.isLoading ||
        state.isSecurityCodeStage ||
        state.loginStatus == LoginStatus.failed) {
      return;
    }
    await _authService.prepareLoginPage();
  }

  Future<void> _clearAuthSession() async {
    _authService.invalidateLoginPagePreparation();
    final clearing = _transport.clearAuthSession();
    _sessionClearInFlight = clearing;
    try {
      await clearing;
    } finally {
      if (identical(_sessionClearInFlight, clearing)) {
        _sessionClearInFlight = null;
      }
    }
  }

  /// 업데이트 체크.
  Future<void> fetchUpdateInfo({bool userInitiated = false}) =>
      _updateChecks.fetch(userInitiated: userInitiated);

  /// 로그인된 앱이 포그라운드로 복귀할 때 현재 세션을 재검증.
  Future<void> revalidateSessionOnResume(String id, String pw) {
    final active = _sessionRecoveryInFlight;
    if (active != null) return active.then((_) {});
    if (state.isLoading ||
        !state.isLoggedIn ||
        ref.read(demoModeProvider) ||
        ref.read(attendanceProvider.notifier).hasActiveSubmission ||
        ref.read(attendanceProvider.notifier).lectureRetryDelay >
            Duration.zero) {
      return Future.value();
    }
    final request = _revalidateSessionOnResume(id, pw);
    return _shareSessionRecovery(request).then((_) {});
  }

  Future<SessionRecoveryResult> _revalidateSessionOnResume(
    String id,
    String pw,
  ) async {
    final generation = _authGeneration;
    final attendance = ref.read(attendanceProvider.notifier);
    final submissionRevision = attendance.submissionRevision;
    bool canApplyResult() =>
        ref.mounted &&
        generation == _authGeneration &&
        !attendance.hasActiveSubmission &&
        submissionRevision == attendance.submissionRevision;
    ({String body, DateTime receivedAt})? attendancePage;
    void capturePage(String body) =>
        attendancePage = (body: body, receivedAt: _now());
    final status = await _authService.checkSessionStatus(
      onAttendancePage: capturePage,
    );
    // A foreground check must not invalidate attendance that began meanwhile.
    if (!canApplyResult()) return SessionRecoveryResult.cancelled;
    switch (status) {
      case SessionStatus.valid:
        state = state.copyWith(
          isLoggedIn: true,
          loginStatus: LoginStatus.required,
          statusMessage: '세션이 아직 유효해요.',
          recoveryPhase: SessionRecoveryPhase.verifyingLecture,
        );
        _prefetchLecture(attendancePage);
        scheduleUpdateCheck(delay: const Duration(seconds: 2));
        return SessionRecoveryResult.restored;
      case SessionStatus.integrationError:
      case SessionStatus.expired:
        attendance.markSessionUnverified();
        final result = await _recoverAttendanceSession(
          resumeCredentials: (id, pw),
          canApplyResult: canApplyResult,
          onAttendancePage: capturePage,
        );
        if (!canApplyResult()) return result;
        if (result.isRestored) {
          state = state.copyWith(
            recoveryPhase: SessionRecoveryPhase.verifyingLecture,
          );
          _prefetchLecture(attendancePage);
          scheduleUpdateCheck(delay: const Duration(seconds: 2));
        }
        return result;
      case SessionStatus.unknown:
        attendance.markSessionUnverified();
        state = state.copyWith(
          loginStatus: LoginStatus.required,
          recoveryPhase: SessionRecoveryPhase.unavailable,
        );
        return SessionRecoveryResult.temporarilyUnavailable;
    }
  }

  /// Share recovery with concurrent lecture requests and foreground checks.
  ///
  /// 이미 진행 중인 복구에 합류하면 [onAttendancePage]는 호출되지 않는다.
  Future<SessionRecoveryResult> recoverAttendanceSession({
    void Function(String)? onAttendancePage,
  }) {
    final active = _sessionRecoveryInFlight;
    if (active != null) return active;
    if (!state.isLoggedIn || state.isLoading) {
      return Future.value(SessionRecoveryResult.cancelled);
    }
    return _shareSessionRecovery(
      _recoverAttendanceSession(onAttendancePage: onAttendancePage),
    );
  }

  Future<SessionRecoveryResult> _shareSessionRecovery(
    Future<SessionRecoveryResult> request,
  ) {
    late final Future<SessionRecoveryResult> shared;
    shared = request.whenComplete(() {
      if (identical(_sessionRecoveryInFlight, shared)) {
        _sessionRecoveryInFlight = null;
      }
    });
    _sessionRecoveryInFlight = shared;
    return shared;
  }

  Future<SessionRecoveryResult> _recoverAttendanceSession({
    (String, String)? resumeCredentials,
    bool Function()? canApplyResult,
    bool startingUp = false,
    void Function(String)? onAttendancePage,
  }) async {
    final generation = _authGeneration;
    final userId = state.userId;
    bool canContinue() =>
        ref.mounted &&
        generation == _authGeneration &&
        (state.isLoggedIn || startingUp) &&
        (canApplyResult?.call() ?? true);
    final previousPhase = state.recoveryPhase;
    final reloginSnapshot = _relogin.snapshot();
    String? reauthenticationPassword;
    String usePassword(String password) {
      reauthenticationPassword = password;
      return password;
    }

    SessionRecoveryPhase? credentialFailurePhase;
    ref.read(attendanceProvider.notifier).markSessionUnverified();
    String? noPassword(String reason) {
      logMsg(
        'attendance recovery credentialsUnavailable reason=$reason',
        level: LogLevel.info,
      );
      credentialFailurePhase = SessionRecoveryPhase.credentialsUnavailable;
      return null;
    }

    state = state.copyWith(
      loginStatus: LoginStatus.recoveringSession,
      recoveryPhase: SessionRecoveryPhase.restoringSession,
    );
    try {
      final recovered = await _authService.recoverAttendanceSession(
        studentId: userId,
        readPassword: () async {
          if (!canContinue()) return null;
          if (_relogin.blocksAttempt) {
            logMsg(
              'attendance recovery reauthenticationSkipped reason=alreadyAttempted',
              level: LogLevel.info,
            );
            credentialFailurePhase =
                previousPhase == SessionRecoveryPhase.credentialsRejected
                ? previousPhase
                : SessionRecoveryPhase.unavailable;
            return null;
          }
          final sessionCredentials = _sessionCredentials;
          if (sessionCredentials != null &&
              sessionCredentials.$1.toUpperCase() == userId?.toUpperCase()) {
            return usePassword(sessionCredentials.$2);
          }
          if (!state.rememberMe || !state.autoLogin) {
            return noPassword('automaticLoginDisabled');
          }
          if (resumeCredentials case final credentials?) {
            final password =
                credentials.$1.toUpperCase() == userId?.toUpperCase()
                ? credentials.$2
                : null;
            if (password != null && password.isNotEmpty) {
              return usePassword(password);
            }
          }
          (String?, String?) credentials = (null, null);
          final loaded = await _credentialOperations.run(() async {
            if (canContinue() && state.rememberMe && state.autoLogin) {
              credentials = await _userDao.load();
            }
          });
          if (!canContinue() || !state.rememberMe || !state.autoLogin) {
            return null;
          }
          if (!loaded) return noPassword('storageUnavailable');
          final password =
              credentials.$1?.toUpperCase() == userId?.toUpperCase()
              ? credentials.$2
              : null;
          if (password == null || password.isEmpty) {
            return noPassword(
              credentials.$1?.toUpperCase() != userId?.toUpperCase()
                  ? 'missingOrMismatchedStoredAccount'
                  : 'missingStoredPassword',
            );
          }
          return usePassword(password);
        },
        onReauthenticate: () {
          _relogin.recordAttempt();
          state = state.copyWith(recoveryPhase: SessionRecoveryPhase.loggingIn);
        },
        onAttendancePage: onAttendancePage,
        canContinue: canContinue,
      );
      if (!canContinue()) {
        _relogin.restore(reloginSnapshot);
        return SessionRecoveryResult.cancelled;
      }
      if (recovered.isRestored) {
        if (reauthenticationPassword != null && userId != null) {
          _sessionCredentials = (userId, reauthenticationPassword!);
        }
        state = state.copyWith(
          recoveryPhase: SessionRecoveryPhase.verifyingLecture,
        );
        return recovered;
      }
      if (recovered == SessionRecoveryResult.cancelled) {
        _relogin.restore(reloginSnapshot);
        state = state.copyWith(recoveryPhase: previousPhase);
        return recovered;
      }
      if (recovered == SessionRecoveryResult.securityCodeRequired) {
        _resetAutomaticRelogin();
        _pendingSecurityCodeCredentials =
            userId != null &&
                reauthenticationPassword != null &&
                reauthenticationPassword!.isNotEmpty
            ? (userId, reauthenticationPassword!)
            : null;
        state = state.copyWith(
          isLoggedIn: false,
          loginStatus: LoginStatus.securityCodeRequired,
          statusMessage: '보안코드를 입력해 주세요.',
          recoveryPhase: SessionRecoveryPhase.idle,
        );
        return recovered;
      }
      if (recovered == SessionRecoveryResult.retryableFailure) {
        _relogin.scheduleRetryIfAllowed();
      }
      if (recovered == SessionRecoveryResult.loginRequired &&
          state.recoveryPhase == SessionRecoveryPhase.loggingIn) {
        _sessionCredentials = null;
        state = state.copyWith(
          recoveryPhase: SessionRecoveryPhase.credentialsRejected,
        );
      } else if (recovered == SessionRecoveryResult.loginRequired &&
          credentialFailurePhase != null) {
        state = state.copyWith(recoveryPhase: credentialFailurePhase);
      } else if (credentialFailurePhase ==
          SessionRecoveryPhase.credentialsRejected) {
        state = state.copyWith(
          recoveryPhase: SessionRecoveryPhase.credentialsRejected,
        );
      } else {
        state = state.copyWith(recoveryPhase: SessionRecoveryPhase.unavailable);
      }
      ref
          .read(attendanceProvider.notifier)
          .markSessionUnverified(retryNotBefore: _relogin.retryAt);
      return SessionRecoveryResult.temporarilyUnavailable;
    } catch (_) {
      if (!canContinue()) return SessionRecoveryResult.cancelled;
      state = state.copyWith(recoveryPhase: SessionRecoveryPhase.unavailable);
      ref.read(attendanceProvider.notifier).markSessionUnverified();
      return SessionRecoveryResult.temporarilyUnavailable;
    } finally {
      if (ref.mounted &&
          generation == _authGeneration &&
          state.loginStatus != LoginStatus.securityCodeRequired &&
          (state.isLoggedIn || startingUp)) {
        state = state.copyWith(
          loginStatus: LoginStatus.required,
          recoveryPhase: !canContinue() ? previousPhase : state.recoveryPhase,
        );
      }
    }
  }

  Future<void> requestSessionLogin() async {
    _sessionCredentials = null;
    _pendingSecurityCodeCredentials = null;
    _resetAutomaticRelogin();
    _sessionRecoveryInFlight = null;
    _authGeneration++;
    state = state.copyWith(
      isLoggedIn: false,
      loginStatus: LoginStatus.expired,
      statusMessage: '다시 로그인해 주세요.',
      recoveryPhase: SessionRecoveryPhase.idle,
    );
    await _clearAuthSession();
  }

  void confirmAttendanceSession() {
    if (state.isLoggedIn) {
      _resetAutomaticRelogin();
      if (state.recoveryPhase != SessionRecoveryPhase.idle) {
        state = state.copyWith(recoveryPhase: SessionRecoveryPhase.idle);
      }
    }
  }

  void markAttendanceRecoveryUnavailable() {
    if (state.recoveryPhase == SessionRecoveryPhase.verifyingLecture) {
      state = state.copyWith(recoveryPhase: SessionRecoveryPhase.unavailable);
    }
  }

  /// 로그인 시도
  Future<LoginResult> login(String id, String pw, {String? securityCode}) =>
      _login(id, pw, securityCode: securityCode);

  void invalidateSecurityCodeChallenge() {
    _pendingSecurityCodeCredentials = null;
    if (state.loginStatus != LoginStatus.securityCodeRequired) return;
    _authGeneration++;
    _resetAutomaticRelogin();
    state = state.copyWith(
      loginStatus: LoginStatus.required,
      statusMessage: '서비스를 이용하려면 로그인해 주세요.',
    );
  }

  Future<LoginResult> _login(
    String id,
    String pw, {
    bool automatic = false,
    String? securityCode,
  }) async {
    var effectiveId = id.trim();
    var effectivePw = pw;
    if (securityCode != null && (effectiveId.isEmpty || effectivePw.isEmpty)) {
      final pending = _pendingSecurityCodeCredentials;
      if (pending != null &&
          (effectiveId.isEmpty ||
              effectiveId.toUpperCase() == pending.$1.toUpperCase())) {
        if (effectiveId.isEmpty) effectiveId = pending.$1;
        if (effectivePw.isEmpty) effectivePw = pending.$2;
      }
    }
    if (effectiveId.isEmpty || effectivePw.isEmpty) {
      return const LoginResult.failure(
        LoginFailureKind.invalidInput,
        '학번과 비밀번호를 모두 입력해 주세요.',
      );
    }
    if (isDemoLogin(effectiveId, effectivePw)) return _loginDemo();
    _sessionRecoveryInFlight = null;
    _sessionCredentials = null;
    if (securityCode == null) {
      _pendingSecurityCodeCredentials = null;
    }
    _resetAutomaticRelogin();
    _updateChecks.cancelScheduled();
    final generation = ++_authGeneration;
    ref.read(attendanceProvider.notifier).resetSession();
    state = state.copyWith(
      isLoggedIn: false,
      loginStatus: automatic
          ? LoginStatus.automaticLogin
          : securityCode != null
          ? LoginStatus.verifyingSecurityCode
          : LoginStatus.loggingIn,
      statusMessage: automatic
          ? '자동으로 로그인하고 있어요.'
          : securityCode != null
          ? '보안코드를 확인하고 있어요.'
          : '로그인하고 있어요.',
      recoveryPhase: SessionRecoveryPhase.idle,
    );
    ({String body, DateTime receivedAt})? attendancePage;
    final result = await _authService.login(
      effectiveId,
      effectivePw,
      securityCode: securityCode,
      usePreparedLogin: !automatic && securityCode == null,
      canContinue: () => ref.mounted && generation == _authGeneration,
      onAttendancePage: (body) =>
          attendancePage = (body: body, receivedAt: _now()),
    );
    if (!ref.mounted || generation != _authGeneration) {
      return const LoginResult.cancelled();
    }
    if (result.isSuccess) {
      _pendingSecurityCodeCredentials = null;
      final saved = await _credentialOperations.run(() async {
        if (!ref.mounted ||
            generation != _authGeneration ||
            !state.rememberMe) {
          return;
        }
        try {
          await _userDao.save(effectiveId, effectivePw);
        } catch (_) {
          _appConfig.clearSavedCredentials();
          await _userDao.delete();
          rethrow;
        }
      });
      if (!ref.mounted || generation != _authGeneration) {
        return const LoginResult.cancelled();
      }
      _appConfig.clearSavedPassword();
      _sessionCredentials = (effectiveId, effectivePw);
      state = state.copyWith(
        isLoggedIn: true,
        loginStatus: LoginStatus.required,
        recoveryPhase: SessionRecoveryPhase.verifyingLecture,
        statusMessage: saved
            ? '로그인했어요. 세션을 활성화했어요.'
            : '로그인했지만 로그인 정보 저장에 실패했어요.',
        userId: effectiveId,
      );
      _prefetchLecture(attendancePage);
      scheduleUpdateCheck(delay: const Duration(seconds: 2));
    } else if (result.needsSecurityCode) {
      _pendingSecurityCodeCredentials = (effectiveId, effectivePw);
      state = state.copyWith(
        isLoggedIn: false,
        loginStatus: LoginStatus.securityCodeRequired,
        statusMessage: '보안코드를 입력해 주세요.',
      );
    } else {
      if (securityCode == null) {
        _pendingSecurityCodeCredentials = null;
      }
      state = state.copyWith(
        isLoggedIn: false,
        loginStatus: securityCode == null
            ? LoginStatus.failed
            : LoginStatus.securityCodeRequired,
        statusMessage: result.displayMessage,
      );
      scheduleUpdateCheck();
    }
    return result;
  }

  /// 학교에 로그인하지 않고 예시 데이터로 로그인 상태를 만든다. 아무것도 저장하지 않는다.
  LoginResult _loginDemo() {
    _sessionRecoveryInFlight = null;
    _sessionCredentials = null;
    _pendingSecurityCodeCredentials = null;
    _resetAutomaticRelogin();
    _updateChecks.cancelScheduled();
    _authGeneration++;
    ref.read(attendanceProvider.notifier).resetSession();
    _setDemoMode(true);
    state = state.copyWith(
      isLoggedIn: true,
      loginStatus: LoginStatus.required,
      recoveryPhase: SessionRecoveryPhase.verifyingLecture,
      statusMessage: '체험 모드로 로그인했어요.',
      userId: demoId,
    );
    _prefetchLecture();
    scheduleUpdateCheck(delay: const Duration(seconds: 2));
    return const LoginResult.success();
  }

  void _setDemoMode(bool enabled) {
    ref.read(demoModeProvider.notifier).set(enabled);
    ref
        .read(attendanceDataSourceOverrideProvider.notifier)
        .setSource(
          enabled
              ? createAttendanceFixtureSource(AttendanceTestTransport())
              : null,
        );
  }

  void _prefetchLecture([({String body, DateTime receivedAt})? page]) {
    final attendance = ref.read(attendanceProvider.notifier);
    if (page != null &&
        attendance.useAttendancePage(page.body, page.receivedAt)) {
      return;
    }
    unawaited(attendance.fetchLecture(forceRefresh: page != null));
  }

  Future<void> onRememberMeChanged(bool value) {
    if (!value) {
      _appConfig.clearSavedCredentials();
      state = state.copyWith(rememberMe: value, autoLogin: false);
    } else {
      state = state.copyWith(rememberMe: value);
    }
    return _persistCredentialSettings(
      rememberMe: state.rememberMe,
      autoLogin: state.autoLogin,
    );
  }

  Future<void> onAutoLoginChanged(bool value) {
    if (value) {
      state = state.copyWith(autoLogin: value, rememberMe: true);
    } else {
      state = state.copyWith(autoLogin: value);
    }
    return _persistCredentialSettings(
      rememberMe: state.rememberMe,
      autoLogin: state.autoLogin,
    );
  }

  Future<void> _persistCredentialSettings({
    required bool rememberMe,
    required bool autoLogin,
  }) async {
    final revision = ++_credentialRevision;
    final generation = _authGeneration;
    final saved = await _credentialOperations.run(() async {
      if (rememberMe) {
        await _appConfig.setRememberMe(true);
        await _appConfig.setAutoLogin(autoLogin);
      } else {
        try {
          await _appConfig.setAutoLogin(false);
          await _appConfig.setRememberMe(false);
        } finally {
          // Forgetting credentials must still be attempted if preferences fail.
          await _userDao.delete();
        }
      }
    });
    if (!saved &&
        ref.mounted &&
        revision == _credentialRevision &&
        generation == _authGeneration) {
      state = state.copyWith(
        rememberMe: _appConfig.rememberMe,
        autoLogin: _appConfig.rememberMe && _appConfig.autoLogin,
        statusMessage: '로그인 정보 설정을 저장하지 못했어요. 다시 시도해 주세요.',
      );
    }
  }

  /// Returns credentials for the signed-in account from memory or secure storage.
  Future<(String, String)?> resolveCurrentCredentials() async {
    final userId = state.userId;
    if (!state.isLoggedIn || userId == null || userId.isEmpty) {
      return null;
    }
    if (ref.read(demoModeProvider)) return (demoId, demoPassword);
    if (!state.rememberMe) return null;
    final normalizedId = userId.toUpperCase();
    final session = _sessionCredentials;
    if (session != null &&
        session.$1.toUpperCase() == normalizedId &&
        session.$2.isNotEmpty) {
      return (session.$1.toUpperCase(), session.$2);
    }
    (String?, String?) stored = (null, null);
    final loaded = await _credentialOperations.run(() async {
      if (!ref.mounted || !state.isLoggedIn || !state.rememberMe) return;
      stored = await _userDao.load();
    });
    if (!loaded || !ref.mounted || !state.isLoggedIn) return null;
    final currentId = state.userId?.toUpperCase();
    final storedId = stored.$1?.toUpperCase();
    final storedPw = stored.$2;
    if (currentId != normalizedId ||
        storedId != normalizedId ||
        storedPw == null ||
        storedPw.isEmpty) {
      return null;
    }
    return (storedId!, storedPw);
  }

  Future<void> logout() async {
    if (ref.read(demoModeProvider)) {
      // 저장된 로그인 정보와 설정은 체험 모드와 무관하므로 그대로 둔다.
      _authGeneration++;
      ref.read(attendanceProvider.notifier).resetSession();
      _setDemoMode(false);
      state = state.copyWith(
        isLoggedIn: false,
        loginStatus: LoginStatus.required,
        statusMessage: '로그아웃했어요.',
        recoveryPhase: SessionRecoveryPhase.idle,
      );
      unawaited(ref.read(seatReminderSchedulerProvider).cancel());
      scheduleUpdateCheck();
      return;
    }
    _appConfig.clearSavedPassword();
    _sessionRecoveryInFlight = null;
    _sessionCredentials = null;
    _pendingSecurityCodeCredentials = null;
    _resetAutomaticRelogin();
    unawaited(ref.read(studentCardClientProvider).resetSession());
    final generation = ++_authGeneration;
    ref.read(attendanceProvider.notifier).resetSession();
    state = state.copyWith(
      isLoggedIn: false,
      loginStatus: LoginStatus.required,
      autoLogin: false,
      statusMessage: '로그아웃했어요.',
      recoveryPhase: SessionRecoveryPhase.idle,
    );
    unawaited(ref.read(seatReminderSchedulerProvider).cancel());
    final preferences = _persistCredentialSettings(
      rememberMe: state.rememberMe,
      autoLogin: false,
    );
    await _clearAuthSession();
    await preferences;
    if (!ref.mounted || generation != _authGeneration) return;
    scheduleUpdateCheck();
  }
}
