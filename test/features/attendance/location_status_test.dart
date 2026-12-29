import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hongik_ingan/core/theme/theme.dart';
import 'package:hongik_ingan/features/attendance/application/attendance_controller.dart';
import 'package:hongik_ingan/features/attendance/domain/lecture.dart';
import 'package:hongik_ingan/features/attendance/presentation/location_status.dart';
import 'package:hongik_ingan/features/auth/application/session_controller.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('checks before login when permitted and keeps the result', (
    tester,
  ) async {
    _useScreenHeight(tester, 900);
    final attendance = _Attendance();
    final session = _Session();
    await tester.pumpWidget(
      _subject(attendance, session, LocationPermission.whileInUse),
    );
    await tester.pumpAndSettle();
    expect(attendance.requests, 1);

    session.signIn();
    await tester.pumpAndSettle();
    expect(attendance.requests, 1);
    expect(find.text('홍익대로부터 100m'), findsOneWidget);
    expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);

    attendance.showLecture();
    await tester.pumpAndSettle();
    expect(attendance.requests, 2);

    session.signIn('other');
    await tester.pumpAndSettle();
    expect(attendance.requests, 3);

    session.signOut();
    await tester.pumpAndSettle();
    expect(find.text('위치 확인'), findsOneWidget);
    expect(attendance.requests, 3);

    // 로그아웃할 때 버렸으므로 다시 로그인하면 새로 확인한다.
    session.signIn();
    await tester.pumpAndSettle();
    expect(attendance.requests, 4);
  });

  testWidgets('retries at login when the early check failed', (tester) async {
    _useScreenHeight(tester, 900);
    final attendance = _Attendance()..fails = true;
    final session = _Session();
    await tester.pumpWidget(
      _subject(attendance, session, LocationPermission.whileInUse),
    );
    await tester.pumpAndSettle();
    expect(attendance.requests, 1);

    attendance.fails = false;
    session.signIn();
    await tester.pumpAndSettle();
    expect(attendance.requests, 2);
    expect(find.text('홍익대로부터 100m'), findsOneWidget);
  });

  testWidgets('explains and asks for an undecided permission only on login', (
    tester,
  ) async {
    _useScreenHeight(tester, 900);
    final attendance = _Attendance();
    final session = _Session();
    await tester.pumpWidget(
      _subject(attendance, session, LocationPermission.denied),
    );
    await tester.pumpAndSettle();
    expect(attendance.requests, 0);

    session.signIn();
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('location-permission-rationale')),
      findsOneWidget,
    );
    expect(attendance.requests, 0);

    await tester.tap(find.text('계속'));
    await tester.pumpAndSettle();
    expect(attendance.requests, 1);

    attendance.showLecture();
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(attendance.requests, 1);
  });

  testWidgets(
    'skips requesting permission on later and explains again on manual tap',
    (tester) async {
      _useScreenHeight(tester, 900);
      final attendance = _Attendance();
      final session = _Session();
      await tester.pumpWidget(
        _subject(attendance, session, LocationPermission.denied),
      );
      await tester.pumpAndSettle();

      session.signIn();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('location-permission-rationale')),
        findsOneWidget,
      );
      await tester.tap(find.text('나중에'));
      await tester.pumpAndSettle();
      expect(attendance.requests, 0);

      await tester.tap(find.text('위치 확인'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('location-permission-rationale')),
        findsOneWidget,
      );
      await tester.tap(find.text('계속'));
      await tester.pumpAndSettle();
      expect(attendance.requests, 1);
    },
  );

  testWidgets('waits for a tap after a refusal and can retry', (tester) async {
    _useScreenHeight(tester, 900);
    final attendance = _Attendance()..fails = true;
    await tester.pumpWidget(
      _subject(
        attendance,
        _Session()..initial = true,
        LocationPermission.deniedForever,
      ),
    );
    await tester.pumpAndSettle();
    expect(attendance.requests, 0);

    await tester.tap(find.text('위치 확인'));
    await tester.pumpAndSettle();
    expect(attendance.requests, 1);

    attendance.fails = false;
    expect(find.text('위치 확인 실패'), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('위치 확인 실패')).style!.color,
      themeData.colorScheme.error,
    );
    await tester.tap(find.text('위치 확인 실패'));
    await tester.pumpAndSettle();
    expect(attendance.requests, 2);
    expect(find.text('홍익대로부터 100m'), findsOneWidget);
  });

  testWidgets(
    'clears displayed location immediately on account switch even when permission is denied',
    (tester) async {
      _useScreenHeight(tester, 900);
      final attendance = _Attendance();
      final session = _Session()..initial = true;
      await tester.pumpWidget(
        _subject(attendance, session, LocationPermission.deniedForever),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('위치 확인'));
      await tester.pumpAndSettle();
      expect(find.text('홍익대로부터 100m'), findsOneWidget);

      session.signIn('other');
      await tester.pumpAndSettle();
      expect(find.text('홍익대로부터 100m'), findsNothing);
      expect(find.text('위치 확인'), findsOneWidget);
    },
  );

  for (final (accuracy, expected) in [
    (500.0, '홍익대로부터 100m'),
    (5000.0, '위치가 정확하지 않아요'),
  ]) {
    testWidgets('warns only above 500m accuracy: $accuracy', (tester) async {
      _useScreenHeight(tester, 900);
      await tester.pumpWidget(
        _subject(
          _Attendance()..accuracy = accuracy,
          _Session()..initial = true,
          LocationPermission.whileInUse,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.text(expected)).style!.color,
        accuracy > 500
            ? themeData.colorScheme.error
            : themeData.colorScheme.onSurfaceVariant,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('checks again when the screen comes back', (tester) async {
    _useScreenHeight(tester, 900);
    final attendance = _Attendance();
    await tester.pumpWidget(
      _subject(
        attendance,
        _Session()..initial = true,
        LocationPermission.whileInUse,
      ),
    );
    await tester.pumpAndSettle();
    expect(attendance.requests, 1);

    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(attendance.requests, 2);
  });
}

void _useScreenHeight(
  WidgetTester tester,
  double height, {
  double width = 390,
}) {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _subject(
  _Attendance attendance,
  _Session session,
  LocationPermission permission,
) => ProviderScope(
  overrides: [
    attendanceProvider.overrideWith(() => attendance),
    sessionControllerProvider.overrideWith(() => session),
    locationPermissionProvider.overrideWithValue(() async => permission),
  ],
  child: MaterialApp(
    theme: themeData,
    home: const Scaffold(
      body: Column(children: [LocationTracker(), LocationStatusLine()]),
    ),
  ),
);

class _Session extends SessionController {
  var initial = false;

  @override
  SessionState build() => initial
      ? const SessionState(isLoggedIn: true, userId: 'student')
      : const SessionState();
  void signIn([String userId = 'student']) =>
      state = SessionState(isLoggedIn: true, userId: userId);
  void signOut() => state = const SessionState();
}

class _Attendance extends AttendanceController {
  var requests = 0;
  var fails = false;
  var accuracy = 79.0;

  @override
  AttendanceState build() => const AttendanceState();

  void showLecture() => state = AttendanceState(
    hasCheckedLecture: true,
    currentLecture: Lecture(
      name: 'Lecture',
      time: '12:00',
      attendanceParams: {},
    ),
  );

  /// 캠퍼스 기준점에서 북쪽으로 약 100m.
  @override
  Future<Position> getUsersLocation({
    Future<bool> Function()? confirmPermission,
  }) async {
    requests++;
    if (fails) throw Exception('위치를 가져오지 못했어요.');
    return Position(
      latitude: 37.55126,
      longitude: 126.92543,
      timestamp: DateTime(2026),
      accuracy: accuracy,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );
  }
}
