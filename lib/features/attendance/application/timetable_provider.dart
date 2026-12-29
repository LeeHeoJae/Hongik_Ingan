import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hongik_ingan/core/logging/logger.dart';
import 'package:hongik_ingan/core/time/campus_clock.dart';
import 'package:hongik_ingan/features/auth/application/session_controller.dart';

import '../data/timetable_service.dart';
import '../debug/sample_timetable.dart';
import '../domain/class_period.dart';
import '../domain/timetable_term.dart';
import 'attendance_controller.dart';
import 'attendance_data_source.dart';

/// 디버그 모드에서 고른 학기. null이면 평소처럼 조회한다.
final debugTimetableTermProvider =
    NotifierProvider<DebugTimetableTerm, TimetableTerm?>(
      DebugTimetableTerm.new,
    );

class DebugTimetableTerm extends Notifier<TimetableTerm?> {
  @override
  TimetableTerm? build() => null;

  void select(TimetableTerm? term) => state = term;
}

/// 로그인한 학생의 주간 시간표. 비어 있으면 알 수 없는 상태다.
final timetableProvider =
    NotifierProvider<TimetableController, List<ClassPeriod>>(
      TimetableController.new,
    );

class TimetableController extends Notifier<List<ClassPeriod>> {
  var _generation = 0;
  var _fetched = false;
  var _fetching = false;

  @override
  List<ClassPeriod> build() {
    final userId = ref.watch(
      sessionControllerProvider.select(
        (session) => session.isLoggedIn ? session.userId : null,
      ),
    );
    final term = ref.watch(debugTimetableTermProvider);
    final generation = ++_generation;
    _fetched = false;
    _fetching = false;
    if (userId == null) return const [];
    if (term != null) {
      // 고른 학기는 저장한 시간표와 섞지 않는다.
      unawaited(_loadTerm(term, generation));
      return const [];
    }
    final restored = _restore(userId, generation);
    // 수업 확인으로 학교 세션이 검증된 뒤에 조회한다.
    ref.listen(
      attendanceProvider.select(
        (state) =>
            state.hasCheckedLecture &&
            state.error == null &&
            !state.isLectureStale &&
            !state.sessionExpired,
      ),
      (_, verified) {
        if (verified) {
          unawaited(restored.then((_) => _fetch(userId, generation)));
        }
      },
      fireImmediately: true,
    );
    return const [];
  }

  bool _isCurrent(int generation) => ref.mounted && generation == _generation;

  Future<void> _loadTerm(TimetableTerm term, int generation) async {
    try {
      final served = await TimetableService(
        ref.read(attendanceTransportProvider),
      ).fetchTerm(term);
      if (!_isCurrent(generation)) return;
      state = served ?? sampleTimetable(term);
      logMsg(
        '${term.label} 시간표: ${served == null ? '예시' : '학교'} ${state.length}교시',
        level: LogLevel.info,
      );
    } catch (error) {
      logMsg('시간표를 불러오지 못했어요.', level: LogLevel.warning, error: error);
    }
  }

  String get _today => campusDateKey(ref.read(campusClockProvider)());

  /// 오늘 받은 시간표가 있으면 다시 조회하지 않는다.
  Future<void> _restore(String userId, int generation) async {
    try {
      final saved = await TimetableService.load(userId);
      if (saved == null || !_isCurrent(generation)) return;
      state = saved.periods;
      _fetched = saved.periods.isNotEmpty && saved.date == _today;
    } catch (error) {
      logMsg('저장한 시간표를 읽지 못했어요.', level: LogLevel.warning, error: error);
    }
  }

  Future<void> _fetch(String userId, int generation) async {
    if (!_isCurrent(generation) || _fetched || _fetching) return;
    _fetching = true;
    try {
      final periods = await TimetableService(
        ref.read(attendanceTransportProvider),
      ).fetch();
      if (!_isCurrent(generation)) return;
      _fetched = true;
      state = periods;
      logMsg('시간표 조회 완료: ${periods.length}교시', level: LogLevel.info);
      await TimetableService.save(userId, _today, periods);
    } catch (error) {
      // 다음에 세션이 다시 검증되면 재시도하고, 그동안은 저장한 시간표를 쓴다.
      logMsg('시간표를 불러오지 못했어요.', level: LogLevel.warning, error: error);
    } finally {
      if (_isCurrent(generation)) _fetching = false;
    }
  }
}
