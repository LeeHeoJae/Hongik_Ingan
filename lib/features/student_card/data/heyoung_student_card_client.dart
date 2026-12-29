import 'dart:convert';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:flutter/foundation.dart';

import '../domain/student_card_models.dart';
import 'heyoung_password_cipher.dart';
import 'student_card_device_store.dart';

const heyoungOrigin = 'https://campus.heyoung.co.kr:18091';

bool get isStudentCardSupported =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// 화면에는 다음 행동만 안내하고 원인은 debugDetail에 남긴다.
const _unreadableMessage = '학생증 QR을 불러오지 못했어요. 잠시 후 다시 시도해 주세요.';

/// Direct client for issuing mobile student ID QR payloads from Heyoung.
///
/// Uses an isolated [Dio] instance without logging interceptors so credentials,
/// challenge keys, cookies, and QR strings are never written to logs.
class HeyoungStudentCardClient {
  HeyoungStudentCardClient({
    required this._deviceStore,
    String origin = heyoungOrigin,
    Dio? dio,
    CookieJar? cookieJar,
    DateTime Function()? now,
  }) : _origin = origin.endsWith('/')
           ? origin.substring(0, origin.length - 1)
           : origin,
       _cookieJar = cookieJar ?? CookieJar(),
       _now = now ?? DateTime.now {
    final instance =
        dio ??
        Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 15),
            receiveTimeout: const Duration(seconds: 20),
          ),
        );
    // 웹에서는 CookieManager를 생성하는 것만으로 assert가 발생한다.
    if (!kIsWeb && !instance.interceptors.any((i) => i is CookieManager)) {
      instance.interceptors.add(CookieManager(_cookieJar));
    }
    _dio = instance;
  }

  static const _univCode = 'HIUV';
  static const _appCode = '95';
  static const _appVersion = '1.7.0';
  static const _userAgent =
      'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) '
      'Chrome/128.0.0.0 Mobile Safari/537.36';
  static const _defaultQrLifetime = Duration(seconds: 30);
  static const _minQrLifetimeSeconds = 5;
  static const _maxQrLifetimeSeconds = 300;
  static const _maxQrLength = 512;

  final StudentCardDeviceStore _deviceStore;
  final String _origin;
  final CookieJar _cookieJar;
  final DateTime Function() _now;
  late final Dio _dio;

  String? _authenticatedUserId;
  Duration _qrLifetime = _defaultQrLifetime;
  Future<void> _requests = Future.value();

  Future<void> resetSession() async {
    _authenticatedUserId = null;
    _qrLifetime = _defaultQrLifetime;
    await _cookieJar.deleteAll();
  }

  /// 학생증과 내 좌석이 로그인 쿠키를 함께 쓰므로 요청을 하나씩 처리한다.
  Future<T> _runWithAuth<T>({
    required String studentId,
    required String password,
    required Future<T> Function() action,
  }) {
    final request = _requests.then(
      (_) => _authenticateAndRun(
        studentId: studentId,
        password: password,
        action: action,
      ),
    );
    _requests = request.then<void>(
      (_) {},
      onError: (Object error, StackTrace stack) {},
    );
    return request;
  }

  Future<T> _authenticateAndRun<T>({
    required String studentId,
    required String password,
    required Future<T> Function() action,
  }) async {
    final normalizedId = studentId.trim().toUpperCase();
    if (normalizedId.isEmpty || password.isEmpty) {
      throw const StudentCardFailure(
        kind: StudentCardFailureKind.credentialsRequired,
        message: '로그아웃한 뒤 정보 저장을 켜고 다시 로그인해 주세요.',
      );
    }

    if (_authenticatedUserId == normalizedId) {
      try {
        return await action();
      } on StudentCardFailure catch (error) {
        if (error.kind != StudentCardFailureKind.authenticationFailed &&
            error.kind != StudentCardFailureKind.protocolError) {
          rethrow;
        }
        await resetSession();
      }
    }

    await resetSession();
    await _authenticate(studentId: normalizedId, password: password);
    return action();
  }

  Future<StudentCardQr> issueQr({
    required String studentId,
    required String password,
  }) => _runWithAuth(
    studentId: studentId,
    password: password,
    action: _requestQr,
  );

  Future<List<HeyoungPushMessage>> fetchPushMessages({
    required String studentId,
    required String password,
    required String startDate,
    required String endDate,
    String screenId = 'HMS0101P08',
    int count = 0,
    String deleteYn = 'N',
    bool Function({
      required String subject,
      required String body,
      required String senderName,
    })?
    filter,
  }) => _runWithAuth(
    studentId: studentId,
    password: password,
    action: () => _requestPushMessages(
      startDate: startDate,
      endDate: endDate,
      screenId: screenId,
      count: count,
      deleteYn: deleteYn,
      filter: filter,
    ),
  );

  Future<List<HeyoungPushMessage>> _requestPushMessages({
    required String startDate,
    required String endDate,
    required String screenId,
    required int count,
    required String deleteYn,
    bool Function({
      required String subject,
      required String body,
      required String senderName,
    })?
    filter,
  }) async {
    final data = await _postService('HMS0102S01', screenId, {
      'strMessageId': '',
      'strSystemCd': 'ALL',
      'strSearchKey': '',
      'strSearchStartDate': startDate,
      'strSearchEndDate': endDate,
      'nPushStartPos': 0,
      'nPushSearchCnt': count,
      'strDeleteYn': deleteYn,
    });
    final rawList = data['pushMsgList'];
    if (rawList == null) {
      return const [];
    }
    if (rawList is! List) {
      throw const StudentCardFailure(
        kind: StudentCardFailureKind.protocolError,
        message: _unreadableMessage,
        debugDetail: 'HMS0102S01 / pushMsgList-not-list',
      );
    }
    final messages = <HeyoungPushMessage>[];
    for (final entry in rawList) {
      if (entry is! Map) continue;
      final subject = '${entry['subject'] ?? ''}';
      final body = '${entry['body'] ?? ''}';
      final senderName = '${entry['psnm'] ?? entry['name'] ?? ''}'.trim();
      if (filter != null &&
          !filter(subject: subject, body: body, senderName: senderName)) {
        continue;
      }
      messages.add(
        HeyoungPushMessage(
          messageId: '${entry['messageid'] ?? ''}'.trim(),
          subject: subject,
          body: body,
          sender: '${entry['sender'] ?? ''}'.trim(),
          senderName: senderName,
          sentAtRaw: '${entry['senddate'] ?? ''}'.trim(),
        ),
      );
    }
    return messages;
  }

  Future<void> _authenticate({
    required String studentId,
    required String password,
  }) async {
    final boot = await _postService('HCO0201S01', 'AppRoot', {
      'univ': _univCode,
      'plat': 'android',
      'code': _appCode,
      'version': _appVersion,
      'versionSource': 'TARGET',
      'locale': 'ko',
      'localeVersion': '',
      'heyTalkPolicyVersion': '',
    });

    final enckey = boot['enckey'];
    if (enckey is! String || enckey.length != 96) {
      throw const StudentCardFailure(
        kind: StudentCardFailureKind.protocolError,
        message: _unreadableMessage,
        debugDetail: 'invalid-enckey',
      );
    }

    final String encryptedPassword;
    try {
      encryptedPassword = encryptHeyoungPassword(password, enckey);
    } on FormatException {
      throw const StudentCardFailure(
        kind: StudentCardFailureKind.protocolError,
        message: _unreadableMessage,
        debugDetail: 'password-encryption-failed',
      );
    }

    await _postService('HCO0112S02', 'newLogin', {'univ': _univCode});

    final deviceUuid = await _deviceStore.readOrCreateDeviceUuid();
    final login = await _postService('HCO0204S01', 'newLogin', {
      'univ': _univCode,
      'idno': studentId,
      'pass': encryptedPassword,
      'pass_type': 'E',
      'iddi': '',
      'mnuIddi': '',
      'moco': deviceUuid,
      'tokn': 'X',
      'plat': 'android',
      'auto': false,
      'cookies': <String>[],
      'heyKey': '',
      'oldMoco': '',
      'locale': 'ko',
      'code': enckey,
      'isUse': true,
    });

    final businessCode = login['code'];
    final account = login['data'];
    final accountId = account is Map ? account['idno'] : null;
    final codeAccepted = businessCode == '000' || businessCode == '002';
    final idMatches =
        accountId is String && accountId.trim().toUpperCase() == studentId;
    if (!codeAccepted || !idMatches) {
      throw const StudentCardFailure(
        kind: StudentCardFailureKind.authenticationFailed,
        message: '헤이영 로그인을 완료하지 못했어요. 다시 시도해 주세요.',
      );
    }

    _qrLifetime = await _fetchQrLifetime();
    _authenticatedUserId = studentId;
  }

  Future<Duration> _fetchQrLifetime() async {
    final timer = await _postService('CMM0101S05', 'HCO0401P01', {
      'code_grp': 'MOBILE_TIMER',
      'univ_code': 'G.CODE',
    });
    final rows = timer['data'];
    if (rows is List && rows.isNotEmpty && rows.first is Map) {
      final raw = (rows.first as Map)['code2'];
      final parsed = num.tryParse('$raw')?.toInt();
      if (parsed != null &&
          parsed >= _minQrLifetimeSeconds &&
          parsed <= _maxQrLifetimeSeconds) {
        return Duration(seconds: parsed);
      }
    }
    return _defaultQrLifetime;
  }

  Future<StudentCardQr> _requestQr() async {
    final issuedAt = _now();
    final data = await _postService('HCO0501S03', 'HCO0401P01', {'univ': ''});
    final payload = data['qrcode'];
    if (payload is! String ||
        payload.trim().isEmpty ||
        payload.length > _maxQrLength) {
      throw const StudentCardFailure(
        kind: StudentCardFailureKind.protocolError,
        message: _unreadableMessage,
        debugDetail: 'invalid-qr-payload',
      );
    }
    return StudentCardQr(
      payload: payload,
      issuedAt: issuedAt,
      expiresAt: issuedAt.add(_qrLifetime),
      validFor: _qrLifetime,
    );
  }

  Future<Map<String, dynamic>> _postService(
    String serviceId,
    String screenId,
    Map<String, Object> data,
  ) async {
    final Response<String> response;
    try {
      response = await _dio.post<String>(
        '$_origin/service/$serviceId',
        data: jsonEncode({
          'REQ_COM': {
            'serviceId': serviceId,
            'screenId': screenId,
            'langCd': 'KO',
            'clientAgent': _userAgent.toLowerCase(),
            'clientOS': 'android',
            'univCd': _univCode,
          },
          'REQ_DAT': data,
        }),
        options: Options(
          contentType: 'application/json;charset=UTF-8',
          responseType: ResponseType.plain,
          followRedirects: false,
          validateStatus: (_) => true,
          headers: {
            'Accept': 'application/json',
            'User-Agent': _userAgent,
            'Origin': _origin,
            'Referer': '$_origin/static/',
          },
        ),
      );
    } on DioException catch (error) {
      throw StudentCardFailure(
        kind: StudentCardFailureKind.networkError,
        message: '헤이영 서버와 통신하지 못했어요.',
        debugDetail: '$serviceId / ${error.type.name}',
      );
    }

    final statusCode = response.statusCode ?? 0;
    if (statusCode == 401 || statusCode == 403) {
      throw StudentCardFailure(
        kind: StudentCardFailureKind.authenticationFailed,
        message: '헤이영 로그인이 만료됐어요. 다시 시도해 주세요.',
        debugDetail: '$serviceId / HTTP $statusCode',
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(response.data ?? '');
    } on FormatException {
      throw StudentCardFailure(
        kind: StudentCardFailureKind.protocolError,
        message: _unreadableMessage,
        debugDetail: '$serviceId / invalid-json (HTTP $statusCode)',
      );
    }

    if (decoded is! Map<String, dynamic>) {
      throw StudentCardFailure(
        kind: StudentCardFailureKind.protocolError,
        message: _unreadableMessage,
        debugDetail: '$serviceId / invalid-json (HTTP $statusCode)',
      );
    }

    final resCom = decoded['RES_COM'];
    final resErr = decoded['RES_ERR'];
    final resDat = decoded['RES_DAT'];
    final errorCode = resErr is Map ? '${resErr['errorCode'] ?? ''}' : '';
    final tranState = resCom is Map ? resCom['tranState'] : 'null';
    final succeeded =
        statusCode == 200 &&
        resCom is Map &&
        resCom['tranState'] == 'Y' &&
        errorCode.isEmpty &&
        resDat is Map<String, dynamic>;

    if (!succeeded) {
      throw StudentCardFailure(
        kind: StudentCardFailureKind.protocolError,
        message: _unreadableMessage,
        debugDetail:
            '$serviceId / HTTP $statusCode / tranState=$tranState / errorCode=$errorCode',
      );
    }

    return resDat;
  }
}
