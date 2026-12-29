import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/core/network/school_request_options.dart';
import 'package:hongik_ingan/core/network/school_transport.dart';
import 'package:hongik_ingan/core/network/school_transport_provider.dart';
import 'package:hongik_ingan/core/time/campus_clock.dart';
import 'package:hongik_ingan/features/attendance/application/attendance_controller.dart';
import 'package:hongik_ingan/features/attendance/application/timetable_provider.dart';
import 'package:hongik_ingan/features/attendance/data/timetable_service.dart';
import 'package:hongik_ingan/features/attendance/domain/class_period.dart';
import 'package:hongik_ingan/features/attendance/domain/timetable_term.dart';
import 'package:hongik_ingan/features/auth/application/session_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _saved = ClassPeriod(
  weekday: DateTime.monday,
  period: 1,
  startMinute: 540,
  name: '저장한 수업',
);

void main() {
  for (final (label, savedDate, requests, name) in [
    ('오늘 저장한 시간표가 있으면 조회하지 않는다', '2026-12-21', 0, '저장한 수업'),
    ('날짜가 지난 시간표는 다시 조회한다', '2026-12-20', 1, '새 수업'),
  ]) {
    test(label, () async {
      SharedPreferences.setMockInitialValues({});
      await TimetableService.save('student', savedDate, const [_saved]);
      final transport = _Transport();
      final container = ProviderContainer.test(
        overrides: [
          schoolTransportProvider.overrideWithValue(transport),
          sessionControllerProvider.overrideWith(_Session.new),
          attendanceProvider.overrideWithBuild(
            (_, _) => const AttendanceState(hasCheckedLecture: true),
          ),
          campusClockProvider.overrideWithValue(
            () => DateTime.utc(2026, 12, 21, 9),
          ),
        ],
      );
      container.listen(timetableProvider, (_, _) {});
      await pumpEventQueue();

      expect(transport.requests, requests);
      expect(container.read(timetableProvider).single.name, name);
    });
  }

  for (final (label, term, name) in [
    ('학교가 보여주는 학기는 실제 시간표를 쓴다', TimetableTerm.second, '새 수업'),
    ('학교가 주지 않는 학기는 예시를 쓴다', TimetableTerm.first, '1학기 예시 자료구조'),
  ]) {
    test(label, () async {
      SharedPreferences.setMockInitialValues({});
      final container = ProviderContainer.test(
        overrides: [
          schoolTransportProvider.overrideWithValue(_Transport()),
          sessionControllerProvider.overrideWith(_Session.new),
          attendanceProvider.overrideWithBuild(
            (_, _) => const AttendanceState(),
          ),
        ],
      );
      container.read(debugTimetableTermProvider.notifier).select(term);
      container.listen(timetableProvider, (_, _) {});
      await pumpEventQueue();

      expect(container.read(timetableProvider).first.name, name);
      expect(await TimetableService.load('student'), isNull);
    });
  }
}

class _Session extends SessionController {
  @override
  SessionState build() =>
      const SessionState(isLoggedIn: true, userId: 'student');
}

class _Transport implements SchoolTransport {
  var requests = 0;

  @override
  Future<Response<T>> get<T>(
    String target, {
    Map<String, dynamic>? queryParameters,
    SchoolRequestOptions options = const SchoolRequestOptions(),
  }) async {
    requests++;
    const body =
        '<h4>2026학년도 2학기</h4><table><tr><th>교시</th><th>월</th></tr>'
        '<tr><td>1교시 09:00</td><td>새 수업</td></tr></table>';
    return Response<T>(
      data: body as T,
      statusCode: 200,
      requestOptions: RequestOptions(path: target),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
