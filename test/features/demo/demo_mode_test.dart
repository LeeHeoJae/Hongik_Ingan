import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/app/app_session_effects.dart';
import 'package:hongik_ingan/core/app_config.dart';
import 'package:hongik_ingan/core/network/school_transport.dart';
import 'package:hongik_ingan/core/network/school_transport_provider.dart';
import 'package:hongik_ingan/core/user_dao.dart';
import 'package:hongik_ingan/features/attendance/application/attendance_controller.dart';
import 'package:hongik_ingan/features/attendance/application/attendance_data_source.dart';
import 'package:hongik_ingan/features/auth/application/session_controller.dart';
import 'package:hongik_ingan/features/auth/application/session_effects.dart';
import 'package:hongik_ingan/features/demo/demo_mode.dart';
import 'package:hongik_ingan/features/seat/application/seat_assignment_provider.dart';
import 'package:hongik_ingan/features/seat/data/seat_reminder_scheduler.dart';
import 'package:hongik_ingan/features/student_card/application/student_card_provider.dart';
import 'package:hongik_ingan/features/student_card/data/demo_student_card_client.dart';
import 'package:hongik_ingan/features/update/domain/update_check_result.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('demo account uses only sample data and leaves it on logout', () async {
    SharedPreferences.setMockInitialValues({});
    final transport = _NoNetworkTransport();
    final reminder = _RecordingReminderScheduler();
    final container = ProviderContainer.test(
      overrides: [
        schoolTransportProvider.overrideWithValue(transport),
        sessionEffectsProvider.overrideWith(AppSessionEffects.new),
        seatReminderSchedulerProvider.overrideWithValue(reminder),
        sessionControllerProvider.overrideWith(
          () => SessionController(
            appConfig: AppConfig(
              loadPreferences: SharedPreferences.getInstance,
            ),
            userDao: _UntouchedUserDao(),
            updateChecker: () async => const UpdateCheckResult.upToDate(),
          ),
        ),
      ],
    );
    final session = container.read(sessionControllerProvider.notifier);

    final result = await session.login(' Demo ', demoPassword);
    await container.read(attendanceProvider.notifier).fetchLecture();

    expect(result.isSuccess, isTrue);
    expect(container.read(sessionControllerProvider).isLoggedIn, isTrue);
    expect(container.read(sessionControllerProvider).userId, demoId);
    expect(
      container.read(attendanceProvider).currentLecture?.name,
      '모바일 앱 프로그래밍',
    );
    expect(await session.resolveCurrentCredentials(), (demoId, demoPassword));
    final card = container.read(studentCardClientProvider);
    expect(card, isA<DemoStudentCardClient>());
    final seat = await container
        .read(seatAssignmentServiceProvider)
        .fetchAssignment(studentId: demoId, password: demoPassword);
    expect(seat.current?.seatNumber, '12');
    await session.revalidateSessionOnResume(demoId, demoPassword);

    await session.logout();

    expect(container.read(demoModeProvider), isFalse);
    expect(container.read(sessionControllerProvider).isLoggedIn, isFalse);
    expect(container.read(attendanceDataSourceOverrideProvider), isNull);
    expect(container.read(attendanceProvider).currentLecture, isNull);
    expect(reminder.cancelCalls, 1);
    expect(
      container.read(studentCardClientProvider),
      isNot(isA<DemoStudentCardClient>()),
    );
    expect(transport.calls, isEmpty);
  });
}

/// 체험 모드가 학교 서버나 로그인 세션을 건드리면 [calls]에 남는다.
class _NoNetworkTransport implements SchoolTransport {
  final calls = <String>[];

  @override
  dynamic noSuchMethod(Invocation invocation) {
    calls.add('${invocation.memberName}');
    throw StateError('unexpected school request: ${invocation.memberName}');
  }
}

class _RecordingReminderScheduler extends SeatReminderScheduler {
  var cancelCalls = 0;

  @override
  Future<void> cancel() async {
    cancelCalls++;
  }
}

class _UntouchedUserDao implements UserDao {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected storage access: ${invocation.memberName}');
}
