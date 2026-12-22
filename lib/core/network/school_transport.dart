import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:hongik_ingan/core/network/school_request_options.dart';

/// 학교 서비스의 HTTP 요청과 인증 세션 관리를 함께 제공하는 전송 계층.
abstract interface class SchoolTransport
    implements SchoolHttpTransport, SchoolSessionStore {}

/// 학교 서비스의 HTTP 요청.
abstract interface class SchoolHttpTransport {
  /// HTTP GET 메시지.
  Future<Response<T>> get<T>(
    String target, {
    Map<String, dynamic>? queryParameters,
    SchoolRequestOptions options = const SchoolRequestOptions(),
  });

  /// HTTP POST 메시지.
  Future<Response<T>> post<T>(
    String target, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    SchoolRequestOptions options = const SchoolRequestOptions(),
  });
}

/// 로그인에 필요한 여러 요청을 한 번의 왕복으로 처리할 수 있는 전송 계층.
abstract interface class BundledLoginTransport {
  /// 로그인 단계를 순서대로 실행하고, 그 응답을 차례로 돌려주는 전송 계층을 만든다.
  ///
  /// 실행되지 않은 단계를 요청하면 평소처럼 학교 서버에 보낸다.
  Future<SchoolHttpTransport> bundleLogin(
    Map<String, String> loginData, {
    required bool includeLoginPage,
  });
}

/// 인증 쿠키와 세션 상태를 관리.
abstract interface class SchoolSessionStore {
  /// cookies 저장.
  Future<void> saveAuthCookies(List<Cookie> cookies);

  /// 세션이 유효한지 확인.
  Future<bool> hasAuthSession();

  /// target 요청에 사용할 name 쿠키가 저장되어 있는지 확인.
  Future<bool> hasCookie(Uri target, String name);

  /// 세션 초기화.
  Future<void> clearAuthSession();
}
