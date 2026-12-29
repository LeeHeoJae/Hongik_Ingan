import 'dart:convert';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:hongik_ingan/core/logging/logger.dart';
import 'package:hongik_ingan/core/network/attendance_session_response.dart';
import 'package:hongik_ingan/core/network/school_log_interceptor.dart';
import 'package:hongik_ingan/core/network/school_request_options.dart';

import '../../../core/network/school_transport.dart';
import '../domain/session_status.dart';
import '../domain/login_result.dart';
import '../domain/session_recovery_result.dart';

part 'auth_session_models.dart';

class AuthService {
  AuthService(
    this._transport, {
    DateTime Function()? now,
    this.reloginAttempts = 1,
  }) : _now = now ?? DateTime.now;

  final SchoolTransport _transport;
  final DateTime Function() _now;

  /// 로그인 직후 활성화가 SSO 오류로 실패할 때 즉시 반복할 최대 로그인 횟수.
  final int reloginAttempts;
  static const _loginPageLifetime = Duration(minutes: 1);
  Future<void>? _loginPageInFlight;
  DateTime? _loginPagePreparedAt;
  int _loginPageGeneration = 0;

  Future<void> _requestLoginPage(SchoolHttpTransport http) async {
    await http.get(
      'https://my.hongik.ac.kr/my/login.do',
      options: const SchoolRequestOptions(
        timeoutProfile: NetworkTimeoutProfile.loginPage,
      ),
    );
  }

  Future<void> prepareLoginPage() async {
    if (_loginPageInFlight != null || _hasFreshLoginPage) return;
    final generation = _loginPageGeneration;
    final request = _requestLoginPage(_transport);
    _loginPageInFlight = request;
    try {
      await request;
      if (generation == _loginPageGeneration) {
        _loginPagePreparedAt = _now();
      }
    } catch (_) {
      // Preparation is optional; an explicit login can retry it.
    } finally {
      if (identical(_loginPageInFlight, request)) _loginPageInFlight = null;
    }
  }

  bool get _hasFreshLoginPage {
    final preparedAt = _loginPagePreparedAt;
    if (preparedAt == null) return false;
    final age = _now().difference(preparedAt);
    return !age.isNegative && age < _loginPageLifetime;
  }

  void invalidateLoginPagePreparation() {
    _loginPageGeneration++;
    _loginPageInFlight = null;
    _loginPagePreparedAt = null;
  }

  /// 미리 받아 둔 로그인 페이지를 쓸 수 있으면 true.
  Future<bool> _takePreparedLogin({required bool usePreparedLogin}) async {
    final pending = usePreparedLogin ? _loginPageInFlight : null;
    final ready = usePreparedLogin && _hasFreshLoginPage;
    invalidateLoginPagePreparation();
    if (pending != null) {
      logMsg('login page preparation=in_flight', level: LogLevel.info);
      await pending;
    } else if (ready) {
      logMsg('login page preparation=reused', level: LogLevel.info);
    } else {
      logMsg('login page preparation=fresh', level: LogLevel.info);
    }
    return pending != null || ready;
  }

  /// 로그인 단계를 보낼 전송 계층. 웹은 모든 단계를 한 번에 실행해 둔다.
  Future<SchoolHttpTransport> _openLogin(
    Map<String, String> loginData, {
    required bool includeLoginPage,
  }) async {
    final SchoolHttpTransport transport = _transport;
    if (transport is! BundledLoginTransport) return transport;
    try {
      return await (transport as BundledLoginTransport).bundleLogin(
        loginData,
        includeLoginPage: includeLoginPage,
      );
    } on DioException catch (e) {
      // 이 기능이 없는 이전 배포로 되돌린 프록시는 400을 준다. 그때는 단계별로 로그인한다.
      if (e.response?.statusCode != 400) rethrow;
      logMsg('bundled login unavailable; using steps', level: LogLevel.info);
      return transport;
    }
  }

  /// Reauthenticate directly when credentials are available; otherwise fall
  /// back to reusing SSO cookies via attendance session activation.
  Future<SessionRecoveryResult> recoverAttendanceSession({
    String? studentId,
    Future<String?> Function()? readPassword,
    void Function()? onReauthenticate,
    void Function(String)? onAttendancePage,
    required bool Function() canContinue,
  }) async {
    if (!canContinue()) return SessionRecoveryResult.cancelled;
    final hasStudentId = studentId != null && studentId.isNotEmpty;
    final recoveryPassword = hasStudentId ? await readPassword?.call() : null;
    if (!canContinue()) return SessionRecoveryResult.cancelled;
    if (hasStudentId &&
        recoveryPassword != null &&
        recoveryPassword.isNotEmpty) {
      logMsg('attendance recovery stage=reauthenticate', level: LogLevel.info);
      onReauthenticate?.call();
      final result = await login(
        studentId,
        recoveryPassword,
        canContinue: canContinue,
        onAttendancePage: onAttendancePage,
      );
      logMsg(
        'attendance recovery result=${result.isSuccess ? 'restored' : 'failed'}',
        level: LogLevel.info,
      );
      if (!canContinue() || result.isCancelled) {
        return SessionRecoveryResult.cancelled;
      }
      if (result.isSuccess) return SessionRecoveryResult.restored;
      if (result.needsSecurityCode) {
        return SessionRecoveryResult.securityCodeRequired;
      }
      if (result.retryable) return SessionRecoveryResult.retryableFailure;
      return result.failureKind == LoginFailureKind.credentials
          ? SessionRecoveryResult.loginRequired
          : SessionRecoveryResult.temporarilyUnavailable;
    }

    try {
      await _activateAttendanceSession(
        _transport,
        canContinue: canContinue,
        onAttendancePage: onAttendancePage,
      );
      logMsg('attendance recovery result=reactivated', level: LogLevel.info);
      return canContinue()
          ? SessionRecoveryResult.restored
          : SessionRecoveryResult.cancelled;
    } on AttendanceSessionException catch (error) {
      logMsg(
        'attendance recovery activationRejected '
        'sessionExpired=${error.sessionExpired} '
        'ssoIntegrationError=${error.ssoIntegrationError}',
        level: LogLevel.info,
      );
      if (!canContinue()) return SessionRecoveryResult.cancelled;
      if (!error.sessionExpired && !error.ssoIntegrationError) {
        return SessionRecoveryResult.temporarilyUnavailable;
      }
      logMsg(
        'attendance recovery result=skipped reason=noEligibleCredentials',
        level: LogLevel.info,
      );
      return error.sessionExpired
          ? SessionRecoveryResult.loginRequired
          : SessionRecoveryResult.temporarilyUnavailable;
    } catch (e, stack) {
      logMsg(
        '출결 세션 복구 실패: $e',
        level: LogLevel.error,
        error: e,
        stackTrace: stack,
      );
      return canContinue()
          ? SessionRecoveryResult.temporarilyUnavailable
          : SessionRecoveryResult.cancelled;
    }
  }

  /// 로그인 시도.
  ///
  /// 웹 프록시는 요청마다 출구 IP가 달라질 수 있고, 출결 서버는 로그인한 IP와
  /// 다른 IP의 요청을 SSO 오류로 거부한다. 이때만 [reloginAttempts]번까지 로그인부터
  /// 다시 한다. 보안코드 로그인은 같은 코드를 다시 보내지 않는다.
  Future<LoginResult> login(
    String studentId,
    String password, {
    String? securityCode,
    bool Function()? canContinue,
    bool usePreparedLogin = false,
    void Function(String)? onAttendancePage,
  }) async {
    for (var attempt = 1; ; attempt++) {
      final result = await _loginOnce(
        studentId,
        password,
        securityCode: securityCode,
        canContinue: canContinue,
        usePreparedLogin: usePreparedLogin && attempt == 1,
        onAttendancePage: onAttendancePage,
      );
      if (!result.isSsoIntegrationFailure ||
          securityCode != null ||
          attempt >= reloginAttempts ||
          !(canContinue?.call() ?? true)) {
        return result;
      }
      logMsg(
        'login retry reason=ssoIntegrationError attempt=${attempt + 1}',
        level: LogLevel.info,
      );
    }
  }

  /// RTT 절감을 위해 로그인에 실패하더라도 로그인 요청은 보낸다.
  Future<LoginResult> _loginOnce(
    String studentId,
    String password, {
    String? securityCode,
    bool Function()? canContinue,
    required bool usePreparedLogin,
    void Function(String)? onAttendancePage,
  }) async {
    if (canContinue != null && !canContinue()) {
      return const LoginResult.cancelled();
    }
    if (securityCode != null && !isValidSecurityCode(securityCode)) {
      return const LoginResult.failure(
        LoginFailureKind.invalidInput,
        '보안코드 6자리를 입력해 주세요.',
      );
    }
    try {
      final loginData = {'USER_ID': studentId, 'PASSWD': password};
      final prepared = await _takePreparedLogin(
        usePreparedLogin: usePreparedLogin && securityCode == null,
      );
      if (canContinue != null && !canContinue()) {
        return const LoginResult.cancelled();
      }
      // 보안코드 로그인은 단계가 달라 묶지 않는다.
      final http = securityCode == null
          ? await _openLogin(loginData, includeLoginPage: !prepared)
          : _transport;
      if (!prepared) await _requestLoginPage(http);
      if (canContinue != null && !canContinue()) {
        return const LoginResult.cancelled();
      }
      logMsg('로그인 시도 시작', level: LogLevel.info);
      final validation = await _verifyCredentials(http, loginData);
      if (canContinue != null && !canContinue()) {
        return const LoginResult.cancelled();
      }
      if (!validation.isAccepted) {
        logMsg('로그인 실패: ${validation.message}', level: LogLevel.warning);
        return LoginResult.failure(
          validation.isCredentialRejection
              ? LoginFailureKind.credentials
              : LoginFailureKind.connection,
          validation.isCredentialRejection
              ? validation.message
              : '학교 서버 연결이 지연되고 있어요. 잠시 후 다시 시도해 주세요.',
        );
      }
      if (validation.requiresSecurityCode) {
        if (securityCode == null) {
          return const LoginResult.securityCodeRequired();
        }
        await _establishSecurityCodeSession(
          loginData,
          securityCode,
          canContinue: canContinue,
        );
      } else {
        await _establishSession(http, loginData, canContinue: canContinue);
      }
      if (canContinue != null && !canContinue()) {
        return const LoginResult.cancelled();
      }
      await _activateAttendanceSession(
        http,
        canContinue: canContinue,
        onAttendancePage: onAttendancePage,
      );
      if (canContinue != null && !canContinue()) {
        return const LoginResult.cancelled();
      }
      logMsg('로그인 성공', level: LogLevel.info);
      return const LoginResult.success();
    } on SecurityCodeException {
      return const LoginResult.failure(
        LoginFailureKind.securityCode,
        '보안코드 인증 결과를 확인하지 못했어요. 다시 시도해 주세요.',
      );
    } on AttendanceSessionException catch (e, stack) {
      logMsg(e.message, level: .error, error: e, stackTrace: stack);
      return LoginResult.failure(
        LoginFailureKind.attendanceSession,
        e.message,
        retryable: e.ssoIntegrationError,
      );
    } on DioException catch (e, stack) {
      if (e.response case final response?) logResponseDiagnostics(response);
      logMsg(
        '로그인 에러 발생: ${e.message}',
        level: .error,
        error: e.type,
        stackTrace: stack,
        context: responseLogContext(e.response, request: e.requestOptions),
      );
      final statusCode = e.response?.statusCode ?? 0;
      return LoginResult.failure(
        LoginFailureKind.connection,
        statusCode >= 500
            ? '학교 인증 서버에서 오류가 발생했어요. 잠시 후 다시 시도해 주세요.'
            : '로그인 서버에 연결하지 못했어요. 네트워크를 확인하고 다시 시도해 주세요.',
        retryable:
            statusCode >= 500 ||
            statusCode == 429 ||
            const {
              DioExceptionType.connectionTimeout,
              DioExceptionType.sendTimeout,
              DioExceptionType.receiveTimeout,
              DioExceptionType.connectionError,
            }.contains(e.type),
      );
    } catch (e, stack) {
      logMsg('알 수 없는 에러: $e', level: .error, error: e, stackTrace: stack);
      return const LoginResult.failure(
        LoginFailureKind.connection,
        '로그인 서버에 연결하지 못했어요. 네트워크를 확인하고 다시 시도해 주세요.',
      );
    }
  }

  Future<void> _establishSecurityCodeSession(
    Map<String, String> loginData,
    String securityCode, {
    bool Function()? canContinue,
  }) async {
    const portal = 'https://cn.hongik.ac.kr/app/login';
    const destination = 'https://my.hongik.ac.kr/sso/loginCheckAll.jsp';
    final check = await _transport.post(
      '$portal/LoginCheck.jsp',
      data: loginData,
      options: const SchoolRequestOptions(
        timeoutProfile: NetworkTimeoutProfile.loginPost,
        contentType: Headers.formUrlEncodedContentType,
        allowProxyRetry: false,
        headers: {
          'Origin': 'https://my.hongik.ac.kr',
          'Referer': 'https://my.hongik.ac.kr/',
        },
      ),
    );
    if (canContinue != null && !canContinue()) return;
    final result = SsoValidationResult.fromJson(_decodeJsonMap(check.data));
    if (!result.isAccepted || !result.requiresSecurityCode) {
      throw const AttendanceSessionException('학교 인증 상태가 변경됐어요. 다시 로그인해 주세요.');
    }
    final response = await _transport.post<String>(
      '$portal/LoginExec.jsp',
      data: {
        ...loginData,
        'SEC_CODE': securityCode,
        'btn-login': '통합로그인',
        'Refer': '$destination?refer2=%2Fkr',
      },
      options: const SchoolRequestOptions(
        timeoutProfile: NetworkTimeoutProfile.loginPost,
        contentType: Headers.formUrlEncodedContentType,
        responseType: ResponseType.plain,
        allowProxyRetry: false,
        headers: {
          'Origin': 'https://my.hongik.ac.kr',
          'Referer': 'https://my.hongik.ac.kr/',
        },
      ),
    );
    if (canContinue != null && !canContinue()) return;
    // The portal returns JavaScript navigation rather than an HTTP redirect.
    final redirect = RegExp(
      r'''document\s*\.\s*location\s*\.\s*href\s*=\s*["']([^"']+)["']''',
      caseSensitive: false,
    ).firstMatch(response.data ?? '');
    final uri = Uri.tryParse(redirect?.group(1) ?? '');
    if (uri?.scheme != 'https' ||
        uri?.host != 'my.hongik.ac.kr' ||
        uri?.path != '/sso/loginCheckAll.jsp') {
      throw const SecurityCodeException();
    }
    // Follow each redirect explicitly so every host's cookies are retained.
    var next = Uri.parse(destination)
        .replace(queryParameters: {'refer2': '/kr'});
    for (var redirects = 0; redirects < 6; redirects++) {
      if (canContinue != null && !canContinue()) return;
      final handoff = await _transport.get<String>(
        next.toString(),
        options: SchoolRequestOptions(
          timeoutProfile: NetworkTimeoutProfile.loginPage,
          responseType: ResponseType.plain,
          followRedirects: false,
          validateStatus: (status) => status != null && status < 400,
          allowProxyRetry: false,
        ),
      );
      final status = handoff.statusCode ?? 0;
      if (status >= 200 && status < 300) return;
      final location = handoff.headers.value('location');
      if (status < 300 || status >= 400 || location == null) break;
      final resolved = next.resolve(location);
      if (resolved.scheme != 'https' ||
          resolved.userInfo.isNotEmpty ||
          (resolved.hasPort && resolved.port != 443) ||
          !const {
            'my.hongik.ac.kr',
            'www.hongik.ac.kr',
          }.contains(resolved.host)) {
        break;
      }
      next = resolved;
    }
    throw const AttendanceSessionException('학교 로그인 연결을 완료하지 못했어요.');
  }

  /// 로그인 후 출결 서버 세션을 명시적으로 활성화하고 초기화.
  ///
  /// login.jsp에서 JSESSIONID를 발급받은 뒤 index.jsp를 거쳐야
  /// stud01.jsp에 접근할 수 있다.
  Future<void> _activateAttendanceSession(
    SchoolHttpTransport http, {
    bool Function()? canContinue,
    void Function(String)? onAttendancePage,
  }) async {
    if (canContinue != null && !canContinue()) return;
    logMsg('출결 서버 세션 활성화');
    final loginResponse = await http.get<String>(
      'https://at.hongik.ac.kr/login.jsp',
      options: const SchoolRequestOptions(
        timeoutProfile: NetworkTimeoutProfile.attendanceSession,
        responseType: ResponseType.plain,
        headers: {'Referer': 'https://my.hongik.ac.kr/'},
      ),
    );
    if (canContinue != null && !canContinue()) return;
    _validateAttendanceResponse(loginResponse);

    final hasAttendanceSession = await _transport.hasCookie(
      Uri.parse('https://at.hongik.ac.kr/'),
      'JSESSIONID',
    );
    if (canContinue != null && !canContinue()) return;
    if (!hasAttendanceSession) {
      logMsg(
        'attendance session activation reason=missingSessionCookie',
        level: LogLevel.warning,
      );
      throw const AttendanceSessionException('출결 서버에 로그인하지 못했어요.');
    }

    final indexResponse = await http.get<String>(
      'https://at.hongik.ac.kr/index.jsp',
      options: const SchoolRequestOptions(
        timeoutProfile: NetworkTimeoutProfile.attendanceSession,
        responseType: ResponseType.plain,
        headers: {'Referer': 'https://at.hongik.ac.kr/login.jsp'},
      ),
    );
    if (canContinue != null && !canContinue()) return;
    _validateAttendanceResponse(indexResponse);
    onAttendancePage?.call(indexResponse.data ?? '');
  }

  /// 출결 서버 응답 본문을 검사해 실제 사용 가능한 페이지인지 확인.
  void _validateAttendanceResponse(Response<String> response) {
    logResponseDiagnostics(response);
    final responseBody = response.data ?? '';
    final inspected = AttendanceSessionResponse(responseBody);
    final looksLikeIntegrationError = inspected.integrationError;
    final expiredPage = inspected.sessionExpired;
    logMsg(
      'attendance session activation status=${response.statusCode} '
      'expiredPage=$expiredPage ssoIntegrationError=$looksLikeIntegrationError',
      level:
          expiredPage ||
              looksLikeIntegrationError ||
              response.statusCode != 200 ||
              responseBody.trim().isEmpty
          ? LogLevel.warning
          : LogLevel.info,
      context: responseLogContext(response),
    );
    if (expiredPage ||
        (response.statusCode != null &&
            response.statusCode! >= 300 &&
            response.statusCode! < 400)) {
      throw const AttendanceSessionException(
        '출결 서버에 로그인하지 못했어요.',
        sessionExpired: true,
      );
    }
    if (looksLikeIntegrationError) {
      throw const AttendanceSessionException(
        '학교 서버 연결이 지연되고 있어요.',
        ssoIntegrationError: true,
      );
    }
    if (responseBody.trim().isEmpty || response.statusCode != 200) {
      throw const AttendanceSessionException('출결 서버에 연결하지 못했어요.');
    }
  }

  /// 학번과 비밀번호가 SSO에서 유효한지 검증.
  Future<SsoValidationResult> _verifyCredentials(
    SchoolHttpTransport http,
    Map<String, String> loginData,
  ) async {
    logMsg('SSO 서버로 인증 시도');
    final response = await http.post(
      'https://ap.hongik.ac.kr/login/LoginCheck_SSO.php',
      data: loginData,
      options: const SchoolRequestOptions(
        timeoutProfile: NetworkTimeoutProfile.loginPost,
        contentType: Headers.formUrlEncodedContentType,
      ),
    );
    logResponseDiagnostics(response);
    logMsg(
      'SSO 서버 응답: status=${response.statusCode}',
      context: responseLogContext(response),
    );
    return SsoValidationResult.fromJson(_decodeJsonMap(response.data));
  }

  Map<String, dynamic> _decodeJsonMap(Object? data) {
    final decoded = data is String ? jsonDecode(data) : data;
    if (decoded is Map) {
      return Map<String, dynamic>.from(decoded);
    }
    throw const FormatException('Unexpected SSO response format');
  }

  /// 실제 로그인 시도, 쿠키추출.
  Future<void> _establishSession(
    SchoolHttpTransport http,
    Map<String, String> loginData, {
    bool Function()? canContinue,
  }) async {
    logMsg('LoginExec3 로그인 시도');
    final classNetResponse = await http.post(
      'https://ap.hongik.ac.kr/login/LoginExec3.php',
      data: loginData,
      options: const SchoolRequestOptions(
        timeoutProfile: NetworkTimeoutProfile.loginPost,
        contentType: Headers.formUrlEncodedContentType,
        headers: {
          'Referer': 'https://ap.hongik.ac.kr/login/login.jsp',
          'Origin': 'https://ap.hongik.ac.kr',
        },
      ),
    );
    if (canContinue != null && !canContinue()) return;
    logResponseDiagnostics(classNetResponse);
    logMsg(
      'LoginExec3 응답 : status=${classNetResponse.statusCode}',
      context: responseLogContext(classNetResponse),
    );
    await _parseCookies(classNetResponse.data.toString());
  }

  /// HTML에 숨겨진 쿠키를 추출.
  ///
  /// 세션 쿠키가 이 안에 있기 때문에 중요하다.
  Future<void> _parseCookies(String htmlBody) async {
    // SetCookie('이름', '값'...) 패턴을 찾는 정규식
    final regex = RegExp(r"SetCookie\s*\(\s*'([^']+)'\s*,\s*'([^']+)'");
    final matches = regex.allMatches(htmlBody);

    List<Cookie> extractedCookies = [];
    for (final match in matches) {
      final name = match.group(1);
      final value = match.group(2);

      if (name != null && value != null) {
        extractedCookies.add(
          Cookie(name, value)
            ..domain = '.hongik.ac.kr'
            ..path = '/'
            ..secure = true
            ..httpOnly = true,
        );
      }
    }
    logMsg('HTML에서 강제로 뽑아낸 쿠키 개수: ${extractedCookies.length}개');
    logMsg(
      '추출된 쿠키: ${extractedCookies.map((cookie) => cookie.name).join(', ')}',
      level: LogLevel.info,
    );
    await _transport.saveAuthCookies(extractedCookies);
  }

  /// 재시도 정책으로 세션 상태 확인.
  Future<SessionStatus> checkSessionStatus({
    void Function(String)? onAttendancePage,
  }) async {
    const maxAttempts = 2;
    for (var attempts = 0; attempts < maxAttempts; attempts++) {
      final status = await _requestSessionStatus(onAttendancePage);
      if (status != SessionStatus.unknown) {
        return status;
      }
      if (attempts + 1 < maxAttempts) {
        await Future.delayed(const Duration(milliseconds: 500));
      }
    }
    return SessionStatus.unknown;
  }

  /// 세션 상태 확인.
  Future<SessionStatus> _requestSessionStatus(
    void Function(String)? onAttendancePage,
  ) async {
    try {
      final response = await _transport.get(
        'https://at.hongik.ac.kr/index.jsp',
        options: SchoolRequestOptions(
          timeoutProfile: NetworkTimeoutProfile.sessionCheck,
          responseType: ResponseType.plain,
          followRedirects: true,
          validateStatus: (status) {
            return status != null && status < 500;
          },
        ),
      );
      final responseBody = response.data?.toString() ?? '';
      logResponseDiagnostics(response);
      final inspected = AttendanceSessionResponse(responseBody);
      final containsLoginPage = inspected.sessionExpired;
      final containsSsoIntegrationError = inspected.integrationError;
      logMsg(
        'attendance session check status=${response.statusCode} '
        'expiredPage=$containsLoginPage ssoIntegrationError=$containsSsoIntegrationError',
        level:
            containsLoginPage ||
                containsSsoIntegrationError ||
                response.statusCode != 200 ||
                responseBody.trim().isEmpty
            ? LogLevel.warning
            : LogLevel.info,
        context: responseLogContext(response),
      );
      if (containsSsoIntegrationError) {
        return SessionStatus.integrationError;
      }
      if (containsLoginPage) {
        logMsg('세션이 만료되었습니다.', level: LogLevel.info);
        return SessionStatus.expired;
      }
      final statusCode = response.statusCode;
      if (statusCode == null ||
          statusCode < 200 ||
          statusCode >= 300 ||
          responseBody.trim().isEmpty) {
        logMsg('세션 응답을 판정하지 못했습니다.', level: LogLevel.warning);
        return SessionStatus.unknown;
      }
      logMsg('세션이 유효합니다.');
      onAttendancePage?.call(responseBody);
      return SessionStatus.valid;
    } catch (e, stack) {
      logMsg(
        '세션 확인 중 오류 발생: $e',
        level: LogLevel.warning,
        error: e is DioException ? e.type : e,
        stackTrace: stack,
        context: e is DioException
            ? responseLogContext(e.response, request: e.requestOptions)
            : const {},
      );
      return SessionStatus.unknown;
    }
  }
}
