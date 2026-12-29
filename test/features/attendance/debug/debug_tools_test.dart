import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/core/theme/theme.dart';
import 'package:hongik_ingan/core/time/campus_clock.dart';
import 'package:hongik_ingan/features/attendance/application/attendance_controller.dart';
import 'package:hongik_ingan/features/attendance/application/timetable_provider.dart';
import 'package:hongik_ingan/features/attendance/debug/debug_tools.dart';
import 'package:hongik_ingan/features/attendance/domain/timetable_term.dart';
import 'package:hongik_ingan/features/auth/application/session_controller.dart';
import 'package:hongik_ingan/features/seat/application/seat_assignment_provider.dart';
import 'package:hongik_ingan/features/seat/data/seat_assignment_store.dart';
import 'package:hongik_ingan/features/student_card/application/student_card_provider.dart';
import 'package:hongik_ingan/features/student_card/data/student_card_device_store.dart';
import 'package:hongik_ingan/features/update/presentation/update_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubSessionController extends SessionController {
  _StubSessionController(this._initial);
  final SessionState _initial;

  @override
  SessionState build() => _initial;
}

class _StubAttendanceController extends AttendanceController {
  @override
  AttendanceState build() => const AttendanceState();
}

void main() {
  testWidgets(
    'DebugTools sheet exposes term, clock, resets, and update preview',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'seat_assignment_notice_accepted_C211136': true,
        'seat_assignment_dismissed_key_C211136': 'seat-1',
        'student_card_notice_accepted:C211136': true,
        'timetable_v1.C211136': '{"date":"2026-12-23","periods":[]}',
        'app_install_promo_dismissed_until': DateTime.now()
            .add(const Duration(days: 1))
            .millisecondsSinceEpoch,
        'seen_feature_hints': ['my_seat_intro'],
      });

      final container = ProviderContainer(
        overrides: [
          sessionControllerProvider.overrideWith(
            () => _StubSessionController(
              const SessionState(isLoggedIn: true, userId: 'C211136'),
            ),
          ),
          attendanceProvider.overrideWith(_StubAttendanceController.new),
          seatAssignmentStoreProvider.overrideWithValue(SeatAssignmentStore()),
          studentCardDeviceStoreProvider.overrideWithValue(
            StudentCardDeviceStore(),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: themeData,
            home: const Scaffold(body: Align(child: DebugTools())),
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey('debug-tools-toggle')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('debug-tools-sheet')), findsOneWidget);

      await tester.tap(
        find.byKey(ValueKey('debug-term-${TimetableTerm.values.first.name}')),
      );
      await tester.pumpAndSettle();
      expect(
        container.read(debugTimetableTermProvider),
        TimetableTerm.values.first,
      );

      await tester.tap(find.byKey(const ValueKey('debug-clock-inClass')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('debug-tools-status')), findsOneWidget);
      final fixed = container.read(debugCampusTimeProvider);
      expect(fixed, isNotNull);
      expect(fixed!.hour, 10);
      expect(fixed.minute, 20);
      expect(fixed.weekday, lessThan(DateTime.saturday));

      for (final key in const [
        'debug-reset-seat-consent',
        'debug-reset-student-card-consent',
        'debug-reset-timetable-cache',
        'debug-reset-seat-dismissed',
        'debug-reset-install-promo',
        'debug-reset-feature-hints',
      ]) {
        final target = find.byKey(ValueKey(key));
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('seat_assignment_notice_accepted_C211136'), isNull);
      expect(prefs.getString('seat_assignment_dismissed_key_C211136'), isNull);
      expect(prefs.getBool('student_card_notice_accepted:C211136'), isNull);
      expect(prefs.getString('timetable_v1.C211136'), isNull);
      expect(prefs.getInt('app_install_promo_dismissed_until'), isNull);
      expect(prefs.getStringList('seen_feature_hints'), isNull);

      expect(
        find.byKey(const ValueKey('debug-preview-feature-hints')),
        findsOneWidget,
      );

      final preview = find.byKey(const ValueKey('debug-preview-update-dialog'));
      await tester.ensureVisible(preview);
      await tester.pumpAndSettle();
      await tester.tap(preview);
      await tester.pumpAndSettle();
      expect(find.byType(UpdateDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
