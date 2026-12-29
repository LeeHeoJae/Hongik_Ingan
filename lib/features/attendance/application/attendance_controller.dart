import 'dart:async';
import 'dart:io' show HttpDate, HttpException;

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hongik_ingan/core/logging/logger.dart';
import 'package:hongik_ingan/core/logging/startup_timeline.dart';

import 'attendance_data_source.dart';
import 'attendance_location_service.dart';

import 'package:hongik_ingan/features/attendance/application/attendance_history_provider.dart';
import 'package:hongik_ingan/features/attendance/data/attendance_history_repository.dart';
import 'package:hongik_ingan/features/attendance/domain/attendance_overview.dart';
import 'package:hongik_ingan/features/attendance/data/attendance_service.dart';
import 'package:hongik_ingan/features/attendance/domain/attendance_request_record.dart';
import 'package:hongik_ingan/features/attendance/domain/attendance_submission_result.dart';
import 'package:hongik_ingan/features/attendance/domain/lecture.dart';
import 'package:hongik_ingan/features/auth/application/session_controller.dart';
import 'package:hongik_ingan/features/auth/domain/session_recovery_result.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'attendance_controller.g.dart';

const Object _unset = Object();

/// 전자출결의 진행 단계.
enum AttendancePhase {
  /// 대기 중
  idle,

  /// 수업 조회 중
  fetchingLecture,

  /// 인증번호 입력 대기 중
  enteringCode,

  /// 위치 확인 중
  locating,

  /// 출석 제출 중
  submitting,
}

/// 전자출결 상태.
///
/// [submissionResult]는 현재 출결 흐름이 끝날 때까지 수업 정보보다 우선 표시한다.
class AttendanceState {
  /// 현재 출석 가능한 수업.
  final Lecture? currentLecture;

  /// 수업 조회 또는 출석 처리의 진행 단계.
  final AttendancePhase phase;

  /// 현재 세션에서 수업 조회 결과를 받은 적이 있는지 여부.
  final bool hasCheckedLecture;

  bool get isBusy => phase != AttendancePhase.idle;

  /// 수업 목록 조회에 실패했을 때 보여줄 메시지.
  final String? error;

  const AttendanceState({
    this.currentLecture,
    this.phase = AttendancePhase.idle,
    this.hasCheckedLecture = false,
    this.error,
    this.sessionExpired = false,
    this.retryNotBefore,
    this.isLectureStale = false,
    this.isRetryingFailedLecture = false,
    this.submissionResult,
  });

  final bool sessionExpired;
  final DateTime? retryNotBefore;
  final bool isLectureStale;
  final bool isRetryingFailedLecture;
  final AttendanceSubmissionResult? submissionResult;

  bool get hasDisplayLecture =>
      submissionResult == null &&
      currentLecture != null &&
      (error == null ||
          isLectureStale ||
          phase == AttendancePhase.fetchingLecture);

  AttendanceState copyWith({
    Lecture? currentLecture,
    AttendancePhase? phase,
    bool? hasCheckedLecture,
    Object? error = _unset,
    bool? isLectureStale,
    bool? isRetryingFailedLecture,
    DateTime? retryNotBefore,
    bool clearSubmissionResult = false,
  }) {
    return AttendanceState(
      currentLecture: currentLecture ?? this.currentLecture,
      phase: phase ?? this.phase,
      hasCheckedLecture: hasCheckedLecture ?? this.hasCheckedLecture,
      error: identical(error, _unset) ? this.error : error as String?,
      sessionExpired: sessionExpired,
      retryNotBefore: retryNotBefore ?? this.retryNotBefore,
      isLectureStale: isLectureStale ?? this.isLectureStale,
      isRetryingFailedLecture:
          isRetryingFailedLecture ?? this.isRetryingFailedLecture,
      submissionResult: clearSubmissionResult ? null : submissionResult,
    );
  }
}

@Riverpod(name: 'attendanceProvider', keepAlive: true)
class AttendanceController extends _$AttendanceController {
  AttendanceController({DateTime Function()? now, this._locationProvider})
    : _now = now ?? DateTime.now;

  static const lectureCacheValidity = Duration(seconds: 15);
  static const ssoRetryDelay = Duration(seconds: 30);
  static const silentRecoveryWindow = Duration(minutes: 1);
  static const locationTimeout = AttendanceLocationService.locationTimeout;
  static const locationPermissionTimeout =
      AttendanceLocationService.locationPermissionTimeout;

  final DateTime Function() _now;
  final Future<Position> Function()? _locationProvider;
  late final AttendanceService _attendanceService;
  Future<void>? _lectureFetchInFlight;
  DateTime? _lastSuccessfulLectureFetchAt;
  DateTime? _transientFailureSince;
  Timer? _recoveryNoticeTimer;
  static const connectionDelayMessage = '학교 연결이 지연되고 있어요. 잠시 후 다시 확인해 주세요.';
  ({Lecture lecture, AttendanceSubmissionResult result})? _unconfirmedAttempt;
  bool _submissionNeedsRecovery = false;
  int _submissionRevision = 0;
  bool deferFlowRefresh = false;

  void prepareNoticeRetry(Lecture lecture) {
    state = AttendanceState(currentLecture: lecture, hasCheckedLecture: true);
  }

  int get submissionRevision => _submissionRevision;
  bool get hasActiveSubmission =>
      state.phase == AttendancePhase.enteringCode ||
      state.phase == AttendancePhase.locating ||
      state.phase == AttendancePhase.submitting;

  Duration get lectureRetryDelay =>
      state.retryNotBefore?.difference(_now()) ?? Duration.zero;

  // 세션의 세대 (로그인할 때마다 증가)
  int _sessionGeneration = 0;
  int _requestSequence = 0;

  @override
  AttendanceState build() {
    _attendanceService = AttendanceService(
      ref.watch(attendanceTransportProvider),
    );
    ref.onDispose(() => _recoveryNoticeTimer?.cancel());
    return const AttendanceState();
  }

  /// 세션 초기화.
  ///
  /// 이전 요청 작업을 무시하도록 한다.
  void resetSession() {
    _sessionGeneration++;
    _lectureFetchInFlight = null;
    _lastSuccessfulLectureFetchAt = null;
    _clearRecoveryNotice();
    _unconfirmedAttempt = null;
    _submissionNeedsRecovery = false;
    state = const AttendanceState();
  }

  /// 세션의 세대가 동일한지 체크.
  bool _isCurrentSession(int generation) =>
      ref.mounted && generation == _sessionGeneration;

  void _clearRecoveryNotice() {
    _recoveryNoticeTimer?.cancel();
    _recoveryNoticeTimer = null;
    _transientFailureSince = null;
  }

  void _startRecoveryNotice() {
    _transientFailureSince ??= _now();
    if (_recoveryNoticeTimer != null) return;
    final remaining =
        silentRecoveryWindow - _now().difference(_transientFailureSince!);
    if (remaining <= Duration.zero) return;
    final generation = _sessionGeneration;
    _recoveryNoticeTimer = Timer(remaining, () {
      _recoveryNoticeTimer = null;
      if (!_isCurrentSession(generation) ||
          _transientFailureSince == null ||
          hasActiveSubmission) {
        return;
      }
      state = state.copyWith(error: connectionDelayMessage);
    });
  }

  /// Keep the account and existing data while attendance cannot be verified.
  void markSessionUnverified({DateTime? retryNotBefore}) {
    if (hasActiveSubmission) return;
    _startRecoveryNotice();
    final ordinaryRetryAt = _now().add(ssoRetryDelay);
    final retryAt =
        retryNotBefore != null && retryNotBefore.isAfter(ordinaryRetryAt)
        ? retryNotBefore
        : ordinaryRetryAt;
    state = state.copyWith(
      isLectureStale: true,
      hasCheckedLecture: true,
      retryNotBefore:
          state.retryNotBefore != null && state.retryNotBefore!.isAfter(retryAt)
          ? state.retryNotBefore
          : retryAt,
      error: _now().difference(_transientFailureSince!) < silentRecoveryWindow
          ? null
          : connectionDelayMessage,
    );
  }

  /// 강의 불러오기.
  ///
  /// 중복 패킷 전송을 방지한다.
  Future<void> fetchLecture({
    bool forceRefresh = false,
    bool isAutomatic = false,
  }) {
    if (!ref.read(sessionControllerProvider).isLoggedIn) return Future.value();
    final activeRequest = _lectureFetchInFlight;
    if (activeRequest != null) {
      return activeRequest;
    }
    if (state.isBusy) return Future.value();
    if (isAutomatic &&
        (state.sessionExpired ||
            (state.retryNotBefore?.isAfter(_now()) ?? false))) {
      return Future.value();
    }
    if (!forceRefresh && _hasFreshLectureResult()) {
      return Future.value();
    }

    final request = _fetchLecture(isAutomatic: isAutomatic);
    _lectureFetchInFlight = request;
    return request.whenComplete(() {
      if (identical(_lectureFetchInFlight, request)) {
        _lectureFetchInFlight = null;
      }
    });
  }

  Future<void> _fetchLecture({required bool isAutomatic}) async {
    final generation = _sessionGeneration;
    final previous = state;
    state = state.copyWith(
      phase: AttendancePhase.fetchingLecture,
      error: previous.isLectureStale ? previous.error : null,
      isRetryingFailedLecture:
          previous.error != null || previous.sessionExpired,
    );

    try {
      final recoveryAlreadyRequested = _submissionNeedsRecovery;
      SessionRecoveryResult? recovery;
      String? recoveredPage;
      _submissionNeedsRecovery = false;
      if (recoveryAlreadyRequested) {
        recovery = await ref
            .read(sessionControllerProvider.notifier)
            .recoverAttendanceSession(
              onAttendancePage: (body) => recoveredPage = body,
            );
        if (!_isCurrentSession(generation)) return;
      }
      var result =
          _activeLectureFrom(recovery, recoveredPage) ??
          await _attendanceService.getActiveLecture(isAutomatic: isAutomatic);
      if (!_isCurrentSession(generation)) return;
      if (result.ssoIntegrationError || result.transient) {
        state = state.copyWith(isLectureStale: true);
        _startRecoveryNotice();
      }
      if (!recoveryAlreadyRequested &&
          (result.sessionExpired || result.ssoIntegrationError)) {
        recovery = await ref
            .read(sessionControllerProvider.notifier)
            .recoverAttendanceSession(
              onAttendancePage: (body) => recoveredPage = body,
            );
        if (!_isCurrentSession(generation)) return;
        if (recovery.isRestored) {
          result =
              _activeLectureFrom(recovery, recoveredPage) ??
              await _attendanceService.getActiveLecture(
                isAutomatic: isAutomatic,
              );
          if (!_isCurrentSession(generation)) return;
        }
      }
      switch (result.status) {
        case LectureFetchStatus.success:
        case LectureFetchStatus.empty:
          _clearRecoveryNotice();
          ref
              .read(sessionControllerProvider.notifier)
              .confirmAttendanceSession();
          _lastSuccessfulLectureFetchAt = _now();
          state = AttendanceState(
            currentLecture: result.lecture,
            hasCheckedLecture: true,
            submissionResult: state.submissionResult,
          );
          StartupTimeline.finish('lectureShown');
          break;
        case LectureFetchStatus.failure:
          ref
              .read(sessionControllerProvider.notifier)
              .markAttendanceRecoveryUnavailable();
          final transient =
              result.ssoIntegrationError ||
              result.transient ||
              (result.sessionExpired &&
                  recovery != null &&
                  recovery != SessionRecoveryResult.cancelled);
          final afterSubmission = previous.submissionResult != null;
          final retainPrevious =
              transient && _lastSuccessfulLectureFetchAt != null;
          if (transient) {
            _startRecoveryNotice();
          } else {
            _clearRecoveryNotice();
          }
          final suppressError =
              transient &&
              _now().difference(_transientFailureSince!) < silentRecoveryWindow;
          final serverRetryAt = _parseRetryAfter(result.retryAfter);
          final recoveryRetryAt = ref
              .read(sessionControllerProvider.notifier)
              .automaticReloginRetryAt;
          final ordinaryCooldown = transient ? _now().add(ssoRetryDelay) : null;
          final cooldown =
              recoveryRetryAt != null &&
                  (ordinaryCooldown == null ||
                      recoveryRetryAt.isAfter(ordinaryCooldown))
              ? recoveryRetryAt
              : ordinaryCooldown;
          state = AttendanceState(
            currentLecture: retainPrevious ? previous.currentLecture : null,
            isLectureStale: transient || afterSubmission,
            submissionResult: state.submissionResult,
            error: suppressError
                ? null
                : transient
                ? connectionDelayMessage
                : result.message,
            hasCheckedLecture: true,
            sessionExpired: result.sessionExpired && !transient,
            retryNotBefore: serverRetryAt == null
                ? cooldown
                : cooldown != null && cooldown.isAfter(serverRetryAt)
                ? cooldown
                : serverRetryAt,
          );
          break;
      }
    } catch (e, stack) {
      if (!_isCurrentSession(generation)) return;
      ref
          .read(sessionControllerProvider.notifier)
          .markAttendanceRecoveryUnavailable();
      _clearRecoveryNotice();
      state = state.copyWith(
        phase: AttendancePhase.idle,
        hasCheckedLecture: true,
        error: '잠시 후 다시 시도해 주세요.',
        isRetryingFailedLecture: false,
      );
      logMsg(
        '수업을 불러오는 중 오류가 발생했습니다: $e',
        level: LogLevel.error,
        error: e,
        stackTrace: stack,
      );
    }
  }

  /// 세션 복구 중 받은 출결 페이지에 출석할 수업이 있으면 다시 조회하지 않고 쓴다.
  ///
  /// 수업이 없으면 자동 확인이 이어지므로, 재로그인이 반복되지 않도록 null을 돌려줘
  /// 새 조회로 세션을 검증하게 한다.
  LectureFetchResult? _activeLectureFrom(
    SessionRecoveryResult? recovery,
    String? page,
  ) {
    if (page == null ||
        recovery?.isRestored != true ||
        ref.read(attendanceDataSourceOverrideProvider) != null) {
      return null;
    }
    final result = _attendanceService.parseLecturePage(page);
    return result.status == LectureFetchStatus.success ? result : null;
  }

  /// End only this flow's notice without discarding a newer lecture query.
  void finishAttendanceFlow(int revision) {
    if (!ref.mounted ||
        revision != _submissionRevision ||
        state.submissionResult == null) {
      return;
    }
    state = state.copyWith(clearSubmissionResult: true);
    if (ref.read(sessionControllerProvider).loginStatus ==
        LoginStatus.expired) {
      unawaited(
        ref.read(sessionControllerProvider.notifier).requestSessionLogin(),
      );
    }
  }

  Future<void> refreshLectureForInput() async {
    final generation = _sessionGeneration;
    await fetchLecture(forceRefresh: true);
    if (!_isCurrentSession(generation) ||
        state.isBusy ||
        state.error != null ||
        state.isLectureStale ||
        !state.hasCheckedLecture) {
      return;
    }
    state = AttendanceState(
      currentLecture: state.currentLecture,
      hasCheckedLecture: true,
    );
  }

  DateTime? _parseRetryAfter(String? value) {
    if (value == null) return null;
    final now = _now();
    final seconds = int.tryParse(value.trim());
    if (seconds != null) {
      return seconds > 0 ? now.add(Duration(seconds: seconds)) : null;
    }
    try {
      final date = HttpDate.parse(value);
      return date.isAfter(now) ? date : null;
    } on HttpException {
      return null;
    } on FormatException {
      return null;
    }
  }

  bool _hasFreshLectureResult() {
    final fetchedAt = _lastSuccessfulLectureFetchAt;
    if (fetchedAt == null || state.error != null || state.isLectureStale) {
      return false;
    }
    final age = _now().difference(fetchedAt);
    return !age.isNegative && age <= lectureCacheValidity;
  }

  bool useAttendancePage(String body, DateTime receivedAt) {
    if (!ref.read(sessionControllerProvider).isLoggedIn ||
        ref.read(attendanceDataSourceOverrideProvider) != null ||
        state.isBusy ||
        _lectureFetchInFlight != null ||
        (_lastSuccessfulLectureFetchAt?.isAfter(receivedAt) ?? false) ||
        _isExpired(receivedAt)) {
      return false;
    }
    late final LectureFetchResult result;
    try {
      result = _attendanceService.parseLecturePage(body);
    } catch (_) {
      return false;
    }
    if (result.status == LectureFetchStatus.failure) return false;
    _lastSuccessfulLectureFetchAt = receivedAt;
    _submissionNeedsRecovery = false;
    _clearRecoveryNotice();
    state = AttendanceState(
      currentLecture: result.lecture,
      hasCheckedLecture: true,
      submissionResult: state.submissionResult,
    );
    StartupTimeline.finish('lectureShown');
    ref.read(sessionControllerProvider.notifier).confirmAttendanceSession();
    return true;
  }

  Future<Position> getUsersLocation({
    Future<bool> Function()? confirmPermission,
  }) => const AttendanceLocationService().getUsersLocation(
    confirmPermission: confirmPermission,
  );

  /// 출결과 위치 표시가 함께 쓰는 위치 조회. 테스트 환경의 대체 위치를 따른다.
  @protected
  Future<bool> canPrepareLocationSilently() {
    final override =
        _locationProvider ??
        ref.read(attendanceDataSourceOverrideProvider)?.locationProvider;
    if (override != null) return Future.value(true);
    return const AttendanceLocationService().hasGrantedPermission();
  }

  Future<Position> currentPosition({
    Future<bool> Function()? confirmPermission,
  }) {
    final override =
        _locationProvider ??
        ref.read(attendanceDataSourceOverrideProvider)?.locationProvider;
    if (override != null) return override();
    return getUsersLocation(confirmPermission: confirmPermission);
  }

  /// 출석 번호를 제출.
  ///
  /// [requestAuthCode]를 제출한다.
  /// [canContinue]로 로그아웃, 계정 전환, 화면 종료 여부를 확인한다.
  Future<AttendanceSubmissionResult?> performAttendance({
    required Future<String?> Function() requestAuthCode,
    required bool Function() canContinue,
    String? userId,
    Future<bool> Function(AttendanceSubmissionResult previousResult)?
    confirmUnconfirmedRetry,
    Future<bool> Function()? confirmLocationPermission,
  }) async {
    if (state.isBusy ||
        ref.read(sessionControllerProvider).isLoading ||
        state.submissionResult != null ||
        state.error != null ||
        state.isLectureStale ||
        state.currentLecture == null ||
        !canContinue()) {
      return null;
    }
    final lecture = state.currentLecture!;
    final generation = _sessionGeneration;
    _submissionRevision++;
    var submitted = false;
    AttendanceRequestRecord? record;
    AttendanceHistoryRepository? history;
    state = state.copyWith(phase: AttendancePhase.enteringCode);
    try {
      final previousAttempt = _unconfirmedAttempt;
      if (previousAttempt != null &&
          previousAttempt.lecture.name == lecture.name &&
          previousAttempt.lecture.time == lecture.time &&
          mapEquals(
            previousAttempt.lecture.attendanceParams,
            lecture.attendanceParams,
          )) {
        final confirmed =
            await confirmUnconfirmedRetry?.call(previousAttempt.result) ??
            false;
        if (!_isCurrentSession(generation) || !canContinue() || !confirmed) {
          return null;
        }
      }
      final codeRequest = requestAuthCode();
      final locationRequest = await canPrepareLocationSilently()
          ? _prepareLocation()
          : null;
      final authCode = await codeRequest;
      if (!_isCurrentSession(generation) ||
          !canContinue() ||
          authCode == null ||
          authCode.isEmpty) {
        return null;
      }
      state = state.copyWith(phase: AttendancePhase.locating);
      var location = locationRequest != null
          ? await locationRequest
          : await _prepareLocation(
              confirmPermission: confirmLocationPermission,
            );
      if (!_isCurrentSession(generation) || !canContinue()) return null;
      if (_isExpired(location.completedAt)) {
        location = await _prepareLocation(
          confirmPermission: confirmLocationPermission,
        );
        if (!_isCurrentSession(generation) || !canContinue()) return null;
      }
      if (location.error != null) {
        Error.throwWithStackTrace(location.error!, location.stackTrace!);
      }
      final position = location.position!;
      state = state.copyWith(phase: AttendancePhase.submitting);
      submitted = true;
      if (userId != null &&
          userId.isNotEmpty &&
          lecture.attendanceParams.isNotEmpty) {
        final requestedAt = _now().toUtc();
        record = AttendanceRequestRecord(
          id: '${requestedAt.microsecondsSinceEpoch}-${_requestSequence++}',
          lectureName: lecture.name,
          requestedAt: requestedAt,
          authCode: authCode,
          courseKey: AttendanceCourseKey.fromParams(lecture.attendanceParams),
        );
        final repository = ref.read(attendanceHistoryRepositoryProvider);
        history = repository;
        unawaited(_saveRecord(repository, userId, record));
      }
      final result = await _attendanceService.submitAttendance(
        lecture,
        authCode,
        position.latitude.toString(),
        position.longitude.toString(),
      );
      if (_isCurrentSession(generation)) {
        _lastSuccessfulLectureFetchAt = null;
        _clearRecoveryNotice();
        state = AttendanceState(
          phase: AttendancePhase.submitting,
          hasCheckedLecture: true,
          isLectureStale: true,
          submissionResult: result,
        );
        _submissionNeedsRecovery = result.needsSessionRecovery;
        _unconfirmedAttempt = result.isUnconfirmed
            ? (lecture: lecture, result: result)
            : null;
      }
      if (history != null && record != null && userId != null) {
        unawaited(_saveRecord(history, userId, record.withResult(result)));
      }
      return _isCurrentSession(generation) && canContinue() ? result : null;
    } catch (_) {
      if (!_isCurrentSession(generation)) return null;
      rethrow;
    } finally {
      if (_isCurrentSession(generation)) {
        state = state.copyWith(phase: AttendancePhase.idle);
        if (submitted && canContinue() && !deferFlowRefresh) {
          unawaited(fetchLecture(forceRefresh: true));
        }
      }
    }
  }

  bool _isExpired(DateTime completedAt) {
    final age = _now().difference(completedAt);
    return age.isNegative || age > lectureCacheValidity;
  }

  Future<
    ({
      Position? position,
      Object? error,
      StackTrace? stackTrace,
      DateTime completedAt,
    })
  >
  _prepareLocation({Future<bool> Function()? confirmPermission}) async {
    try {
      final position = await currentPosition(
        confirmPermission: confirmPermission,
      );
      return (
        position: position,
        error: null,
        stackTrace: null,
        completedAt: _now(),
      );
    } catch (error, stackTrace) {
      return (
        position: null,
        error: error,
        stackTrace: stackTrace,
        completedAt: _now(),
      );
    }
  }

  Future<void> _saveRecord(
    AttendanceHistoryRepository history,
    String userId,
    AttendanceRequestRecord record,
  ) async {
    try {
      await history.save(userId, record);
    } catch (e, stack) {
      logMsg(
        '출결 요청 기록을 저장하지 못했어요.',
        level: LogLevel.error,
        error: e,
        stackTrace: stack,
      );
    } finally {
      if (ref.mounted) ref.invalidate(attendanceHistoryProvider(userId));
    }
  }
}
