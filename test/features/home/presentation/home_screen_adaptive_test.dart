import 'dart:io' show File;
import 'dart:math' as math;
import 'dart:async';

import 'package:hongik_ingan/features/update/domain/update_info.dart';
import 'package:hongik_ingan/features/update/domain/update_check_result.dart';

import 'dart:ui' as ui;

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/app/app.dart';
import 'package:hongik_ingan/core/app_info.dart';
import 'package:hongik_ingan/core/haptics/app_haptics.dart';
import 'package:hongik_ingan/core/network/school_request_options.dart';
import 'package:hongik_ingan/core/network/school_transport.dart';
import 'package:hongik_ingan/core/network/school_transport_provider.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_segmented_selector.dart';
import 'package:hongik_ingan/core/presentation/widgets/jump_ripple_attention.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/core/theme/theme.dart';
import 'package:hongik_ingan/core/time/campus_clock.dart';
import 'package:hongik_ingan/features/cafeteria_menu/application/cafeteria_menu_controller.dart';
import 'package:hongik_ingan/features/cafeteria_menu/domain/cafeteria_menu.dart';
import 'package:hongik_ingan/features/cafeteria_menu/presentation/widgets/cafeteria_menu_date_selector.dart';
import 'package:hongik_ingan/features/cafeteria_menu/presentation/widgets/cafeteria_selector.dart';
import 'package:hongik_ingan/features/attendance/application/attendance_controller.dart';
import 'package:hongik_ingan/features/attendance/application/attendance_history_provider.dart';
import 'package:hongik_ingan/features/attendance/domain/attendance_request_record.dart';
import 'package:hongik_ingan/features/attendance/domain/lecture.dart';
import 'package:hongik_ingan/features/attendance/domain/attendance_submission_result.dart';
import 'package:hongik_ingan/features/auth/application/session_controller.dart';
import 'package:hongik_ingan/features/auth/domain/session_recovery_result.dart';
import 'package:hongik_ingan/features/home/presentation/home_screen.dart';
import 'package:hongik_ingan/features/home/presentation/home_splash_messages.dart';
import 'package:hongik_ingan/features/home/presentation/widgets/home_splash_brand.dart';
import 'package:hongik_ingan/features/home/presentation/layouts/home_service_workspace.dart';
import 'package:hongik_ingan/features/home/presentation/widgets/home_attendance_density.dart';
import 'package:hongik_ingan/features/home/presentation/widgets/home_header.dart';
import 'package:hongik_ingan/features/home/presentation/widgets/app_info_dialog.dart';
import 'package:hongik_ingan/features/home/presentation/home_campus_time_provider.dart';
import 'package:hongik_ingan/features/attendance/presentation/attendance_code_form.dart';
import 'package:hongik_ingan/features/attendance/presentation/attendance_records_view.dart';
import 'package:hongik_ingan/features/update/presentation/update_dialog.dart';
import 'package:hongik_ingan/features/seat/application/seat_assignment_provider.dart';
import 'package:hongik_ingan/features/seat/application/seat_controller.dart';
import 'package:hongik_ingan/features/seat/data/seat_reminder_scheduler.dart';
import 'package:hongik_ingan/features/seat/domain/seat.dart';
import 'package:hongik_ingan/features/seat/presentation/widgets/seat_location_selector.dart';
import 'package:hongik_ingan/features/student_card/application/student_card_provider.dart';
import 'package:hongik_ingan/features/student_card/data/demo_student_card_client.dart';
import 'package:hongik_ingan/features/student_card/data/student_card_device_store.dart';
import 'package:hongik_ingan/features/student_card/domain/student_card_models.dart';
import 'package:hongik_ingan/features/student_card/presentation/student_card_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../support/load_app_fonts.dart';
import '../../../support/dismiss_attendance_records.dart';

void main() {
  // Layout expectations need the app fonts in any test order.
  setUpAll(loadAppFonts);

  testWidgets('login preparation starts after initial session restoration', (
    tester,
  ) async {
    final initialInput = Completer<(String?, String?)>();
    await tester.pumpWidget(
      _subject(
        sessionState: const SessionState(),
        initialInput: initialInput.future,
      ),
    );
    await tester.pump();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(HomeScreen)),
    );
    final session = container.read(
      sessionControllerProvider.notifier,
    ) as _PreviewSessionController;
    expect(session.loginPagePreparations, 0);

    initialInput.complete((null, null));
    await tester.pumpAndSettle();
    expect(find.text('통합 로그인'), findsOneWidget);
    expect(session.loginPagePreparations, 1);
  });

  testWidgets('security code opens in a separate dialog and can be cancelled', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 667);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(
      _subject(
        sessionState: const SessionState(
          loginStatus: LoginStatus.securityCodeRequired,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(HomeScreen)),
    );
    final session = container.read(
      sessionControllerProvider.notifier,
    ) as _PreviewSessionController;
    final dialog = find.byType(Dialog);
    final code = find.widgetWithText(TextField, '보안코드 6자리');
    expect(find.descendant(of: dialog, matching: code), findsOneWidget);
    expect(tester.getRect(code).bottom, lessThanOrEqualTo(667 - 280));
    expect(tester.widget<TextField>(code).obscureText, isFalse);
    expect(
      tester.widget<TextField>(code).autofillHints,
      contains(AutofillHints.oneTimeCode),
    );

    await tester.tap(find.text('확인하고 로그인'));
    await tester.pump();
    expect(find.text('보안코드 6자리를 입력해 주세요.'), findsOneWidget);
    await tester.enterText(code, '001234');
    await tester.pump();
    final editable = tester.state<EditableTextState>(
      find.descendant(of: code, matching: find.byType(EditableText)),
    );
    expect(editable.buildTextSpan().toPlainText(), '•••••4');

    session.show(
      const SessionState(loginStatus: LoginStatus.verifyingSecurityCode),
    );
    await tester.pump();
    expect(tester.widget<TextField>(code).readOnly, isTrue);
    expect(tester.widget<TextField>(code).controller!.text, '001234');
    session.show(
      const SessionState(loginStatus: LoginStatus.securityCodeRequired),
    );
    await tester.pump();
    expect(tester.widget<TextField>(code).controller!.text, '001234');

    await tester.tap(find.bySemanticsLabel('닫기'));
    await tester.pumpAndSettle();
    expect(code, findsNothing);
    expect(
      container.read(sessionControllerProvider).loginStatus,
      LoginStatus.required,
    );

    session.show(
      const SessionState(loginStatus: LoginStatus.securityCodeRequired),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(code).controller!.text, isEmpty);
    session.show(const SessionState(loginStatus: LoginStatus.required));
    await tester.pumpAndSettle();
    expect(code, findsNothing);
  });

  testWidgets('promoting attendance does not fetch the lecture', (
    tester,
  ) async {
    await tester.pumpWidget(
      _subject(
        sessionState: const SessionState(isLoggedIn: true, userId: 'student'),
        attendanceState: AttendanceState(
          hasCheckedLecture: true,
          currentLecture: Lecture(
            name: 'Course',
            time: '10:00',
            attendanceParams: const {'lecture': '1'},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(HomeScreen)),
    );
    final attendance = container.read(
      attendanceProvider.notifier,
    ) as _PreviewAttendanceController;

    await tester.tap(find.text(HomeService.seat.title));
    await tester.pumpAndSettle();
    final manualRefreshCount = attendance.manualRefreshCount;
    final automaticRefreshCount = attendance.automaticRefreshCount;
    await tester.tap(find.text(HomeService.attendance.title));
    await tester.pumpAndSettle();

    expect(attendance.manualRefreshCount, manualRefreshCount);
    expect(attendance.automaticRefreshCount, automaticRefreshCount);
  });

  testWidgets(
    'lecture discovery haptics ignore repeat fetches and stale data',
    (tester) async {
      final effects = <String>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          effects.add(call.arguments as String);
        }
        return null;
      });
      addTearDown(() {
        AppHaptics.instance.cancel();
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      });
      await tester.pumpWidget(
        _subject(
          sessionState: const SessionState(isLoggedIn: true, userId: 'student'),
          attendanceState: const AttendanceState(hasCheckedLecture: true),
        ),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
      );
      final controller = container.read(
        attendanceProvider.notifier,
      ) as _PreviewAttendanceController;
      Lecture lecture(String request) => Lecture(
        name: 'Course',
        time: '12:00',
        attendanceParams: {'request': request},
      );
      Future<void> show(AttendanceState state) async {
        // Do not let the global cooldown hide an accidental duplicate event.
        AppHaptics.instance.cancel();
        controller.show(state);
        await tester.pumpAndSettle();
      }

      await show(
        AttendanceState(currentLecture: lecture('1'), hasCheckedLecture: true),
      );
      expect(effects, ['HapticFeedbackType.mediumImpact']);
      await show(
        AttendanceState(
          currentLecture: lecture('1'),
          hasCheckedLecture: true,
          phase: AttendancePhase.fetchingLecture,
        ),
      );
      await show(
        AttendanceState(currentLecture: lecture('1'), hasCheckedLecture: true),
      );
      expect(effects.length, 1);
      await show(
        AttendanceState(
          currentLecture: lecture('1'),
          hasCheckedLecture: true,
          isLectureStale: true,
          error: 'Connection unavailable',
        ),
      );
      await show(
        AttendanceState(currentLecture: lecture('1'), hasCheckedLecture: true),
      );
      expect(effects.length, 1);
      await show(
        AttendanceState(
          currentLecture: lecture('2'),
          hasCheckedLecture: true,
          isLectureStale: true,
        ),
      );
      expect(effects.length, 1);
      await show(
        AttendanceState(currentLecture: lecture('3'), hasCheckedLecture: true),
      );
      expect(effects, [
        'HapticFeedbackType.mediumImpact',
        'HapticFeedbackType.mediumImpact',
      ]);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final width in [390.0, 1440.0]) {
    for (final dark in [false, true]) {
      testWidgets(
        'session recovery phases keep attendance visible $width $dark',
        (tester) async {
          await tester.runAsync(loadAppFonts);
          tester.view.physicalSize = Size(width, 900);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            _subject(
              sessionState: const SessionState(
                isLoggedIn: true,
                userId: 'student',
              ),
              attendanceState: AttendanceState(
                currentLecture: Lecture(
                  name: 'Saved course',
                  time: '10:00',
                  attendanceParams: {},
                ),
                hasCheckedLecture: true,
                isLectureStale: true,
              ),
              themeMode: dark ? ThemeMode.dark : ThemeMode.light,
            ),
          );
          await tester.pumpAndSettle();
          final container = ProviderScope.containerOf(
            tester.element(find.byType(HomeScreen)),
          );
          final session = container.read(
            sessionControllerProvider.notifier,
          ) as _PreviewSessionController;
          for (final phase in SessionRecoveryPhase.values.where(
            (phase) => phase != SessionRecoveryPhase.idle,
          )) {
            session.show(
              SessionState(
                isLoggedIn: true,
                userId: 'student',
                loginStatus:
                    phase == SessionRecoveryPhase.restoringSession ||
                        phase == SessionRecoveryPhase.loggingIn
                    ? LoginStatus.recoveringSession
                    : LoginStatus.required,
                recoveryPhase: phase,
              ),
            );
            await tester.pumpAndSettle();
            expect(find.byType(TextField), findsNothing);
            expect(find.text('Saved course'), findsOneWidget);
            expect(
              find.descendant(
                of: find.byKey(const ValueKey('attendance-status-message')),
                matching: find.text(phase.message!),
              ),
              findsOneWidget,
            );
            expect(find.text('출결 번호 입력'), findsNothing);
            final action = tester.widget<ElevatedButton>(
              find.byType(ElevatedButton).first,
            );
            expect(
              action.onPressed == null,
              phase == SessionRecoveryPhase.restoringSession ||
                  phase == SessionRecoveryPhase.loggingIn,
            );
            expect(tester.takeException(), isNull);
          }
        },
      );

      testWidgets('initial automatic login keeps fields hidden $width $dark', (
        tester,
      ) async {
        await tester.runAsync(loadAppFonts);
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          _subject(
            sessionState: const SessionState(
              loginStatus: LoginStatus.checkingSession,
              userId: 'student',
            ),
            attendanceState: const AttendanceState(),
            themeMode: dark ? ThemeMode.dark : ThemeMode.light,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(TextField), findsNothing);
        expect(find.text('저장된 로그인 정보를 확인하고 있어요'), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp('로그인한 학번')), findsNothing);
        final container = ProviderScope.containerOf(
          tester.element(find.byType(HomeScreen)),
        );
        final session = container.read(
          sessionControllerProvider.notifier,
        ) as _PreviewSessionController;
        session.show(
          const SessionState(
            loginStatus: LoginStatus.automaticLogin,
            userId: 'student',
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(TextField), findsNothing);
        expect(find.text('자동으로 로그인하고 있어요'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final width in [390.0, 1440.0]) {
    for (final messages in [
      const ['First!', 'Next!', 'First!'],
      const ['Only!'],
      const <String>[],
    ]) {
      testWidgets('logo tap changes splash $width $messages', (tester) async {
        await tester.runAsync(loadAppFonts);
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          _subject(
            sessionState: const SessionState(),
            splashMessages: messages,
          ),
        );
        await tester.pumpAndSettle();

        final logo = find.byWidgetPredicate(
          (widget) =>
              widget is Semantics && widget.properties.label == '홍익인간 앱 로고',
        );
        final splash = find.byKey(const ValueKey('home-splash-text'));
        final header = find.byKey(const ValueKey('home-page-header'));
        final bounds = tester.getRect(header);
        String? currentText() =>
            messages.isEmpty ? null : tester.widget<Text>(splash).data;

        for (var tap = 0; tap < 3; tap++) {
          final before = currentText();
          await tester.tap(logo);
          await tester.pumpAndSettle();
          if (messages.toSet().length > 1) {
            expect(currentText(), isNot(before));
            expect(messages, contains(currentText()));
          } else {
            expect(currentText(), before);
          }
          expect(tester.getRect(header), bounds);
          expect(tester.takeException(), isNull);
        }
      });
    }
  }

  for (final width in [390.0, 1200.0]) {
    for (final loggedIn in [false, true]) {
      testWidgets(
        'viewport resizing has no trailing layout motion $width loggedIn=$loggedIn',
        (tester) async {
          tester.view.physicalSize = Size(width, 900);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            _subject(
              sessionState: SessionState(
                isLoggedIn: loggedIn,
                userId: loggedIn ? 'student' : null,
              ),
              attendanceState: const AttendanceState(hasCheckedLecture: true),
            ),
          );
          await tester.pumpAndSettle();
          if (loggedIn) {
            final container = ProviderScope.containerOf(
              tester.element(find.byType(HomeScreen)),
            );
            (container.read(
              attendanceProvider.notifier,
            ) as _PreviewAttendanceController).show(
              AttendanceState(
                hasCheckedLecture: true,
                currentLecture: Lecture(
                  name: 'Resize lecture',
                  time: '10:00 - 12:00',
                  attendanceParams: {'lecture': '1'},
                ),
              ),
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 80));
          }
          for (final height in [600.0, 650.0, 700.0]) {
            tester.view.physicalSize = Size(width, height);
            await tester.pump(const Duration(milliseconds: 16));
          }
          for (final size in [
            Size(width, 420),
            Size(width, 300),
            Size(width, 800),
            Size(width - 80, 620),
            Size(width, 900),
          ]) {
            tester.view.physicalSize = size;
            await tester.pump();
            final workspace = find.byType(HomeServiceWorkspace);
            // Natural-size reports can need follow-up layouts; none should tween.
            for (var frame = 0; frame < 3; frame++) {
              await tester.pump(const Duration(milliseconds: 16));
              final origin = tester.getTopLeft(workspace);
              for (final service in HomeService.values) {
                final card = find.byKey(ValueKey(service));
                final target = tester.widget<AnimatedPositioned>(card);
                final actual = tester.getRect(card);
                expect(actual.top, closeTo(origin.dy + target.top!, 0.5));
                expect(actual.height, closeTo(target.height!, 0.5));
                expect(actual.width, closeTo(target.width!, 0.5));
              }
            }
            final probes = [
              find.byKey(const ValueKey(HomeService.attendance)),
              find.byKey(const ValueKey('home-page-header')),
              find.byKey(const ValueKey('home-attendance-body')),
              if (loggedIn) find.text('Resize lecture'),
              if (loggedIn)
                find
                    .ancestor(
                      of: find.text('출결 번호 입력'),
                      matching: find.byType(JumpRippleAttention),
                    )
                    .first,
            ];
            final positions = probes.map(tester.getRect).toList();
            for (final elapsed in [16, 80, 400, 400]) {
              await tester.pump(Duration(milliseconds: elapsed));
              for (var index = 0; index < probes.length; index++) {
                expect(
                  tester.getRect(probes[index]),
                  positions[index],
                  reason: 'size=$size step=$elapsed probe=$index',
                );
              }
            }
            expect(
              tester.widget<HomeServiceWorkspace>(workspace).animateLayout,
              isTrue,
            );
            expect(tester.takeException(), isNull);
          }
        },
      );
    }
  }

  for (final change in ['narrow', 'large-text', 'wider']) {
    testWidgets('held attendance remeasures visible content on $change', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        _subject(
          sessionState: const SessionState(isLoggedIn: true, userId: 'student'),
          attendanceState: AttendanceState(
            hasCheckedLecture: true,
            currentLecture: Lecture(
              name: 'A long lecture name that wraps differently on narrow mobile screens',
              time: '10:00 - 12:00',
              attendanceParams: {'lecture': '1'},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, '출결 번호 입력'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '1234');
      if (change == 'large-text') {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
      } else {
        tester.view.physicalSize = Size(change == 'narrow' ? 320 : 480, 844);
      }
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '1234',
      );
      final card = find.byKey(const ValueKey('home-service-attendance'));
      final heldHeight = tester.getSize(card).height;
      await tester.tap(find.bySemanticsLabel('닫기'));
      await tester.pumpAndSettle();
      expect(
        tester.getSize(card).height,
        closeTo(heldHeight, 0.5),
        reason: 'The same content must fit the new viewport before closing',
      );
      expect(tester.takeException(), isNull);
    });
  }

  for (final existing in [false, true]) {
    for (final size in [const Size(390, 844), const Size(320, 620)]) {
      testWidgets('record creation preserves lecture spacing $existing $size', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final lecture = Lecture(
          name: 'Stable lecture',
          time: '10:00',
          attendanceParams: {'lecture': '1'},
        );
        final ready = AttendanceState(
          hasCheckedLecture: true,
          currentLecture: lecture,
        );
        await tester.pumpWidget(
          _subject(
            sessionState: const SessionState(
              isLoggedIn: true,
              userId: 'student',
            ),
            attendanceState: ready,
            textScale: size.width == 320 ? 2 : 1,
          ),
        );
        await tester.pumpAndSettle();
        final container = ProviderScope.containerOf(
          tester.element(find.byType(HomeScreen)),
        );
        Future<void> save(String id) async {
          await container
              .read(attendanceHistoryRepositoryProvider)
              .save(
                'student',
                AttendanceRequestRecord(
                  id: id,
                  lectureName: lecture.name,
                  requestedAt: DateTime.utc(2026, 10, 19),
                  authCode: '1234',
                  hasServerResponse: false,
                ),
              );
          container.invalidate(attendanceHistoryProvider('student'));
          await container.read(attendanceHistoryProvider('student').future);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 450));
        }

        if (existing) await save('previous');
        final attendance = container.read(
          attendanceProvider.notifier,
        ) as _PreviewAttendanceController;
        attendance.nextPreviewResult = const AttendanceSubmissionResult.notice(
          'Saved',
        );
        attendance.previewSubmissionGate = Completer<void>();
        final card = find.byKey(const ValueKey('home-service-attendance'));
        final information = find.byKey(
          const ValueKey('attendance-lecture-information'),
        );
        final action = find.widgetWithText(ElevatedButton, '출결 번호 입력');
        await tester.ensureVisible(action);
        await tester.pumpAndSettle();
        final beforeCard = tester.getRect(card);
        final beforeInformation = tester.getRect(information);
        final beforeAction = tester.getRect(action);
        void expectStable() {
          expect(tester.getRect(card), beforeCard);
          expect(tester.getRect(information), beforeInformation);
          expect(tester.getRect(action), beforeAction);
          expect(tester.takeException(), isNull);
        }

        expectStable();
        await tester.tap(action);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '1234');
        await tester.pump();
        await tester.ensureVisible(find.widgetWithText(ElevatedButton, '제출'));
        await tester.tap(find.widgetWithText(ElevatedButton, '제출'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));
        await save('current');
        expectStable();
        attendance.previewSubmissionGate!.complete();
        await tester.pumpAndSettle();
        expectStable();
        // A follow-up fetch finds the same lecture before the result is closed.
        attendance.show(ready);
        await tester.pumpAndSettle();
        expectStable();
        await tester.tap(find.widgetWithText(ElevatedButton, '확인'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('attendance-history-summary')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final size in [const Size(390, 844), const Size(1440, 900)]) {
    testWidgets(
      'motion backdrop stays stable through code entry and result $size',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.view.viewPadding = const FakeViewPadding(bottom: 24);
        tester.view.padding = const FakeViewPadding(bottom: 24);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetViewInsets);
        addTearDown(tester.view.resetViewPadding);
        addTearDown(tester.view.resetPadding);
        const output = String.fromEnvironment('MOTION_REVIEW_OUTPUT');
        if (output.isNotEmpty) {
          await tester.runAsync(loadAppFonts);
          await (FontLoader('MaterialIcons')
                ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
              .load();
        }
        final boundaryKey = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundaryKey,
            child: _subject(
              showDebugBanner: false,
              sessionState: const SessionState(
                isLoggedIn: true,
                userId: 'student',
              ),
              attendanceState: AttendanceState(
                hasCheckedLecture: true,
                currentLecture: Lecture(
                  name: 'Motion lecture',
                  time: '12:00',
                  attendanceParams: {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        Future<void> capture(String name) async {
          if (output.isEmpty) return;
          await tester.runAsync(() async {
            final boundary =
                boundaryKey.currentContext!.findRenderObject()
                    as RenderRepaintBoundary;
            final image = await boundary.toImage(pixelRatio: 1.5);
            try {
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final file = File(
                '$output/motion-${size.width.toInt()}-$name.png',
              );
              await file.parent.create(recursive: true);
              await file.writeAsBytes(bytes!.buffer.asUint8List());
            } finally {
              image.dispose();
            }
          });
        }

        final tracked = [
          for (final service in HomeService.values)
            find.byKey(ValueKey('home-service-${service.name}')),
          find.byKey(const ValueKey('home-page-header')),
        ];
        final before = [for (final finder in tracked) tester.getRect(finder)];
        void expectBackdrop() {
          for (var index = 0; index < tracked.length; index++) {
            final actual = tester.getRect(tracked[index]);
            expect(actual.left, closeTo(before[index].left, 0.5));
            expect(actual.top, closeTo(before[index].top, 0.5));
            expect(actual.width, closeTo(before[index].width, 0.5));
            expect(actual.height, closeTo(before[index].height, 0.5));
          }
        }

        final container = ProviderScope.containerOf(
          tester.element(find.byType(HomeScreen)),
        );
        final attendance = container.read(
          attendanceProvider.notifier,
        ) as _PreviewAttendanceController;
        attendance.nextPreviewResult = const AttendanceSubmissionResult.notice(
          'Motion complete',
        );
        attendance.previewSubmissionGate = Completer<void>();
        await capture('before');
        await tester.tap(find.widgetWithText(ElevatedButton, '출결 번호 입력'));
        await tester.pumpAndSettle();
        for (final inset in [40.0, 100.0, 180.0, 320.0]) {
          tester.view.padding = FakeViewPadding.zero;
          tester.view.viewInsets = FakeViewPadding(bottom: inset);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 16));
          expectBackdrop();
        }
        await tester.pumpAndSettle();
        await capture('keyboard');
        final dialogSurface = find
            .descendant(
              of: find.byType(Dialog),
              matching: find.byType(Material),
            )
            .first;
        final dialogBefore = tester.getRect(dialogSurface);
        await tester.enterText(find.byType(TextField), '1234');
        await tester.pump();
        await tester.tap(find.widgetWithText(ElevatedButton, '제출'));
        await tester.pump();
        tester.view.viewInsets = const FakeViewPadding(bottom: 180);
        await tester.pump(const Duration(milliseconds: 48));
        expect(tester.getRect(dialogSurface), dialogBefore);
        expectBackdrop();
        await capture('exit-48');
        tester.view.viewInsets = FakeViewPadding.zero;
        tester.view.padding = const FakeViewPadding(bottom: 24);
        await tester.pump(const Duration(milliseconds: 48));
        expect(tester.getRect(dialogSurface), dialogBefore);
        expectBackdrop();
        await capture('exit-96');
        await tester.pump(const Duration(milliseconds: 160));
        expect(find.text('출결 처리 중'), findsOneWidget);
        await capture('processing');
        attendance.previewSubmissionGate!.complete();
        await tester.pumpAndSettle();
        expect(find.text('Motion complete'), findsOneWidget);
        expect(find.text('Motion lecture'), findsOneWidget);
        attendance.show(
          const AttendanceState(
            hasCheckedLecture: true,
            submissionResult: AttendanceSubmissionResult.notice(
              'Updated result',
            ),
          ),
        );
        for (var frame = 0; frame < 30; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
          expectBackdrop();
        }
        expect(find.text('Updated result'), findsNothing);
        expect(find.text('Motion lecture'), findsOneWidget);
        await capture('result');
        await tester.tap(find.text('확인'));
        await tester.pump();
        final heading = find.text('전자출결');
        var previousHeading = tester.getRect(heading);
        var previousCard = tester.getRect(tracked.first);
        for (var frame = 0; frame < 50; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
          final currentHeading = tester.getRect(heading);
          final currentCard = tester.getRect(tracked.first);
          expect(
            (currentHeading.top - previousHeading.top).abs(),
            lessThan(40),
          );
          expect(
            (currentCard.height - previousCard.height).abs(),
            lessThan(40),
          );
          previousHeading = currentHeading;
          previousCard = currentCard;
        }
        await tester.pumpAndSettle();
        expect(find.text('Updated result'), findsNothing);
        expect(find.text('Motion lecture'), findsNothing);
        expect(
          tester
              .widget<HomeServiceWorkspace>(find.byType(HomeServiceWorkspace))
              .holdLayout,
          isFalse,
        );
        final panel = tester.getRect(tracked.first);
        final action = tester.getRect(
          find.widgetWithText(ElevatedButton, '수업 새로고침'),
        );
        expect(panel.contains(action.topLeft), isTrue);
        expect(panel.contains(action.bottomRight), isTrue);
        await capture('after');
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final viewport in [
    (size: const Size(1200, 600), scale: 1.0),
    (size: const Size(1440, 600), scale: 1.0),
    (size: const Size(1440, 900), scale: 1.0),
  ]) {
    testWidgets('desktop splash fits every message $viewport', (tester) async {
      await tester.runAsync(loadAppFonts);
      tester.view.physicalSize = viewport.size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final semantics = tester.ensureSemantics();
      try {
        Rect? initialHeader;
        Rect? initialCard;
        for (final message in homeSplashMessages) {
          await tester.pumpWidget(
            _subject(
              splashMessages: [message],
              sessionState: const SessionState(),
              attendanceState: const AttendanceState(),
              textScale: viewport.scale,
              populated: true,
            ),
          );
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('home-splash-text')),
            findsOneWidget,
            reason: message,
          );
          expect(find.semantics.byLabel(message), findsOne, reason: message);
          final header = tester.getRect(
            find.byKey(const ValueKey('home-page-header')),
          );
          final card = tester.getRect(
            find.byKey(const ValueKey('home-service-attendance')),
          );
          initialHeader ??= header;
          initialCard ??= card;
          expect(header, initialHeader);
          expect(card, initialCard);
          final info = tester.getRect(find.byTooltip('앱 정보 및 문제 해결'));
          expect(info.center.dy, closeTo(header.center.dy, 0.01));
          expect(info.size, const Size(48, 48));
          expect(info.right, lessThanOrEqualTo(viewport.size.width - 28));
          if (viewport.scale < 1.35) {
            // The info button stays grouped with the name.
            expect(header.width, lessThan(400));
            expect(info.right, closeTo(header.right, 0.01));
          }
          expect(tester.takeException(), isNull);
        }
        await tester.tap(find.byTooltip('앱 정보 및 문제 해결'));
        await tester.pumpAndSettle();
        expect(find.byType(AppInfoDialog), findsOneWidget);
      } finally {
        semantics.dispose();
      }
    });
  }

  testWidgets('desktop splash and inline info follow resizing', (tester) async {
    await tester.runAsync(loadAppFonts);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const message = '문제점 대신 해결책을 찾으라.';
    for (final width in [1440.0, 960.0, 1200.0, 390.0, 1440.0]) {
      tester.view.physicalSize = Size(width, 900);
      await tester.pumpWidget(
        _subject(
          splashMessages: [message],
          sessionState: const SessionState(),
          attendanceState: const AttendanceState(),
        ),
      );
      await tester.pumpAndSettle();
      final info = find.byTooltip('앱 정보 및 문제 해결');
      expect(info.hitTestable(), findsOneWidget);
      expect(
        find.ancestor(
          of: info,
          matching: find.byKey(const ValueKey('home-page-header')),
        ),
        findsOneWidget,
      );
      if (width >= 1200) {
        expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('home-splash-text')))
              .data,
          message,
        );
      }
      expect(tester.takeException(), isNull);
    }
  });

  for (final viewport in [
    (size: const Size(390, 440), scale: 1.0),
    (size: const Size(390, 600), scale: 1.0),
    (size: const Size(390, 844), scale: 1.0),
    (size: const Size(1440, 900), scale: 2.0),
  ]) {
    testWidgets(
      'splash remains visible switching seat to attendance $viewport',
      (tester) async {
        await tester.runAsync(loadAppFonts);
        tester.view.physicalSize = viewport.size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          _subject(
            populated: true,
            textScale: viewport.scale,
            sessionState: const SessionState(),
            attendanceState: const AttendanceState(),
            splashMessages: const ['엘베 대기 보스전!'],
          ),
        );
        await tester.pumpAndSettle();
        for (final service in [
          HomeService.seat,
          HomeService.attendance,
          HomeService.seat,
          HomeService.attendance,
        ]) {
          await tester.ensureVisible(find.text(service.title));
          await tester.pumpAndSettle();
          await tester.tap(find.text(service.title));
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('home-splash-text')),
            findsOneWidget,
            reason: '$service at $viewport',
          );
          expect(tester.takeException(), isNull);
        }
      },
    );
  }

  for (final scale in [1.3, 2.0]) {
    testWidgets(
      'desktop splash remains visible over service content at scale $scale',
      (tester) async {
        await tester.runAsync(loadAppFonts);
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        const message = '엘베 대기 보스전!';
        final semantics = tester.ensureSemantics();
        try {
          for (final textScale in [1.0, scale, 1.0]) {
            await tester.pumpWidget(
              _subject(
                sessionState: const SessionState(),
                attendanceState: const AttendanceState(),
                splashMessages: const [message],
                textScale: textScale,
                populated: true,
              ),
            );
            await tester.pumpAndSettle();
            expect(find.semantics.byLabel(message), findsOne);
            expect(
              find.byTooltip('앱 정보 및 문제 해결').hitTestable(),
              findsOneWidget,
            );
            expect(tester.takeException(), isNull);
          }
        } finally {
          semantics.dispose();
        }
      },
    );
  }

  for (final theme in [ThemeMode.light, ThemeMode.dark]) {
    for (final viewport in [
      (size: const Size(320, 480), scale: 2.0),
      (size: const Size(390, 844), scale: 1.0),
      (size: const Size(960, 720), scale: 1.0),
    ]) {
      testWidgets('submission outcome stays primary in home $theme $viewport', (
        tester,
      ) async {
        tester.view.physicalSize = viewport.size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          _subject(
            themeMode: theme,
            textScale: viewport.scale,
            sessionState: const SessionState(
              isLoggedIn: true,
              userId: 'student',
            ),
            attendanceState: AttendanceState(
              currentLecture: Lecture(
                name: 'Previous course',
                time: '10:00',
                attendanceParams: const {},
              ),
              hasCheckedLecture: true,
              isLectureStale: true,
              error: '출결 서버 SSO 연동에 실패했어요.',
              submissionResult: const AttendanceSubmissionResult.notice(
                '출석 처리가 완료되었습니다.',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('출석 처리가 완료되었습니다.'), findsOneWidget);
        expect(find.text('Previous course'), findsNothing);
        expect(find.text('출결 서버 SSO 연동에 실패했어요.'), findsNothing);
        expect(find.text('이전 조회 정보'), findsNothing);
        expect(find.text('출결 번호 입력'), findsNothing);
        expect(
          find.byKey(const ValueKey('attendance-history-summary')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('attendance-history-button')),
          findsOneWidget,
        );
        final action = find.widgetWithText(ElevatedButton, '수업 다시 확인');
        await tester.ensureVisible(action);
        await tester.tap(action);
        await tester.pumpAndSettle();
        expect(find.text('출석 처리가 완료되었습니다.'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets(
    'seat refresh stays quiet automatically and shows manual progress',
    (tester) async {
      await tester.pumpWidget(_subject(populated: true));
      await tester.pumpAndSettle();
      await tester.tap(find.text('열람실'));
      await tester.pumpAndSettle();
      final controller = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
      ).read(seatControllerProvider.notifier) as _PreviewSeatController;
      final state = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
      ).read(seatControllerProvider);
      controller.show(
        state.copyWith(loadingLocations: {SeatLocation.tBuilding}),
      );
      await tester.pump();
      expect(find.text('T동 · 12:00 기준'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      final refresh = Completer<void>();
      controller.refreshCompleter = refresh;
      await tester.tap(find.widgetWithIcon(IconButton, Icons.refresh_rounded));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('T동 좌석을 확인하고 있어요.'), findsOneWidget);
      refresh.complete();
      await tester.pumpAndSettle();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('T동 · 12:00 기준'), findsOneWidget);
    },
  );

  testWidgets('seat initial fetch retains a visible loading indicator', (
    tester,
  ) async {
    await tester.pumpWidget(_subject());
    await tester.pumpAndSettle();
    await tester.tap(find.text('열람실'));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(HomeScreen)),
    );
    (container.read(seatControllerProvider.notifier) as _PreviewSeatController)
        .show(
          container
              .read(seatControllerProvider)
              .copyWith(loadingLocations: {SeatLocation.tBuilding}),
        );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('좌석 확인 중'), findsOneWidget);
    expect(find.text('T동 좌석을 확인하고 있어요.'), findsNothing);
    (container.read(seatControllerProvider.notifier) as _PreviewSeatController)
        .show(
          container.read(seatControllerProvider).copyWith(loadingLocations: {}),
        );
    await tester.pumpAndSettle();
  });

  for (final size in [const Size(390, 844), const Size(1440, 900)]) {
    testWidgets(
      'keyboard geometry follows successive insets without trailing motion $size',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetViewInsets);
        await tester.pumpWidget(_subject());
        await tester.pumpAndSettle();
        for (final inset in [40.0, 100.0, 180.0, 260.0, 180.0, 100.0, 0.0]) {
          tester.view.viewInsets = FakeViewPadding(bottom: inset);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 16));
          final workspace = find.byType(HomeServiceWorkspace);
          expect(
            tester.widget<HomeServiceWorkspace>(workspace).animateLayout,
            isFalse,
          );
          final origin = tester.getRect(workspace).topLeft;
          for (final service in HomeService.values) {
            final finder = find.byKey(ValueKey(service));
            final target = tester.widget<AnimatedPositioned>(finder);
            final actual = tester.getRect(finder);
            expect(
              actual.top,
              closeTo(origin.dy + target.top!, 0.5),
              reason: '$service inset $inset',
            );
            expect(actual.left, closeTo(origin.dx + target.left!, 0.5));
            expect(actual.width, closeTo(target.width!, 0.5));
          }
          final header = tester.widget<AnimatedPositioned>(
            find.byKey(const ValueKey('home-header-position')),
          );
          expect(
            tester.getRect(find.byKey(const ValueKey('home-page-header'))).top,
            closeTo(origin.dy + header.top!, 0.5),
          );
        }
        final before = tester.getRect(
          find.byKey(const ValueKey(HomeService.attendance)),
        );
        await tester.pumpAndSettle();
        expect(
          tester.getRect(find.byKey(const ValueKey(HomeService.attendance))),
          before,
        );
        expect(
          tester
              .widget<HomeServiceWorkspace>(find.byType(HomeServiceWorkspace))
              .animateLayout,
          isTrue,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final existingSession in [false, true]) {
    testWidgets(
      'logout removes session content and immediately shows login fields, existing=$existingSession',
      (tester) async {
        await tester.pumpWidget(
          _subject(
            sessionState: SessionState(
              isLoggedIn: existingSession,
              userId: existingSession ? 'student' : null,
            ),
            attendanceState: const AttendanceState(hasCheckedLecture: true),
          ),
        );
        await tester.pumpAndSettle();
        final controller = ProviderScope.containerOf(
          tester.element(find.byType(HomeScreen)),
        ).read(sessionControllerProvider.notifier) as _PreviewSessionController;
        if (!existingSession) {
          controller.show(
            const SessionState(isLoggedIn: true, userId: 'student'),
          );
          await tester.pumpAndSettle();
        }
        controller.show(const SessionState());
        await tester.pump();
        expect(find.text('로그아웃'), findsNothing);
        expect(find.byType(TextField), findsNWidgets(2));
        final incoming = find.byKey(const ValueKey('home-login-incoming'));
        expect(tester.widget<FadeTransition>(incoming).opacity.value, 1);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 180));
        expect(tester.widget<FadeTransition>(incoming).opacity.value, 1);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    for (final size in [const Size(390, 844), const Size(1440, 900)]) {
      testWidgets('service icon colors survive panel switches $mode $size', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          _subject(
            sessionState: const SessionState(),
            populated: true,
            themeMode: mode,
          ),
        );
        await tester.pumpAndSettle();
        final dark = mode == ThemeMode.dark;
        for (final (index, primary) in [
          HomeService.attendance,
          HomeService.seat,
          HomeService.menu,
          HomeService.attendance,
        ].indexed) {
          if (index > 0) {
            final panel = find.byKey(ValueKey('home-service-${primary.name}'));
            await tester.ensureVisible(panel);
            await tester.tap(panel);
            await tester.pumpAndSettle();
          }
          for (final service in HomeService.values) {
            final panel = find.byKey(ValueKey('home-service-${service.name}'));
            final icon = find
                .descendant(of: panel, matching: find.byIcon(service.icon))
                .first;
            final expectedIcon = switch (service) {
              HomeService.attendance =>
                dark
                    ? HongikPalette.dark.brandNavy
                    : HongikPalette.light.brandBlue,
              HomeService.seat =>
                dark
                    ? AppColor.darkSeatIcon
                    : HongikPalette.light.seatAvailable,
              HomeService.menu =>
                dark ? AppColor.darkMenuIcon : AppColor.wowAutumn,
            };
            expect(tester.widget<Icon>(icon).color, expectedIcon);
            if (service == primary || size.width >= 960) {
              final container = tester.widget<Container>(
                find.ancestor(of: icon, matching: find.byType(Container)).first,
              );
              final expectedBackground = switch (service) {
                HomeService.attendance =>
                  dark
                      ? AppColor.darkAccentContainer
                      : AppColor.hkAccentSurface,
                HomeService.seat =>
                  dark ? AppColor.darkSeatSurface : AppColor.hkSeatSurface,
                HomeService.menu =>
                  dark ? AppColor.darkMenuSurface : AppColor.hkMenuSurface,
              };
              expect(
                (container.decoration! as BoxDecoration).color,
                expectedBackground,
              );
            }
          }
          expect(tester.takeException(), isNull);
        }
      });
    }
  }

  testWidgets(
    'initial session resolution hides login fields and ignores disposed screens',
    (tester) async {
      final first = Completer<(String?, String?)>();
      await tester.pumpWidget(
        _subject(
          sessionState: const SessionState(),
          initialInput: first.future,
        ),
      );
      await tester.pump();
      final fields = find.byType(TextField);
      expect(fields, findsNothing);
      expect(find.text('저장된 로그인 정보를 확인하고 있어요'), findsOneWidget);
      expect(
        tester
            .getSize(find.byKey(const ValueKey('home-attendance-body')))
            .height,
        greaterThan(0),
      );
      first.complete(('SAVED-ID', 'saved-password'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(fields.first).controller!.text,
        'SAVED-ID',
      );
      await tester.enterText(fields.first, 'NEW-ID');
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(fields.first).controller!.text, 'NEW-ID');
      expect(
        tester.widget<TextField>(fields.last).controller!.text,
        'saved-password',
      );
      final second = Completer<(String?, String?)>();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        _subject(
          sessionState: const SessionState(),
          initialInput: second.future,
        ),
      );
      await tester.pump();
      await tester.pumpWidget(const SizedBox.shrink());
      second.complete(('LATE-ID', 'late-password'));
      await tester.pump();
      expect(tester.takeException(), isNull);
      final third = Completer<(String?, String?)>();
      await tester.pumpWidget(
        _subject(
          sessionState: const SessionState(),
          initialInput: third.future,
        ),
      );
      await tester.pump();
      expect(fields, findsNothing);
      third.complete(('SAVED-ID', 'saved-password'));
      await tester.pumpAndSettle();
      await tester.enterText(fields.first, 'TYPED-ID');
      await tester.enterText(fields.last, 'typed-password');
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(fields.first).controller!.text,
        'TYPED-ID',
      );
      expect(
        tester.widget<TextField>(fields.last).controller!.text,
        'typed-password',
      );
    },
  );

  testWidgets('높이가 충분한 모바일에서 T동 네 열람실을 스크롤 없이 보여준다', (tester) async {
    tester.view.physicalSize = const Size(390, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_subject(populated: true));
    await tester.pumpAndSettle();
    await tester.tap(find.text('열람실'));
    await tester.pumpAndSettle();
    final card = tester.getRect(
      find.byKey(const ValueKey('home-service-seat')),
    );
    final lastRoom = tester.getRect(find.text('4층 노트북열람실2'));
    expect(lastRoom.bottom, lessThanOrEqualTo(card.bottom));
    expect(tester.takeException(), isNull);
  });

  for (final scenario in [
    (size: const Size(1440, 900), scale: 1.0),
    (size: const Size(390, 844), scale: 1.0),
    (size: const Size(390, 600), scale: 1.0),
    (size: const Size(320, 620), scale: 2.0),
  ]) {
    for (final stage in ['login', 'empty', 'lecture', 'records']) {
      testWidgets('theme switching preserves home geometry $scenario $stage', (
        tester,
      ) async {
        tester.view.physicalSize = scenario.size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        // The debug build badge can cover the center of a small card.
        Future<void> tapCard(Finder card) =>
            tester.tapAt(tester.getTopLeft(card) + const Offset(24, 16));
        final baselines = <HomeService, Map<String, Rect>>{};
        double? headerScale;
        for (final mode in [ThemeMode.light, ThemeMode.dark, ThemeMode.light]) {
          await tester.pumpWidget(
            _subject(
              populated: true,
              textScale: scenario.scale,
              themeMode: mode,
              showDebugBanner: false,
              sessionState: stage == 'login'
                  ? const SessionState()
                  : const SessionState(isLoggedIn: true, userId: 'student'),
              attendanceState: AttendanceState(
                hasCheckedLecture: true,
                currentLecture: stage == 'lecture'
                    ? Lecture(
                        name: 'Parity',
                        time: '10:00–11:50',
                        attendanceParams: {},
                      )
                    : null,
              ),
            ),
          );
          await tester.pumpAndSettle();
          if (stage == 'records' && baselines.isEmpty) {
            final container = ProviderScope.containerOf(
              tester.element(find.byType(HomeScreen)),
            );
            await container
                .read(attendanceHistoryRepositoryProvider)
                .save(
                  'student',
                  AttendanceRequestRecord(
                    id: 'theme-parity',
                    lectureName: 'Parity',
                    requestedAt: DateTime.utc(2026, 10, 1, 1),
                    authCode: '0123',
                    hasServerResponse: true,
                    message: 'Recorded response',
                  ),
                );
            container.invalidate(attendanceHistoryProvider('student'));
            await tester.pumpAndSettle();
          }
          for (final service in [
            HomeService.attendance,
            HomeService.seat,
            HomeService.menu,
          ]) {
            final panel = find.byKey(ValueKey('home-service-${service.name}'));
            await tester.ensureVisible(panel);
            if (service != HomeService.attendance) {
              await tapCard(panel);
            }
            await tester.pumpAndSettle();
            final geometry = <String, Rect>{
              for (final item in HomeService.values)
                item.name: tester.getRect(
                  find.byKey(ValueKey('home-service-${item.name}')),
                ),
              'header': tester.getRect(
                find.byKey(const ValueKey('home-page-header')),
              ),
            };
            for (final type in [Text, TextField, ElevatedButton]) {
              final widgets = find.byType(type);
              for (var index = 0; index < widgets.evaluate().length; index++) {
                geometry['$type:$index'] = tester.getRect(widgets.at(index));
              }
            }
            if (baselines[service] case final expected?) {
              expect(geometry.keys, expected.keys);
              for (final entry in geometry.entries) {
                final rect = expected[entry.key]!;
                expect(
                  entry.value.left,
                  closeTo(rect.left, 0.01),
                  reason: '$mode $service ${entry.key} left',
                );
                expect(
                  entry.value.top,
                  closeTo(rect.top, 0.01),
                  reason: '$mode $service ${entry.key} top',
                );
                expect(
                  entry.value.width,
                  closeTo(rect.width, 0.01),
                  reason: '$mode $service ${entry.key} width',
                );
                expect(
                  entry.value.height,
                  closeTo(rect.height, 0.01),
                  reason: '$mode $service ${entry.key} height',
                );
              }
            } else {
              baselines[service] = geometry;
            }
            if (service == HomeService.attendance) {
              final scale = tester
                  .widget<HomeAnimatedHeader>(find.byType(HomeAnimatedHeader))
                  .metrics
                  .titleSize;
              headerScale ??= scale;
              expect(scale, headerScale);
            }
          }
          // Reverse the promotions so auxiliary cards also regain their slots.
          for (final service in [HomeService.seat, HomeService.attendance]) {
            final panel = find.byKey(ValueKey('home-service-${service.name}'));
            await tester.ensureVisible(panel);
            await tapCard(panel);
            await tester.pumpAndSettle();
          }
        }
      });
    }
  }

  for (final preview in [
    (
      name: 'light-home-wide',
      size: const Size(1440, 900),
      mode: ThemeMode.light,
      stage: 'empty',
    ),
    (
      name: 'light-home-mobile',
      size: const Size(390, 844),
      mode: ThemeMode.light,
      stage: 'empty',
    ),
    (
      name: 'dark-home-wide',
      size: const Size(1440, 900),
      mode: ThemeMode.dark,
      stage: 'empty',
    ),
    (
      name: 'dark-home-short',
      size: const Size(1440, 600),
      mode: ThemeMode.dark,
      stage: 'empty',
    ),
    (
      name: 'dark-home-mobile',
      size: const Size(390, 844),
      mode: ThemeMode.dark,
      stage: 'empty',
    ),
    (
      name: 'dark-login-wide',
      size: const Size(1440, 900),
      mode: ThemeMode.dark,
      stage: 'login',
    ),
    (
      name: 'dark-lecture-wide',
      size: const Size(1440, 900),
      mode: ThemeMode.dark,
      stage: 'lecture',
    ),
    (
      name: 'dark-lecture-mobile',
      size: const Size(390, 844),
      mode: ThemeMode.dark,
      stage: 'lecture',
    ),
    (
      name: 'light-login-wide',
      size: const Size(1440, 900),
      mode: ThemeMode.light,
      stage: 'login',
    ),
    (
      name: 'light-lecture-wide',
      size: const Size(1440, 900),
      mode: ThemeMode.light,
      stage: 'lecture',
    ),
    (
      name: 'light-lecture-mobile',
      size: const Size(390, 844),
      mode: ThemeMode.light,
      stage: 'lecture',
    ),
  ]) {
    testWidgets('home visual hierarchy ${preview.name}', (tester) async {
      tester.view.physicalSize = preview.size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const output = String.fromEnvironment('HOME_DESIGN_OUTPUT');
      final previousShadows = debugDisableShadows;
      if (output.isNotEmpty) {
        await loadAppFonts();
        final icons = FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
        await icons.load();
        final fallback = FontLoader('Ahem')
          ..addFont(rootBundle.load('assets/fonts/Pretendard-Regular.otf'));
        await fallback.load();
        debugDisableShadows = false;
        addTearDown(() => debugDisableShadows = previousShadows);
      }
      final boundaryKey = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundaryKey,
          child: _subject(
            populated: true,
            themeMode: preview.mode,
            splashMessages: const ['문제점 대신 해결책을 찾으라.'],
            campusTime: preview.name == 'dark-home-short'
                ? DateTime(2026, 10, 4, 12)
                : null,
            showDebugBanner: false,
            sessionState: preview.stage == 'login'
                ? const SessionState()
                : const SessionState(isLoggedIn: true, userId: 'student'),
            attendanceState: AttendanceState(
              hasCheckedLecture: true,
              currentLecture: preview.stage == 'lecture'
                  ? Lecture(
                      name: '인터랙션 디자인',
                      time: '목 10:00–11:50',
                      attendanceParams: {},
                    )
                  : null,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (output.isNotEmpty) {
        await tester.runAsync(
          () => precacheImage(
            const AssetImage('assets/images/icon_foreground.png'),
            tester.element(find.byType(HomeScreen)),
          ),
        );
        await tester.pumpAndSettle();
      }
      if (preview.stage == 'empty') {
        expect(
          find.byKey(const ValueKey('attendance-history-summary')),
          findsOneWidget,
        );
      }
      final action = find.widgetWithText(
        ElevatedButton,
        switch (preview.stage) {
          'login' => '통합 로그인',
          'lecture' => '출결 번호 입력',
          _ => '수업 새로고침',
        },
      );
      expect(tester.getRect(action).bottom, lessThan(preview.size.height));
      if (preview.name == 'dark-home-wide') {
        final status = tester.getRect(
          find.byKey(const ValueKey('attendance-status-message')),
        );
        expect(
          (status.center.dy - tester.getRect(action).center.dy).abs(),
          lessThan(64),
        );
      }
      expect(tester.takeException(), isNull);
      if (output.isEmpty) return;
      await tester.runAsync(() async {
        final boundary =
            boundaryKey.currentContext!.findRenderObject()
                as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 1.5);
        try {
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final file = File('$output/${preview.name}.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(bytes!.buffer.asUint8List());
        } finally {
          image.dispose();
        }
      });
      debugDisableShadows = previousShadows;
    });
  }

  for (final size in [
    const Size(1200, 800),
    const Size(1228, 714),
    const Size(1440, 900),
    const Size(800, 900),
  ]) {
    testWidgets('home page fits without scrolling $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      final previousVersion = AppInfo.version;
      AppInfo.version = '1.4.0';
      addTearDown(() => AppInfo.version = previousVersion);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        _subject(sessionState: const SessionState(), populated: true),
      );
      await tester.pumpAndSettle();
      final page = find
          .descendant(
            of: find.byKey(const ValueKey('home-page-scroll')),
            matching: find.byType(Scrollable),
          )
          .first;
      for (final service in ['전자출결', '열람실', '학식 메뉴']) {
        if (service != '전자출결') {
          await tester.tap(find.text(service).first);
          await tester.pumpAndSettle();
        }
        final position = tester.state<ScrollableState>(page).position;
        expect(position.maxScrollExtent, 0, reason: '$size $service');
        expect(position.pixels, 0, reason: '$size $service');
        for (final card in HomeService.values) {
          expect(
            tester
                .getRect(find.byKey(ValueKey('home-service-${card.name}')))
                .bottom,
            lessThanOrEqualTo(size.height - 12),
          );
        }
      }
      expect(tester.takeException(), isNull);
    });
  }

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    for (final size in [const Size(1440, 600), const Size(1200, 600)]) {
      testWidgets('attendance has one page scroll owner $mode $size', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final previousVersion = AppInfo.version;
        AppInfo.version = '1.4.0';
        addTearDown(() => AppInfo.version = previousVersion);
        await tester.pumpWidget(
          _subject(
            populated: true,
            themeMode: mode,
            campusTime: DateTime(2026, 10, 4, 12),
            sessionState: const SessionState(
              isLoggedIn: true,
              userId: 'student',
            ),
            attendanceState: const AttendanceState(hasCheckedLecture: true),
          ),
        );
        await tester.pumpAndSettle();
        final panel = find.byKey(const ValueKey('home-service-attendance'));
        final page = find
            .descendant(
              of: find.byKey(const ValueKey('home-page-scroll')),
              matching: find.byType(Scrollable),
            )
            .first;
        final position = tester.state<ScrollableState>(page).position;
        void expectFits() {
          expect(
            find.descendant(of: panel, matching: find.byType(Scrollable)),
            findsNothing,
          );
          expect(position.maxScrollExtent, 0);
          expectInside(tester, find.byType(ElevatedButton).first, panel);
        }

        expectFits();
        final container = ProviderScope.containerOf(
          tester.element(find.byType(HomeScreen)),
        );
        final repository = container.read(attendanceHistoryRepositoryProvider);
        for (var i = 0; i < 2; i++) {
          await repository.save(
            'student',
            AttendanceRequestRecord(
              id: 'scroll-owner-$i',
              lectureName: '수업 $i',
              requestedAt: DateTime.utc(2026, 10, 9, 1, i),
              authCode: '0123',
              hasServerResponse: true,
              message: '출석했어요.',
            ),
          );
        }
        container.invalidate(attendanceHistoryProvider('student'));
        await tester.pumpAndSettle();
        final expandedSize = Size(size.width, 714);
        tester.view.physicalSize = expandedSize;
        await tester.pumpAndSettle();
        expectFits();
        final controller = container.read(
          attendanceProvider.notifier,
        ) as _PreviewAttendanceController;
        controller.show(
          AttendanceState(
            hasCheckedLecture: true,
            error: List.filled(14, '출결 서버에 연결하지 못했어요.').join('\n'),
          ),
        );
        await tester.pumpAndSettle();
        expect(position.maxScrollExtent, greaterThan(0));
        expect(
          find.descendant(of: panel, matching: find.byType(Scrollable)),
          findsNothing,
        );
        final beforeWheel = position.pixels;
        await tester.sendEventToBinding(
          PointerScrollEvent(
            position: tester.getRect(panel).topLeft + const Offset(40, 120),
            scrollDelta: const Offset(0, 150),
          ),
        );
        await tester.pumpAndSettle();
        expect(position.pixels, greaterThan(beforeWheel));
        await tester.ensureVisible(
          find.byKey(const ValueKey('attendance-history-summary')),
        );
        await tester.pumpAndSettle();
        expect(
          tester
              .getRect(find.byKey(const ValueKey('attendance-history-summary')))
              .bottom,
          lessThanOrEqualTo(expandedSize.height),
        );
        controller.show(const AttendanceState(hasCheckedLecture: true));
        tester.view.physicalSize = const Size(1200, 420);
        await tester.pumpAndSettle();
        expect(position.maxScrollExtent, greaterThan(0));
        position.jumpTo(position.maxScrollExtent);
        tester.view.physicalSize = expandedSize;
        await tester.pumpAndSettle();
        expectFits();
        expect(position.pixels, 0);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('short windows scroll and stop scrolling when expanded', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 420);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_subject(sessionState: const SessionState()));
    await tester.pumpAndSettle();
    final page = find
        .descendant(
          of: find.byKey(const ValueKey('home-page-scroll')),
          matching: find.byType(Scrollable),
        )
        .first;
    final position = tester.state<ScrollableState>(page).position;
    expect(position.maxScrollExtent, 0);
    tester.view.physicalSize = const Size(1200, 300);
    await tester.pumpAndSettle();
    expect(position.maxScrollExtent, greaterThan(0));
    position.jumpTo(position.maxScrollExtent);
    await tester.pump();
    tester.view.physicalSize = const Size(1200, 800);
    await tester.pumpAndSettle();
    expect(position.maxScrollExtent, 0);
    expect(position.pixels, 0);
    expect(tester.takeException(), isNull);
  });

  for (final scenario in [
    (size: const Size(800, 600), scale: 1.0, keyboard: 0.0),
    (size: const Size(1200, 420), scale: 1.0, keyboard: 0.0),
    (size: const Size(1200, 600), scale: 2.0, keyboard: 240.0),
  ]) {
    testWidgets('attendance natural content remains reachable $scenario', (
      tester,
    ) async {
      tester.view.physicalSize = scenario.size;
      tester.view.devicePixelRatio = 1;
      tester.view.viewInsets = FakeViewPadding(bottom: scenario.keyboard);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      final lectureName = List.filled(4, '긴 수업명과 시간 정보를 모두 확인하는 수업').join(' ');
      await tester.pumpWidget(
        _subject(
          sessionState: const SessionState(isLoggedIn: true, userId: 'student'),
          attendanceState: AttendanceState(
            hasCheckedLecture: true,
            currentLecture: Lecture(
              name: lectureName,
              time: '월 10:00 - 11:50',
              attendanceParams: {},
            ),
          ),
          textScale: scenario.scale,
        ),
      );
      await tester.pumpAndSettle();
      final panel = find.byKey(const ValueKey('home-service-attendance'));
      expect(
        find.descendant(of: panel, matching: find.byType(Scrollable)),
        findsNothing,
      );
      final content = tester.getRect(
        find.byKey(const ValueKey('home-attendance-main-content')),
      );
      expect(
        content.bottom,
        lessThanOrEqualTo(tester.getRect(panel).bottom + 0.5),
      );
      expect(tester.getSize(find.text(lectureName)).height, greaterThan(40));
      final action = find.widgetWithText(ElevatedButton, '출결 번호 입력');
      await tester.ensureVisible(action);
      await tester.pumpAndSettle();
      expect(
        tester.getRect(action).bottom,
        lessThanOrEqualTo(scenario.size.height - scenario.keyboard),
      );
      expect(tester.takeException(), isNull);
    });
  }

  for (final scenario in [
    (size: const Size(390, 844), scale: 1.0, keyboard: 0.0),
    (size: const Size(1200, 800), scale: 1.0, keyboard: 0.0),
    (size: const Size(320, 620), scale: 2.0, keyboard: 240.0),
  ]) {
    testWidgets(
      'login feedback stays fixed on desktop and readable on mobile $scenario',
      (tester) async {
        tester.view.physicalSize = scenario.size;
        tester.view.devicePixelRatio = 1;
        tester.view.viewInsets = FakeViewPadding(bottom: scenario.keyboard);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetViewInsets);
        await tester.pumpWidget(
          _subject(
            sessionState: const SessionState(),
            textScale: scenario.scale,
          ),
        );
        await tester.pumpAndSettle();
        final action = find.widgetWithText(ElevatedButton, '통합 로그인');
        await tester.ensureVisible(action);
        await tester.pumpAndSettle();
        final fields = find.byType(TextField);
        final idBefore = tester.getRect(fields.first);
        final passwordBefore = tester.getRect(fields.last);
        final actionBefore = tester.getRect(action);
        final slot = find.byKey(const ValueKey('login-status-message'));
        final slotBefore = tester.getRect(slot);
        await tester.tap(action);
        await tester.pumpAndSettle();
        expect(find.text('학번과 비밀번호를 모두 입력해 주세요.'), findsOneWidget);
        if (scenario.size.width >= 600) {
          // The message takes its own line instead of a reserved one.
          expect(tester.getRect(fields.first).size, idBefore.size);
          expect(tester.getRect(fields.last).size, passwordBefore.size);
          expect(tester.getRect(action).size, actionBefore.size);
          expect(tester.getRect(action).left, actionBefore.left);
        } else {
          await tester.ensureVisible(action);
          await tester.pumpAndSettle();
          expect(
            tester.getRect(action).bottom,
            lessThanOrEqualTo(scenario.size.height - scenario.keyboard),
          );
        }

        final container = ProviderScope.containerOf(
          tester.element(find.byType(HomeScreen)),
        );
        final session = container.read(
          sessionControllerProvider.notifier,
        ) as _PreviewSessionController;
        session.show(const SessionState(loginStatus: LoginStatus.loggingIn));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        final longError = List.generate(
          12,
          (i) => '서버 응답 $i: 로그인을 확인하지 못했어요.',
        ).join('\n');
        session.show(
          SessionState(
            loginStatus: LoginStatus.failed,
            statusMessage: longError,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(longError), findsOneWidget);
        if (scenario.size.width < 600) {
          expect(tester.getSize(slot).height, greaterThan(slotBefore.height));
          expect(
            find.descendant(of: slot, matching: find.byType(Scrollable)),
            findsNothing,
          );
          final page = find
              .descendant(
                of: find.byKey(const ValueKey('home-page-scroll')),
                matching: find.byType(Scrollable),
              )
              .first;
          expect(
            tester.state<ScrollableState>(page).position.maxScrollExtent,
            scenario.keyboard > 0 ? greaterThan(0) : greaterThanOrEqualTo(0),
          );
          await tester.ensureVisible(action);
          await tester.pumpAndSettle();
          expect(
            tester.getRect(action).bottom,
            lessThanOrEqualTo(scenario.size.height - scenario.keyboard),
          );
          expect(tester.takeException(), isNull);
          return;
        }
        // A long message is shown whole; the card grows instead of scrolling.
        expect(tester.getSize(slot).height, greaterThan(slotBefore.height));
        expect(
          find.descendant(of: slot, matching: find.byType(Scrollable)),
          findsNothing,
        );
        expect(
          tester.getRect(fields.first).top,
          greaterThan(tester.getRect(find.text(longError)).bottom),
        );
        expect(
          tester.getRect(action).height,
          closeTo(actionBefore.height, 0.001),
        );
        session.show(
          const SessionState(
            loginStatus: LoginStatus.failed,
            statusMessage: '입력 정보를 다시 확인해 주세요.',
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester.getRect(find.text('입력 정보를 다시 확인해 주세요.')).bottom,
          lessThan(tester.getRect(fields.first).top),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'mobile interaction errors stay inline and clear on lecture refresh',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final lecture = Lecture(
        name: '테스트 수업',
        time: '월 10:00',
        attendanceParams: {},
      );
      await tester.pumpWidget(
        _subject(
          sessionState: const SessionState(isLoggedIn: true, userId: 'student'),
          attendanceState: AttendanceState(
            hasCheckedLecture: true,
            currentLecture: lecture,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
      );
      final controller = container.read(
        attendanceProvider.notifier,
      ) as _PreviewAttendanceController;
      controller.failNextAttendance = true;
      await tester.tap(find.widgetWithText(ElevatedButton, '출결 번호 입력'));
      await tester.pumpAndSettle();
      expect(find.text('출결을 진행하지 못했어요'), findsOneWidget);
      expect(find.text('위치 확인에 실패했어요.'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.widgetWithText(ElevatedButton, '출결 다시 시도'), findsOneWidget);
      controller.show(
        AttendanceState(
          currentLecture: lecture,
          phase: AttendancePhase.fetchingLecture,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('출결을 진행하지 못했어요'), findsNothing);
      expect(find.text('위치 확인에 실패했어요.'), findsNothing);
      expect(find.text('이전 조회 정보'), findsOneWidget);
      expect(
        tester
            .widget<ElevatedButton>(find.byType(ElevatedButton).first)
            .onPressed,
        isNull,
      );
      expect(tester.takeException(), isNull);
    },
  );

  for (final size in [const Size(390, 844), const Size(1200, 800)]) {
    for (final scale in [1.0, 2.0]) {
      for (final reduced in [false, true]) {
        testWidgets(
          'attendance status moves within its home slot $size / $scale / $reduced',
          (tester) async {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            await tester.pumpWidget(
              MediaQuery(
                data: MediaQueryData(size: size, disableAnimations: reduced),
                child: _subject(
                  textScale: scale,
                  sessionState: const SessionState(
                    isLoggedIn: true,
                    userId: 'student',
                  ),
                  attendanceState: const AttendanceState(
                    hasCheckedLecture: true,
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();

            final slot = find.byKey(
              const ValueKey('attendance-status-message'),
            );
            final originalElement = tester.element(slot);
            final emptyTitle = find.text('출결 가능한 수업이 없어요');
            final emptyRect = tester.getRect(slot);
            final emptyTitleRect = tester.getRect(emptyTitle);
            expect(emptyTitleRect.center.dy, closeTo(emptyRect.center.dy, 0.5));
            final initialTop = emptyTitleRect.top - emptyRect.top;

            final container = ProviderScope.containerOf(
              tester.element(find.byType(HomeScreen)),
            );
            final controller = container.read(
              attendanceProvider.notifier,
            ) as _PreviewAttendanceController;
            const errorState = AttendanceState(
              hasCheckedLecture: true,
              error: '네트워크 연결을 확인해 주세요.',
            );
            controller.show(errorState);
            await tester.pump();
            expect(slot, findsOneWidget);
            expect(tester.element(slot), same(originalElement));
            final title = find.text('수업을 불러오지 못했어요');
            double titleTop() =>
                tester.getTopLeft(title.last).dy - tester.getTopLeft(slot).dy;

            // The title keeps its place while the description opens below it.
            await tester.pump(const Duration(milliseconds: 110));
            expect(titleTop(), closeTo(initialTop, 0.5));
            await tester.pumpAndSettle();
            expect(titleTop(), closeTo(initialTop, 0.5));
            expect(find.text('네트워크 연결을 확인해 주세요.'), findsOneWidget);
            expect(
              tester.getRect(find.text('네트워크 연결을 확인해 주세요.')).top,
              greaterThanOrEqualTo(tester.getRect(title).bottom),
            );

            controller.show(const AttendanceState(hasCheckedLecture: true));
            await tester.pump();
            expect(tester.element(slot), same(originalElement));
            if (!reduced) {
              await tester.pump(const Duration(milliseconds: 80));
              expect(
                tester.getTopLeft(emptyTitle).dy - tester.getTopLeft(slot).dy,
                closeTo(initialTop, 0.5),
              );
              controller.show(errorState);
              await tester.pump();
              await tester.pump(const Duration(milliseconds: 50));
              expect(titleTop(), closeTo(initialTop, 0.5));
              await tester.pumpAndSettle();
              controller.show(const AttendanceState(hasCheckedLecture: true));
              await tester.pump();
            }
            await tester.pumpAndSettle();
            expect(tester.getRect(slot), emptyRect);
            expect(tester.takeException(), isNull);
          },
        );
      }
    }

    testWidgets('status actions stay stable while descriptions appear $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        _subject(
          sessionState: const SessionState(isLoggedIn: true, userId: 'student'),
          attendanceState: const AttendanceState(hasCheckedLecture: true),
        ),
      );
      await tester.pumpAndSettle();
      final slot = find.byKey(const ValueKey('attendance-status-message'));
      final before = tester.getRect(slot);
      final actionBefore = tester.getRect(find.byType(ElevatedButton).first);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
      );
      final controller = container.read(
        attendanceProvider.notifier,
      ) as _PreviewAttendanceController;
      final persistentSlot = find.byKey(
        const ValueKey('attendance-motion-status'),
      );
      final element = tester.element(persistentSlot);
      for (final state in [
        const AttendanceState(phase: AttendancePhase.fetchingLecture),
        const AttendanceState(
          hasCheckedLecture: true,
          error: '출결 서버에 연결하지 못했어요.',
        ),
        const AttendanceState(hasCheckedLecture: true),
      ]) {
        controller.show(state);
        await tester.pumpAndSettle();
        expect(tester.element(persistentSlot), same(element));
        expect(tester.getRect(slot).left, before.left);
        expect(
          tester.getRect(find.byType(ElevatedButton).first).size,
          actionBefore.size,
        );
        if (state.error == null) {
          expect(tester.getRect(slot), before);
          expect(
            tester.getRect(find.byType(ElevatedButton).first),
            actionBefore,
          );
        }
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'login status only takes room for a message and recovery hides the form $size',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(_subject(sessionState: const SessionState()));
        await tester.pumpAndSettle();
        final slot = find.byKey(const ValueKey('login-status-message'));
        final before = tester.getRect(slot);
        final fieldsBefore = tester.getRect(find.byType(TextField).first);
        final actionBefore = tester.getRect(find.byType(ElevatedButton).first);
        final container = ProviderScope.containerOf(
          tester.element(find.byType(HomeScreen)),
        );
        final session = container.read(
          sessionControllerProvider.notifier,
        ) as _PreviewSessionController;
        for (final state in [
          const SessionState(loginStatus: LoginStatus.loggingIn),
          const SessionState(
            loginStatus: LoginStatus.failed,
            statusMessage: '정보를 확인해 주세요.',
          ),
          const SessionState(),
        ]) {
          session.show(state);
          // Login can show a continuously animating progress indicator. Pump
          // real frames through measurement and the ensuing layout transition.
          for (var frame = 0; frame < 40; frame++) {
            await tester.pump(const Duration(milliseconds: 16));
          }
          if (state.loginStatus == LoginStatus.failed) {
            expect(tester.getSize(slot).height, greaterThan(before.height));
            continue;
          }
          expect(tester.getRect(slot), before);
          expect(tester.getRect(find.byType(TextField).first), fieldsBefore);
          expect(
            tester.getRect(find.byType(ElevatedButton).first),
            actionBefore,
          );
        }
        session.show(
          const SessionState(
            userId: 'student',
            loginStatus: LoginStatus.recoveringSession,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(TextField), findsNothing);
        expect(find.text('학교 연결을 복구하고 있어요'), findsOneWidget);
        expect(find.text('로그인 확인 중'), findsOneWidget);
        expect(
          tester
              .widget<ElevatedButton>(find.byType(ElevatedButton).first)
              .onPressed,
          isNull,
        );
        session.show(
          const SessionState(
            loginStatus: LoginStatus.failed,
            statusMessage: '복구 실패',
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(TextField), findsNWidgets(2));
        expect(find.text('복구 실패'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final width in [320.0, 1200.0]) {
    testWidgets(
      'session recovery leaves only the current attendance state ($width)',
      (tester) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          _subject(
            sessionState: const SessionState(
              isLoggedIn: true,
              userId: 'student',
              statusMessage: '세션이 만료됐지만 다시 로그인했어요.',
            ),
            attendanceState: const AttendanceState(hasCheckedLecture: true),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('세션이 만료됐지만 다시 로그인했어요.'), findsNothing);
        expect(find.text('출결 가능한 수업이 없어요'), findsOneWidget);
        expect(find.text('잠시 후 새로고침으로 다시 확인할 수 있어요.'), findsNothing);
        expect(find.widgetWithText(ElevatedButton, '수업 새로고침'), findsOneWidget);

        final container = ProviderScope.containerOf(
          tester.element(find.byType(HomeScreen)),
        );
        (container.read(
          attendanceProvider.notifier,
        ) as _PreviewAttendanceController).show(
          const AttendanceState(hasCheckedLecture: true, error: '조회 오류'),
        );
        await tester.pumpAndSettle();
        expect(find.text('수업을 불러오지 못했어요'), findsOneWidget);
        expect(find.text('출결 가능한 수업이 없어요'), findsNothing);
        expect(find.text('세션이 만료됐지만 다시 로그인했어요.'), findsNothing);

        (container.read(
          sessionControllerProvider.notifier,
        ) as _PreviewSessionController).show(
          const SessionState(
            loginStatus: LoginStatus.expired,
            statusMessage: '세션이 만료되어 로그아웃됐어요.',
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('다시 로그인이 필요해요'), findsOneWidget);
        expect(find.text('세션이 만료됐어요.'), findsOneWidget);
        expect(find.text('수업을 불러오지 못했어요'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'recent request history preserves the mobile attendance action position',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        _subject(
          sessionState: const SessionState(isLoggedIn: true, userId: 'student'),
          attendanceState: AttendanceState(
            hasCheckedLecture: true,
            currentLecture: Lecture(
              name: '검증된 수업',
              time: '10:00',
              attendanceParams: {'lecture': '1'},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final action = find.widgetWithText(ElevatedButton, '출결 번호 입력');
      final originalRect = tester.getRect(action);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
      );
      final historyButton = find.byKey(
        const ValueKey('attendance-history-button'),
      );
      expect(tester.getSize(historyButton).width, greaterThanOrEqualTo(32));
      expect(tester.getSize(historyButton).height, 32);
      expect(find.text('출결 내역'), findsOneWidget);
      expect(find.text('수업을 확인하고 출결 번호를 입력해요.'), findsNothing);
      await tester.tap(historyButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('요청 기록'));
      await tester.pumpAndSettle();
      expect(find.text('아직 출결 요청 기록이 없어요'), findsOneWidget);
      await dismissAttendanceRecords(tester);
      await tester.pumpAndSettle();
      expect(tester.getRect(action), originalRect);
      final repository = container.read(attendanceHistoryRepositoryProvider);
      await repository.save(
        'student',
        AttendanceRequestRecord(
          id: 'request',
          lectureName: '검증된 수업',
          requestedAt: DateTime.utc(2026, 10, 4, 1, 2, 3),
          authCode: '0123',
          hasServerResponse: true,
          message: '이미 출석했어요.',
        ),
      );
      await tester.tap(historyButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('요청 기록'));
      await tester.pumpAndSettle();
      expect(find.text('이미 출석했어요.'), findsAtLeastNWidgets(1));
      expect(find.text('출결 번호  0123'), findsOneWidget);
      await dismissAttendanceRecords(tester);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('attendance-history-summary')),
          matching: find.text('검증된 수업'),
        ),
        findsOneWidget,
      );
      expect(
        tester.getRect(action).top,
        greaterThanOrEqualTo(originalRect.top),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('narrow attendance history action is an accessible icon', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      _subject(
        sessionState: const SessionState(isLoggedIn: true, userId: 'student'),
        attendanceState: const AttendanceState(hasCheckedLecture: true),
      ),
    );
    await tester.pumpAndSettle();

    final button = find.byKey(const ValueKey('attendance-history-button'));
    expect(tester.widget<IconButton>(button).tooltip, '출결 내역');
    expect(
      find.descendant(of: button, matching: find.byIcon(Icons.history_rounded)),
      findsOneWidget,
    );
    expect(tester.getSize(button), const Size(32, 32));
    expect(tester.takeException(), isNull);
  });

  const demoOutput = String.fromEnvironment('ATTENDANCE_DEMO_OUTPUT');
  if (demoOutput.isNotEmpty) {
    for (final size in [const Size(390, 844), const Size(1440, 900)]) {
      testWidgets('render service content transition frames $size', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final boundaryKey = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundaryKey,
            child: _subject(
              populated: true,
              sessionState: const SessionState(
                isLoggedIn: true,
                userId: 'student',
              ),
              attendanceState: const AttendanceState(hasCheckedLecture: true),
              showDebugBanner: false,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.runAsync(
          () => precacheImage(
            const AssetImage('assets/images/icon_foreground.png'),
            tester.element(find.byType(HomeScreen)),
          ),
        );
        await tester.pumpAndSettle();
        Future<void> capture(String frame) => tester.runAsync(() async {
          final boundary =
              boundaryKey.currentContext!.findRenderObject()
                  as RenderRepaintBoundary;
          final image = await boundary.toImage();
          try {
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            final file = File(
              '$demoOutput/service-${size.width.toInt()}-$frame.png',
            );
            await file.parent.create(recursive: true);
            await file.writeAsBytes(bytes!.buffer.asUint8List());
          } finally {
            image.dispose();
          }
        });
        await capture('before');
        await tester.tap(find.text('열람실'));
        await tester.pump();
        var elapsed = 0;
        for (final milliseconds in [0, 80, 140, 220, 280, 400]) {
          await tester.pump(Duration(milliseconds: milliseconds - elapsed));
          elapsed = milliseconds;
          await capture('$milliseconds');
        }
        await tester.pumpAndSettle();
        await tester.tap(find.text(HomeService.attendance.title));
        await tester.pump();
        elapsed = 0;
        for (final milliseconds in [0, 80, 140, 220, 280, 400]) {
          await tester.pump(Duration(milliseconds: milliseconds - elapsed));
          elapsed = milliseconds;
          await capture('return-$milliseconds');
        }
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  }
  for (final scenario in [
    (height: 640.0, reduced: false),
    (height: 650.0, reduced: false),
    (height: 760.0, reduced: false),
    (height: 780.0, reduced: false),
    (height: 800.0, reduced: false),
    (height: 844.0, reduced: false),
    (height: 780.0, reduced: true),
  ]) {
    testWidgets('mobile header moves without oscillating $scenario', (
      tester,
    ) async {
      tester.view.physicalSize = Size(390, scenario.height);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(disableAnimations: scenario.reduced),
          child: _subject(
            sessionState: const SessionState(
              isLoggedIn: true,
              userId: 'student',
            ),
            attendanceState: const AttendanceState(hasCheckedLecture: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
      );
      final headerFinder = find.byKey(const ValueKey('home-page-header'));
      void expectMonotonic(List<double> values, String reason) {
        int? direction;
        for (var index = 1; index < values.length; index++) {
          final difference = values[index] - values[index - 1];
          if (difference.abs() <= 0.1) continue;
          final next = difference > 0 ? 1 : -1;
          direction ??= next;
          expect(next, direction, reason: '$reason frame $index');
        }
      }

      Future<void> verifyTransition(String phase, VoidCallback change) async {
        final positions = <double>[tester.getRect(headerFinder).top];
        final heights = <double>[tester.getRect(headerFinder).height];
        final targets = <double>[];
        final scales = <double>[];
        change();
        for (var frame = 0; frame < 55; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
          final header = tester.getRect(headerFinder);
          final position = tester.widget<AnimatedPositioned>(
            find.byKey(const ValueKey('home-header-position')),
          );
          positions.add(header.top);
          heights.add(header.height);
          targets.add(position.top!);
          scales.add(
            tester
                .widget<HomeAnimatedHeader>(find.byType(HomeAnimatedHeader))
                .metrics
                .titleSize,
          );
          final panel = find.byKey(const ValueKey('home-service-attendance'));
          final action = find.descendant(
            of: panel,
            matching: find.byType(ElevatedButton),
          );
          final attendanceIsPrimary =
              tester
                  .widget<AnimatedPositioned>(
                    find.byKey(const ValueKey(HomeService.attendance)),
                  )
                  .width! >
              tester
                  .widget<AnimatedPositioned>(
                    find.byKey(const ValueKey(HomeService.seat)),
                  )
                  .width!;
          if (attendanceIsPrimary && action.evaluate().isNotEmpty) {
            expect(
              tester.getRect(action.last).bottom,
              lessThanOrEqualTo(tester.getRect(panel).bottom + 0.5),
              reason:
                  '$phase action must remain inside the card at frame $frame',
            );
          }
        }
        expectMonotonic(positions, '$phase position');
        expectMonotonic(heights, '$phase size');
        expectMonotonic(targets, '$phase target position');
        expectMonotonic(scales, '$phase target scale');
        final primary = tester.widget<AnimatedPositioned>(
          find.byKey(const ValueKey(HomeService.attendance)),
        );
        if (primary.top! <
            tester
                .widget<AnimatedPositioned>(
                  find.byKey(const ValueKey(HomeService.seat)),
                )
                .top!) {
          expect(
            tester.getRect(headerFinder).bottom,
            lessThanOrEqualTo(
              tester
                  .getRect(
                    find.byKey(const ValueKey('home-service-attendance')),
                  )
                  .top,
            ),
          );
        }
        expect(tester.takeException(), isNull);
      }

      void showLecture(bool enabled) {
        container.read(attendanceProvider.notifier).state = AttendanceState(
          hasCheckedLecture: true,
          currentLecture: enabled
              ? Lecture(
                  name: '기계학습기초',
                  time: '수 13:00 - 14:50',
                  attendanceParams: {},
                )
              : null,
        );
      }

      await verifyTransition('lecture appears', () => showLecture(true));
      await verifyTransition('lecture disappears', () => showLecture(false));
      await tester.tap(find.text('열람실'));
      await verifyTransition('seat', () {});
      await tester.tap(find.text('전자출결'));
      await verifyTransition('attendance', () {});
      await verifyTransition('lecture returns', () => showLecture(true));
      await verifyTransition('logout', () {
        container.read(sessionControllerProvider.notifier).logout();
      });
      await verifyTransition('login', () {
        (container.read(sessionControllerProvider.notifier)
                as _PreviewSessionController)
            .show(const SessionState(isLoggedIn: true, userId: 'student'));
      });
      await verifyTransition('keyboard opens', () {
        tester.view.viewInsets = const FakeViewPadding(bottom: 240);
      });
      await verifyTransition('keyboard closes', () {
        tester.view.viewInsets = const FakeViewPadding();
      });
    });
  }
  testWidgets(
    'mobile spare height stays outside the cards and near the thumb',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      final previousVersion = AppInfo.version;
      AppInfo.version = '1.4.0';
      addTearDown(() => AppInfo.version = previousVersion);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      final boundaryKey = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundaryKey,
          child: _subject(
            sessionState: const SessionState(
              isLoggedIn: true,
              userId: 'student',
            ),
            attendanceState: const AttendanceState(hasCheckedLecture: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final content = find.byKey(
        const ValueKey('home-attendance-main-content'),
      );
      final panel = find.byKey(const ValueKey('home-service-attendance'));
      final action = find.widgetWithText(ElevatedButton, '수업 새로고침');
      final studentCard = find.byKey(const ValueKey('student-card-button'));
      // Cards hug their content and stay together below the header.
      void expectCardGroup(Finder primary) {
        final header = tester.getRect(
          find.byKey(const ValueKey('home-page-header')),
        );
        final metrics = tester
            .widget<HomeAnimatedHeader>(find.byType(HomeAnimatedHeader))
            .metrics;
        final card = tester.getRect(primary);
        expect(card.top - header.bottom, closeTo(metrics.gapBelow, 0.5));
        expect(tester.getRect(studentCard).top - card.bottom, closeTo(10, 0.5));
      }

      expect(
        tester.getSize(panel).height,
        closeTo(tester.getSize(content).height, 0.5),
      );
      expectCardGroup(panel);
      await tester.tap(find.byTooltip('앱 정보 및 문제 해결'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
      await tester.tap(find.text('닫기'));
      await tester.pumpAndSettle();
      final natural = tester.getRect(panel);
      final actionBottomInset =
          tester.getRect(panel).bottom - tester.getRect(action).bottom;
      Future<void> capture(String name) async {
        if (demoOutput.isEmpty) return;
        await tester.runAsync(
          () => precacheImage(
            const AssetImage('assets/images/icon_foreground.png'),
            tester.element(find.byType(HomeScreen)),
          ),
        );
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          final boundary =
              boundaryKey.currentContext!.findRenderObject()
                  as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 2);
          try {
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            final file = File('$demoOutput/attendance-balanced-$name.png');
            await file.parent.create(recursive: true);
            await file.writeAsBytes(bytes!.buffer.asUint8List());
          } finally {
            image.dispose();
          }
        });
      }

      await capture('empty');
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
      );
      final repository = container.read(attendanceHistoryRepositoryProvider);
      for (var index = 0; index < 2; index++) {
        await repository.save(
          'student',
          AttendanceRequestRecord(
            id: 'spacing-$index',
            lectureName: index == 0 ? '데이터베이스' : '기계학습기초',
            requestedAt: DateTime.utc(2026, 10, 7, index + 1),
            authCode: '0123',
            hasServerResponse: true,
            message: '출석이 완료됐어요.',
          ),
        );
      }
      container.invalidate(attendanceHistoryProvider('student'));
      await tester.pumpAndSettle();
      await capture('records');
      expectCardGroup(panel);
      expect(tester.getSize(panel).height, greaterThan(natural.height));
      container.read(attendanceProvider.notifier).state = AttendanceState(
        hasCheckedLecture: true,
        currentLecture: Lecture(
          name: '기계학습기초',
          time: '수 13:00 - 14:50',
          attendanceParams: {},
        ),
      );
      await tester.pumpAndSettle();
      await capture('lecture');
      final information = tester.getRect(
        find.byKey(const ValueKey('attendance-lecture-information')),
      );
      final status = tester.getRect(
        find.byKey(const ValueKey('attendance-status-message')),
      );
      final summary = tester.getRect(
        find.byKey(const ValueKey('attendance-history-summary')),
      );
      expect(status.bottom, lessThanOrEqualTo(information.top));
      expect(information.bottom, lessThanOrEqualTo(summary.top));
      expect(
        tester.getRect(find.widgetWithText(ElevatedButton, '출결 번호 입력')).top -
            summary.bottom,
        closeTo(8, 0.5),
      );
      expectCardGroup(panel);
      final preferences = await SharedPreferences.getInstance();
      await preferences.remove('attendance_history_v1:STUDENT');
      container.invalidate(attendanceHistoryProvider('student'));
      container.read(attendanceProvider.notifier).state = const AttendanceState(
        hasCheckedLecture: true,
      );
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(390, 1200);
      await tester.pumpAndSettle();
      expect(tester.getSize(panel).height, closeTo(natural.height, 0.5));
      expectCardGroup(panel);
      expect(tester.getRect(panel).top, greaterThan(natural.top));
      expect(
        tester.getRect(panel).bottom - tester.getRect(action).bottom,
        closeTo(actionBottomInset, 0.5),
      );
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      for (final service in ['열람실', '학식 메뉴']) {
        await tester.tap(find.text(service));
        await tester.pumpAndSettle();
        expectCardGroup(
          find.byKey(
            ValueKey('home-service-${service == '열람실' ? 'seat' : 'menu'}'),
          ),
        );
        expect(
          tester.getRect(panel).top - tester.getRect(studentCard).bottom,
          closeTo(10, 0.5),
        );
      }
      await tester.tap(find.text('전자출결'));
      await tester.pumpAndSettle();
      expect(tester.getRect(panel).top, closeTo(natural.top, 0.5));
      expect(tester.getRect(panel).bottom, closeTo(natural.bottom, 0.5));
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.byKey(const ValueKey('home-page-header'))).top,
        inInclusiveRange(8, 60),
      );
      await tester.ensureVisible(action);
      await tester.pumpAndSettle();
      expect(tester.getRect(action).bottom, lessThanOrEqualTo(544));
      expect(tester.takeException(), isNull);
    },
  );
  for (final reducedMotion in [false, true]) {
    testWidgets(
      'records action stays at heading across states (reduced: $reducedMotion)',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(disableAnimations: reducedMotion),
            child: _subject(
              sessionState: const SessionState(
                isLoggedIn: true,
                userId: 'student',
              ),
              attendanceState: const AttendanceState(hasCheckedLecture: true),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final container = ProviderScope.containerOf(
          tester.element(find.byType(HomeScreen)),
        );
        await container
            .read(attendanceHistoryRepositoryProvider)
            .save(
              'student',
              AttendanceRequestRecord(
                id: 'request',
                lectureName: 'Hero 수업',
                requestedAt: DateTime.utc(2026, 10, 4, 1, 2, 3),
                authCode: '0123',
                hasServerResponse: true,
                message: '이미 출석했어요.',
              ),
            );
        container.invalidate(attendanceHistoryProvider('student'));
        await tester.pumpAndSettle();
        final button = find.byKey(const ValueKey('attendance-history-button'));
        final summary = find.byKey(
          const ValueKey('attendance-history-summary'),
        );
        final summaryAction = find.byKey(
          const ValueKey('attendance-history-summary-action'),
        );
        await tester.tap(summaryAction);
        await tester.pumpAndSettle();
        expect(find.text('출결 내역'), findsOneWidget);
        final selector = tester
            .widget<AppSegmentedSelector<AttendanceRecordsTab>>(
              find.byType(AppSegmentedSelector<AttendanceRecordsTab>),
            );
        expect(selector.selectedItem, AttendanceRecordsTab.requests);
        await dismissAttendanceRecords(tester);
        await tester.pumpAndSettle();
        expect(
          tester.getRect(summary).contains(tester.getRect(button).center),
          isFalse,
        );
        final controller = container.read(attendanceProvider.notifier);
        controller.state = AttendanceState(
          hasCheckedLecture: true,
          currentLecture: Lecture(
            name: 'Hero 수업',
            time: '10:00',
            attendanceParams: {},
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 16));
        expect(button, findsOneWidget);
        await tester.pumpAndSettle();
        expect(summary, findsOneWidget);
        expect(button, findsOneWidget);
        final after = tester.getRect(button);
        final heading = tester.getRect(find.text('전자출결'));
        expect(after.center.dy, closeTo(heading.center.dy, 12));
        await tester.tap(button);
        await tester.pumpAndSettle();
        await tester.tap(find.text('요청 기록'));
        await tester.pumpAndSettle();
        expect(find.text('이미 출석했어요.'), findsAtLeastNWidgets(1));
        await dismissAttendanceRecords(tester);
        await tester.pumpAndSettle();
        controller.state = const AttendanceState(hasCheckedLecture: true);
        await tester.pumpAndSettle();
        expect(
          tester.getRect(summary).contains(tester.getRect(button).center),
          isFalse,
        );
        // Service switches and logout must keep a single records action.
        await tester.tap(find.text('열람실'));
        await tester.pumpAndSettle();
        controller.state = AttendanceState(
          currentLecture: Lecture(
            name: 'Hero 수업',
            time: '10:00',
            attendanceParams: {},
          ),
        );
        await tester.pumpAndSettle();
        expect(button, findsNothing);
        await tester.tap(find.text('전자출결'));
        await tester.pumpAndSettle();
        expect(button, findsOneWidget);
        controller.state = const AttendanceState(hasCheckedLecture: true);
        await tester.pumpAndSettle();
        controller.state = AttendanceState(
          currentLecture: Lecture(
            name: 'Hero 수업',
            time: '10:00',
            attendanceParams: {},
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 40));
        controller.state = const AttendanceState(hasCheckedLecture: true);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 40));
        expect(button, findsOneWidget);
        container.read(sessionControllerProvider.notifier).state =
            const SessionState();
        await tester.pumpAndSettle();
        expect(button, findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets('a login problem hides the login hint above it', (tester) async {
    const hint = '로그인하면 수업 정보를 자동으로 확인해요.';
    for (final (status, shown) in [
      (LoginStatus.required, true),
      (LoginStatus.failed, false),
      (LoginStatus.expired, false),
      (LoginStatus.verificationFailed, false),
    ]) {
      await tester.pumpWidget(
        KeyedSubtree(
          key: ValueKey(status),
          child: _subject(sessionState: SessionState(loginStatus: status)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(hint), shown ? findsOneWidget : findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('recent request preview fits mobile at scale $scale', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final boundaryKey = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundaryKey,
          child: _subject(
            textScale: scale,
            sessionState: const SessionState(
              isLoggedIn: true,
              userId: 'student',
            ),
            attendanceState: const AttendanceState(hasCheckedLecture: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('최근 출결 요청'), findsOneWidget);
      expect(find.text('아직 보낸 출결 요청이 없어요.'), findsOneWidget);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
      );
      final repository = container.read(attendanceHistoryRepositoryProvider);
      for (var index = 0; index < 3; index++) {
        await repository.save(
          'student',
          AttendanceRequestRecord(
            id: 'preview-$index',
            lectureName: '검증 수업 $index',
            requestedAt: DateTime.utc(2026, 10, 6, 1, index),
            authCode: '0123',
            hasServerResponse: index != 2,
            message: index == 2 ? '서버 응답을 확인하지 못했어요.' : '이미 출석했어요.',
          ),
        );
      }
      container.invalidate(attendanceHistoryProvider('student'));
      await tester.pumpAndSettle();
      expect(find.text('검증 수업 2'), findsOneWidget);
      expect(find.text('검증 수업 1'), findsOneWidget);
      expect(find.text('검증 수업 0'), findsNothing);
      expect(find.text('10월 6일 10:02'), findsOneWidget);
      expect(find.text('결과 미확인'), findsOneWidget);
      final summary = find.byKey(const ValueKey('attendance-history-summary'));
      final dashboard = find.text('STUDENT');
      final status = find.byKey(const ValueKey('attendance-status-message'));
      expect(
        tester.getRect(summary).top,
        greaterThan(tester.getRect(dashboard).bottom),
      );
      expect(
        tester.getRect(summary).top,
        greaterThan(tester.getRect(status).bottom),
      );
      final dividers = find.descendant(
        of: find.byKey(const ValueKey('home-attendance-main-content')),
        matching: find.byType(Divider),
      );
      expect(dividers, findsNWidgets(2));
      final action = find.widgetWithText(ElevatedButton, '수업 새로고침');
      await tester.ensureVisible(action);
      await tester.pumpAndSettle();
      expect(tester.getRect(action).bottom, lessThanOrEqualTo(844));
      if (demoOutput.isNotEmpty && scale == 1) {
        await tester.runAsync(() async {
          final boundary =
              boundaryKey.currentContext!.findRenderObject()
                  as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 2);
          try {
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            final file = File('$demoOutput/recent-request-mobile.png');
            await file.parent.create(recursive: true);
            await file.writeAsBytes(bytes!.buffer.asUint8List());
          } finally {
            image.dispose();
          }
        });
      }
      // Switching accounts must not retain the previous account's preview.
      container.read(sessionControllerProvider.notifier).state =
          const SessionState(isLoggedIn: true, userId: 'other');
      await tester.pumpAndSettle();
      expect(find.text('검증 수업 2'), findsNothing);
      expect(find.text('최근 출결 요청'), findsOneWidget);
      expect(find.text('아직 보낸 출결 요청이 없어요.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  if (demoOutput.isNotEmpty) {
    setUpAll(() async {
      await loadAppFonts();
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    });
    for (final scenario in [
      (
        name: 'login-id',
        size: const Size(390, 620),
        inset: 320.0,
        scale: 1.0,
        password: false,
      ),
      (
        name: 'login-password',
        size: const Size(390, 620),
        inset: 320.0,
        scale: 1.0,
        password: true,
      ),
      (
        name: 'login-large',
        size: const Size(320, 620),
        inset: 280.0,
        scale: 2.0,
        password: true,
      ),
    ]) {
      testWidgets('renders login keyboard review ${scenario.name}', (
        tester,
      ) async {
        tester.view.physicalSize = scenario.size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetViewInsets);
        final boundaryKey = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundaryKey,
            child: _subject(
              sessionState: const SessionState(),
              textScale: scenario.scale,
              showDebugBanner: false,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final id = find.byType(TextField).first;
        await tester.ensureVisible(id);
        await tester.pumpAndSettle();
        await tester.enterText(id, 'C211136');
        tester.view.viewInsets = FakeViewPadding(bottom: scenario.inset);
        await tester.pumpAndSettle();
        if (scenario.password) {
          await tester.testTextInput.receiveAction(TextInputAction.next);
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byType(TextField).last,
            'preview-password',
          );
          await tester.pumpAndSettle();
        }
        final focused = scenario.password ? find.byType(TextField).last : id;
        expect(tester.getRect(focused).top, greaterThanOrEqualTo(0));
        expect(
          tester.getRect(focused).bottom,
          lessThanOrEqualTo(scenario.size.height - scenario.inset),
        );
        expect(focused.hitTestable(), findsOneWidget);
        final boundary =
            boundaryKey.currentContext!.findRenderObject()
                as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 2);
          try {
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            final file = File('$demoOutput/${scenario.name}.png');
            await file.parent.create(recursive: true);
            await file.writeAsBytes(bytes!.buffer.asUint8List());
          } finally {
            image.dispose();
          }
        });
        expect(tester.takeException(), isNull);
      });
    }
    for (final scenario in [
      (
        name: 'fit-tall',
        size: const Size(390, 844),
        lecture: false,
        dark: false,
      ),
      (
        name: 'fit-short',
        size: const Size(390, 600),
        lecture: true,
        dark: false,
      ),
      (
        name: 'fit-tight',
        size: const Size(390, 440),
        lecture: false,
        dark: false,
      ),
      (name: 'fit-dark', size: const Size(390, 600), lecture: true, dark: true),
      (
        name: 'fit-desktop',
        size: const Size(1200, 900),
        lecture: true,
        dark: false,
      ),
    ]) {
      testWidgets('renders mobile fit review ${scenario.name}', (tester) async {
        tester.view.physicalSize = scenario.size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final boundaryKey = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundaryKey,
            child: _subject(
              populated: true,
              sessionState: const SessionState(
                isLoggedIn: true,
                userId: 'C211136',
              ),
              attendanceState: AttendanceState(
                hasCheckedLecture: true,
                currentLecture: scenario.lecture
                    ? Lecture(
                        name: '[101617] 기계학습기초',
                        time: '화 13:00 - 14:50',
                        attendanceParams: {},
                      )
                    : null,
              ),
              themeMode: scenario.dark ? ThemeMode.dark : ThemeMode.light,
              showDebugBanner: false,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.runAsync(
          () => precacheImage(
            const AssetImage('assets/images/icon_foreground.png'),
            tester.element(find.byType(HomeScreen)),
          ),
        );
        await tester.pump();
        final boundary =
            boundaryKey.currentContext!.findRenderObject()
                as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 2);
          try {
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            final file = File('$demoOutput/${scenario.name}.png');
            await file.parent.create(recursive: true);
            await file.writeAsBytes(bytes!.buffer.asUint8List());
          } finally {
            image.dispose();
          }
        });
        expect(tester.takeException(), isNull);
      });
    }
    for (final demo in [
      (name: 'mobile', size: const Size(390, 844), mode: ThemeMode.light),
      (name: 'desktop', size: const Size(1200, 900), mode: ThemeMode.light),
      (name: 'mobile-dark', size: const Size(390, 844), mode: ThemeMode.dark),
    ]) {
      testWidgets('renders attendance emphasis demo ${demo.name}', (
        tester,
      ) async {
        tester.view.physicalSize = demo.size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final boundaryKey = GlobalKey();
        Future<void> capture(String stage) async {
          final boundary =
              boundaryKey.currentContext!.findRenderObject()
                  as RenderRepaintBoundary;
          await tester.runAsync(() async {
            final image = await boundary.toImage(pixelRatio: 2);
            try {
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final file = File('$demoOutput/${demo.name}-$stage.png');
              await file.parent.create(recursive: true);
              await file.writeAsBytes(bytes!.buffer.asUint8List());
            } finally {
              image.dispose();
            }
          });
        }

        await tester.pumpWidget(
          RepaintBoundary(
            key: boundaryKey,
            child: _subject(
              sessionState: const SessionState(
                isLoggedIn: true,
                userId: '20241234',
              ),
              attendanceState: const AttendanceState(hasCheckedLecture: true),
              populated: true,
              themeMode: demo.mode,
              showDebugBanner: false,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.runAsync(
          () => precacheImage(
            const AssetImage('assets/images/icon_foreground.png'),
            tester.element(find.byType(HomeScreen)),
          ),
        );
        await tester.pump();
        final container = ProviderScope.containerOf(
          tester.element(find.byType(HomeScreen)),
        );
        final attendance = container.read(
          attendanceProvider.notifier,
        ) as _PreviewAttendanceController;
        await tester.tap(find.text('학식 메뉴'));
        await tester.pumpAndSettle();
        await capture('before');
        await tester.pump(const Duration(seconds: 5));
        expect(attendance.automaticRefreshCount, 1);
        attendance.show(
          AttendanceState(
            hasCheckedLecture: true,
            currentLecture: Lecture(
              name: '컴퓨터그래픽스',
              time: '10:00–11:50',
              attendanceParams: {'lecture': 'demo-1'},
            ),
          ),
        );
        await tester.pump();
        expect(find.text('출결 가능'), findsOneWidget);
        await capture('pulse-00');
        for (var frame = 1; frame <= 10; frame++) {
          await tester.pump(const Duration(milliseconds: 100));
          await capture('pulse-${frame.toString().padLeft(2, '0')}');
        }
        await tester.pumpAndSettle();
        await capture('after');
        await tester.pump(const Duration(seconds: 10));
        expect(attendance.automaticRefreshCount, 1);
        await tester.tap(find.text('전자출결'));
        await tester.pump();
        for (var frame = 0; frame < 8; frame++) {
          await tester.pump(const Duration(milliseconds: 50));
          await capture('promote-${frame.toString().padLeft(2, '0')}');
        }
        await tester.pumpAndSettle();
        expect(find.text('출결 번호 입력'), findsOneWidget);
        await capture('promoted');
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('finds and emphasizes a lecture while attendance is auxiliary', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      _subject(
        sessionState: const SessionState(isLoggedIn: true, userId: 'student'),
        attendanceState: const AttendanceState(hasCheckedLecture: true),
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(HomeScreen)),
    );
    final attendance = container.read(
      attendanceProvider.notifier,
    ) as _PreviewAttendanceController;
    await tester.tap(find.text('학식 메뉴'));
    await tester.pumpAndSettle();
    final panel = find.byKey(const ValueKey('home-service-attendance'));
    final originalRect = tester.getRect(panel);
    await tester.pump(const Duration(seconds: 5));
    expect(attendance.automaticRefreshCount, 1);
    attendance.show(
      AttendanceState(
        hasCheckedLecture: true,
        currentLecture: Lecture(
          name: 'Course',
          time: '10:00',
          attendanceParams: {'lecture': '1'},
        ),
      ),
    );
    await tester.pump();
    expect(find.text('출결 가능'), findsOneWidget);
    expect(
      find.descendant(of: panel, matching: find.textContaining('Course')),
      findsOneWidget,
    );
    final label = tester.getSemantics(
      find.bySemanticsLabel('전자출결, 출결 가능, Course, 10:00, 주 영역으로 이동'),
    );
    expect(label.getSemanticsData().flagsCollection.isLiveRegion, isTrue);
    final attentionFinder = find.ancestor(
      of: panel,
      matching: find.byType(JumpRippleAttention),
    );
    final baseColor = tester.widget<Material>(panel).color;
    expect(tester.widget<JumpRippleAttention>(attentionFinder).active, isTrue);
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.widget<Material>(panel).color, baseColor);
    await tester.pumpAndSettle();
    expect(tester.widget<Material>(panel).color, baseColor);
    expect(tester.getRect(panel), originalRect);
    await tester.pump(const Duration(seconds: 10));
    expect(attendance.automaticRefreshCount, 1);
    await tester.tap(find.text('전자출결'));
    await tester.pumpAndSettle();
    expect(find.text('출결 번호 입력'), findsOneWidget);
    expect(tester.widget<JumpRippleAttention>(attentionFinder).active, isFalse);
    // The primary card relies on its status text and button instead.
    expect(
      (tester.widget<Material>(panel).shape as RoundedRectangleBorder)
          .side
          .width,
      1,
    );
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  for (final size in [
    const Size(390, 844),
    const Size(320, 640),
    const Size(1440, 900),
  ]) {
    testWidgets(
      'service card motion stays continuous across rapid changes $size',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          _subject(
            sessionState: const SessionState(
              isLoggedIn: true,
              userId: 'student',
            ),
            attendanceState: AttendanceState(
              hasCheckedLecture: true,
              currentLecture: Lecture(
                name: 'Course',
                time: '10:00',
                attendanceParams: {'lecture': '1'},
              ),
            ),
            populated: true,
          ),
        );
        await tester.pumpAndSettle();
        final cards = [
          for (final name in ['attendance', 'seat', 'menu'])
            find.byKey(ValueKey('home-service-$name')),
        ];
        double movement(Rect before, Rect after) => [
          (before.left - after.left).abs(),
          (before.top - after.top).abs(),
          (before.right - after.right).abs(),
          (before.bottom - after.bottom).abs(),
        ].reduce((a, b) => a > b ? a : b);
        Future<void> switchService(String label, int frames) async {
          var previous = cards.map(tester.getRect).toList();
          await tester.tap(find.text(label));
          await tester.pump();
          for (var i = 0; i < cards.length; i++) {
            expect(
              movement(previous[i], tester.getRect(cards[i])),
              lessThan(0.5),
              reason: 'Card $i jumps at the start of $label',
            );
          }
          for (var frame = 0; frame < frames; frame++) {
            await tester.pump(const Duration(milliseconds: 16));
            final current = cards.map(tester.getRect).toList();
            for (var i = 0; i < cards.length; i++) {
              expect(
                movement(previous[i], current[i]),
                lessThan(100),
                reason: 'Card $i jumps in $label at frame $frame',
              );
            }
            previous = current;
          }
        }

        await switchService('학식 메뉴', 10);
        await switchService('전자출결', 40);
        await switchService('열람실', 40);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'manual version check updates the open dialog and retries failure',
    (tester) async {
      final previousVersion = AppInfo.version;
      AppInfo.version = '1.4.0';
      addTearDown(() => AppInfo.version = previousVersion);
      final first = Completer<UpdateCheckResult>();
      final second = Completer<UpdateCheckResult>();
      var requests = 0;
      await tester.pumpWidget(
        _subject(
          sessionState: const SessionState(),
          updateChecker: () => ++requests == 1 ? first.future : second.future,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('앱 정보 및 문제 해결'));
      await tester.pumpAndSettle();
      final version = find.byKey(const ValueKey('app-info-update'));
      await tester.ensureVisible(version);
      await tester.pumpAndSettle();
      await tester.tap(version);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(UpdateDialog), findsOneWidget);
      expect(find.text('업데이트 확인 중'), findsOneWidget);
      expect(requests, 1);
      first.complete(const UpdateCheckResult.failed());
      await tester.pumpAndSettle();
      expect(find.text('업데이트를 확인하지 못했어요'), findsOneWidget);
      expect(find.text('최신 버전이에요'), findsNothing);
      await tester.tap(find.text('다시 확인'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('업데이트 확인 중'), findsOneWidget);
      expect(requests, 2);
      second.complete(const UpdateCheckResult.upToDate());
      await tester.pumpAndSettle();
      expect(find.text('최신 버전이에요'), findsOneWidget);
      expect(find.text('다시 확인'), findsNothing);
      await tester.tap(find.text('닫기').last);
      await tester.pumpAndSettle();
      expect(find.byType(UpdateDialog), findsNothing);
      await tester.tap(version);
      await tester.pumpAndSettle();
      expect(find.text('최신 버전이에요'), findsOneWidget);
      expect(requests, 2);
      expect(tester.takeException(), isNull);
    },
  );

  for (final size in [const Size(390, 844), const Size(480, 998)]) {
    for (final hasUpdate in [false, true]) {
      testWidgets(
        '모바일 두 보조 행 아래에서 학생증 QR을 누르고 앱 정보에서 업데이트를 연다 $size $hasUpdate',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          final previousVersion = AppInfo.version;
          AppInfo.version = '1.4.0';
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
            AppInfo.version = previousVersion;
          });
          await tester.pumpWidget(
            _subject(
              sessionState: SessionState(
                isLoggedIn: true,
                userId: 'B123456',
                updateCheck: hasUpdate
                    ? const UpdateCheckResult.available(
                        UpdateInfo(
                          currentVersion: '1.4.0',
                          latestVersion: '1.4.1',
                          notice: '모바일 배치를 개선했어요.',
                          updateUrl: 'https://example.com/releases/1.4.1',
                        ),
                      )
                    : const UpdateCheckResult.upToDate(),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final panel = tester.getRect(
            find.byKey(const ValueKey('home-service-attendance')),
          );
          final seat = tester.getRect(
            find.byKey(const ValueKey('home-service-seat')),
          );
          final menu = tester.getRect(
            find.byKey(const ValueKey('home-service-menu')),
          );
          final qr = find.byKey(const ValueKey('student-card-button'));
          final qrRect = tester.getRect(qr);
          final header = tester.getRect(
            find.byTooltip(hasUpdate ? '앱 정보 · 새 버전이 있어요' : '앱 정보 및 문제 해결'),
          );
          expect(panel.top, greaterThanOrEqualTo(header.bottom + 16));
          // The pass outranks the previews, so it sits right under the card.
          expect(qrRect.top, closeTo(panel.bottom + 10, 0.001));
          expect(qrRect.height, closeTo(52, 0.001));
          expect(seat.top, closeTo(qrRect.bottom + 10, 0.001));
          expect(menu.top, seat.top);
          expect(seat.width, (panel.width - 12) / 2);
          expect(menu.width, seat.width);
          expect(menu.left, seat.right + 12);
          expect(qrRect.width, panel.width);
          expect(qr.hitTestable(), findsOneWidget);
          final debugTools = tester.getRect(
            find.byKey(const ValueKey('home-debug-tools')),
          );
          expect(debugTools.right, size.width - 16);
          expect(debugTools.bottom, size.height - 16);
          expect(
            find.ancestor(
              of: find.byKey(const ValueKey('home-debug-tools')),
              matching: find.byKey(const ValueKey('home-page-scroll')),
            ),
            findsNothing,
          );
          expect(
            tester
                .widget<Badge>(
                  find.byKey(const ValueKey('app-info-update-badge')),
                )
                .isLabelVisible,
            hasUpdate,
          );
          for (final service in ['attendance', 'seat', 'menu']) {
            expect(
              tester
                  .widget<Material>(
                    find.byKey(ValueKey('home-service-$service')),
                  )
                  .elevation,
              service == 'attendance' ? 1 : 0,
            );
          }
          await tester.tap(
            find.byTooltip(hasUpdate ? '앱 정보 · 새 버전이 있어요' : '앱 정보 및 문제 해결'),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('app-info-update')));
          await tester.pumpAndSettle();
          if (hasUpdate) {
            expect(find.text('새로운 버전이 있어요'), findsOneWidget);
            expect(find.text('모바일 배치를 개선했어요.'), findsOneWidget);
          } else {
            expect(find.byType(UpdateDialog), findsOneWidget);
            expect(find.text('최신 버전이에요'), findsOneWidget);
            expect(find.byType(SnackBar), findsNothing);
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('키보드가 화면을 줄여도 선택한 서비스가 유지된다', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(
      _subject(populated: true, sessionState: const SessionState()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('학식 메뉴'));
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 500);
    await tester.pumpAndSettle();
    expect(find.text('주간 식당 메뉴'), findsOneWidget);
    expect(find.text('통합 로그인'), findsNothing);
    await tester.ensureVisible(find.text('계절 과일'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  for (final scenario in [
    (size: const Size(390, 844), mode: ThemeMode.light, scale: 1.0),
    (size: const Size(390, 844), mode: ThemeMode.dark, scale: 1.0),
    (size: const Size(1440, 900), mode: ThemeMode.light, scale: 1.0),
    (size: const Size(320, 620), mode: ThemeMode.dark, scale: 2.0),
  ]) {
    testWidgets('늦게 도착한 업데이트를 앱 정보에서 열 수 있다 $scenario', (tester) async {
      tester.view.physicalSize = scenario.size;
      tester.view.devicePixelRatio = 1;
      final previousVersion = AppInfo.version;
      AppInfo.version = '1.3.1';
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        AppInfo.version = previousVersion;
      });

      await tester.pumpWidget(
        _subject(
          sessionState: const SessionState(),
          themeMode: scenario.mode,
          textScale: scenario.scale,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('앱 정보 및 문제 해결'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: find.byType(Dialog), matching: find.text('v1.3.1')),
        findsOneWidget,
      );
      expect(find.text('업데이트 안내'), findsNothing);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
      );
      final controller = container.read(
        sessionControllerProvider.notifier,
      ) as _PreviewSessionController;
      controller.show(
        const SessionState(
          updateCheck: UpdateCheckResult.available(
            UpdateInfo(
              currentVersion: '1.3.1',
              latestVersion: '1.4.0',
              notice: '홈 화면과 전자출결 사용성을 개선했어요.',
              updateUrl: 'https://example.com/releases/1.4.0',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('업데이트 안내'), findsNothing);
      final version = find.byKey(const ValueKey('app-info-update'));
      await tester.ensureVisible(version);
      await tester.pumpAndSettle();
      await tester.tap(version);
      await tester.pumpAndSettle();

      expect(find.byType(UpdateDialog), findsOneWidget);
      expect(find.text('새로운 버전이 있어요'), findsOneWidget);
      expect(find.text('홈 화면과 전자출결 사용성을 개선했어요.'), findsOneWidget);
      expect(find.text('업데이트하기'), findsOneWidget);
      await tester.tap(find.text('나중에'));
      await tester.pumpAndSettle();
      expect(find.byType(UpdateDialog), findsNothing);
      expect(find.byType(AppInfoDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('화면을 열어 둬도 식사와 날짜 변경을 반영한다', (tester) async {
    final date = DateTime(2026, 10, 1);
    final clock = NotifierProvider<_PreviewCampusClock, DateTime>(
      () => _PreviewCampusClock(
        DateTime(date.year, date.month, date.day, 13, 59),
      ),
    );
    await tester.pumpWidget(_subject(populated: true, campusClock: clock));
    await tester.pumpAndSettle();
    final panel = find.byKey(const ValueKey('home-service-menu'));
    final lunch = find.descendant(
      of: panel,
      matching: find.textContaining('돼지고기 두루치기'),
    );
    expect(lunch, findsOneWidget);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(HomeScreen)),
    );
    container
        .read(clock.notifier)
        .show(DateTime(date.year, date.month, date.day, 14));
    await tester.pumpAndSettle();
    expect(lunch, findsNothing);
    expect(
      find.descendant(of: panel, matching: find.textContaining('치킨 가라아게')),
      findsOneWidget,
    );
    final next = date.add(const Duration(days: 1));
    container.read(clock.notifier).show(next);
    await tester.pumpAndSettle();
    final controller = container.read(
      cafeteriaMenuControllerProvider.notifier,
    ) as _PreviewCafeteriaMenuController;
    expect(
      controller.requestedDates.last,
      MenuDateRange.initialSelectedDateFor(next),
    );
    expect(
      find.descendant(of: panel, matching: find.text('메뉴 조회 전')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  for (final size in [
    const Size(390, 844),
    const Size(320, 620),
    const Size(768, 1024),
    const Size(1440, 900),
  ]) {
    testWidgets('login cross-fades into the attendance panel $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final boundaryKey = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundaryKey,
          child: _subject(
            sessionState: const SessionState(),
            attendanceState: const AttendanceState(hasCheckedLecture: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> capture(String stage) async {
        if (demoOutput.isEmpty) return;
        await tester.runAsync(() async {
          final boundary =
              boundaryKey.currentContext!.findRenderObject()
                  as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 2);
          try {
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            final file = File(
              '$demoOutput/login-transition-${size.width.toInt()}-$stage.png',
            );
            await file.parent.create(recursive: true);
            await file.writeAsBytes(bytes!.buffer.asUint8List());
          } finally {
            image.dispose();
          }
        });
      }

      if (demoOutput.isNotEmpty) {
        await tester.runAsync(
          () => precacheImage(
            const AssetImage('assets/images/icon_foreground.png'),
            tester.element(find.byType(HomeScreen)),
          ),
        );
        await tester.pumpAndSettle();
        await capture('before');
      }
      final loginButton = tester.getRect(
        find.widgetWithText(ElevatedButton, '통합 로그인'),
      );
      final fields = tester.element(find.byType(TextField).first);
      final heading = find.text('전자출결').first;
      final headingElement = tester.element(heading);
      final headingBefore = tester.getTopLeft(heading);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
      );
      (container.read(sessionControllerProvider.notifier)
              as _PreviewSessionController)
          .show(const SessionState(isLoggedIn: true, userId: 'student'));
      await tester.pump();
      expect(tester.element(find.byType(TextField).first), same(fields));
      expect(tester.element(heading), same(headingElement));
      final moved = tester.getTopLeft(heading) - headingBefore;
      expect(moved.distance, lessThan(0.01));
      final incoming = find.byKey(const ValueKey('home-login-incoming'));
      expect(tester.widget<FadeTransition>(incoming).opacity.value, 0);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 110));
      expect(
        tester.widget<FadeTransition>(incoming).opacity.value,
        inExclusiveRange(0, 1),
      );
      await capture('middle');
      if (size.width >= 960) {
        final action = tester.getRect(
          find.widgetWithText(ElevatedButton, '수업 새로고침'),
        );
        expect(action.size, loginButton.size);
        expect(action.center.dx, loginButton.center.dx);
        expectInside(
          tester,
          find.widgetWithText(ElevatedButton, '수업 새로고침'),
          find.byKey(const ValueKey('home-service-attendance')),
        );
      }
      final opacityBeforeRefresh = tester
          .widget<FadeTransition>(incoming)
          .opacity
          .value;
      (container.read(attendanceProvider.notifier)
              as _PreviewAttendanceController)
          .show(const AttendanceState(phase: AttendancePhase.fetchingLecture));
      await tester.pump();
      expect(
        tester.widget<FadeTransition>(incoming).opacity.value,
        opacityBeforeRefresh,
      );
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(find.text('최근 출결 요청'), findsOneWidget);
      expect(find.text('로그아웃'), findsOneWidget);
      await capture('after');
      (container.read(attendanceProvider.notifier)
              as _PreviewAttendanceController)
          .show(const AttendanceState(hasCheckedLecture: true));
      await tester.pump();
      expect(tester.widget<FadeTransition>(incoming).opacity.value, 1);
      expect(find.byType(TextField), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('authentication geometry follows the moving card $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const output = String.fromEnvironment('ATTENDANCE_AUTH_MOTION_OUTPUT');
      if (output.isNotEmpty) {
        await tester.runAsync(loadAppFonts);
        await (FontLoader(
          'MaterialIcons',
        )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
      }
      final boundaryKey = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundaryKey,
          child: _subject(
            showDebugBanner: false,
            textScale: size.width == 320 ? 2 : null,
            sessionState: const SessionState(),
            attendanceState: const AttendanceState(hasCheckedLecture: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> capture(String stage) async {
        if (output.isEmpty) return;
        await tester.runAsync(() async {
          final boundary =
              boundaryKey.currentContext!.findRenderObject()
                  as RenderRepaintBoundary;
          final image = await boundary.toImage();
          try {
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            final file = File('$output/auth-${size.width.toInt()}-$stage.png');
            await file.parent.create(recursive: true);
            await file.writeAsBytes(bytes!.buffer.asUint8List());
          } finally {
            image.dispose();
          }
        });
      }

      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
      );
      final controller = container.read(
        sessionControllerProvider.notifier,
      ) as _PreviewSessionController;
      final heading = find.text('전자출결');
      final headingElement = tester.element(heading);
      final panel = find.byKey(const ValueKey('home-service-attendance'));
      await tester.enterText(find.byType(TextField).first, 'KEEP-ID');
      await tester.enterText(find.byType(TextField).last, 'KEEP-PASSWORD');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      for (final loggedIn in [true, false]) {
        final stage = loggedIn ? 'login' : 'logout';
        await capture('$stage-before');
        final beforeHeading = tester.getRect(heading);
        final beforePanel = tester.getRect(panel);
        controller.show(
          loggedIn
              ? const SessionState(isLoggedIn: true, userId: 'student')
              : const SessionState(),
        );
        await tester.pump();
        expect(tester.element(heading), same(headingElement));
        expect(tester.getRect(heading).top, closeTo(beforeHeading.top, 0.5));
        expect(tester.getRect(panel), beforePanel);
        if (!loggedIn) {
          expect(find.text('로그아웃'), findsNothing);
          expect(find.text('student'), findsNothing);
        }
        await capture('$stage-0');
        var elapsed = 0;
        final positions = <double>[beforeHeading.top];
        final heights = <double>[beforePanel.height];
        final appHeader = find.text('홍익인간').first;
        var previousHeader = tester.getRect(appHeader);
        for (final time in [80, 140, 220, 280, 400, 480]) {
          while (elapsed < time) {
            final step = (time - elapsed).clamp(1, 16);
            await tester.pump(Duration(milliseconds: step));
            elapsed += step;
            positions.add(tester.getRect(heading).top);
            heights.add(tester.getRect(panel).height);
            final currentHeader = tester.getRect(appHeader);
            expect(
              (currentHeader.top - previousHeader.top).abs(),
              lessThan(32),
              reason: '$stage header jumps at ${elapsed}ms',
            );
            previousHeader = currentHeader;
            final action = tester.getRect(
              find
                  .widgetWithText(
                    ElevatedButton,
                    loggedIn ? '수업 새로고침' : '통합 로그인',
                  )
                  .last,
            );
            final card = tester.getRect(panel);
            expect(action.top, greaterThanOrEqualTo(card.top));
            expect(
              action.bottom,
              lessThanOrEqualTo(card.bottom),
              reason: '$stage at ${elapsed}ms; action=$action card=$card',
            );
          }
          await capture('$stage-$time');
        }
        for (final values in [positions, heights]) {
          final direction = (values.last - values.first).sign;
          for (var i = 1; i < values.length; i++) {
            expect(
              (values[i] - values[i - 1]) * direction,
              // The phone card grows from its bottom edge, so the heading may
              // settle back by a pixel or two, a little more at double text.
              greaterThanOrEqualTo(size.width == 320 ? -3.0 : -1.5),
              reason: '$stage reverses its geometry at frame $i',
            );
          }
        }
        await tester.pumpAndSettle();
        expect(tester.element(heading), same(headingElement));
      }
      final fields = find.byType(TextField);
      expect(
        tester.widget<TextField>(fields.first).controller!.text,
        'KEEP-ID',
      );
      expect(tester.widget<TextField>(fields.last).controller!.text, isEmpty);
      final loginAction = find.widgetWithText(ElevatedButton, '통합 로그인');
      await tester.ensureVisible(loginAction);
      await tester.pumpAndSettle();
      expect(loginAction.hitTestable(), findsOneWidget);
      expect(tester.getRect(loginAction).top, greaterThanOrEqualTo(0));
      expect(
        tester.getRect(loginAction).bottom,
        lessThanOrEqualTo(size.height),
      );
      await capture('logout-scrolled');
      expect(tester.takeException(), isNull);
    });

    testWidgets('reduced motion skips the login fade $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: _subject(
            sessionState: const SessionState(),
            attendanceState: const AttendanceState(hasCheckedLecture: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
      );
      (container.read(sessionControllerProvider.notifier)
              as _PreviewSessionController)
          .show(const SessionState(isLoggedIn: true, userId: 'student'));
      await tester.pump();
      expect(find.byType(TextField), findsNothing);
      final incoming = find.byKey(const ValueKey('home-login-incoming'));
      expect(tester.widget<FadeTransition>(incoming).opacity.value, 1);
      expect(tester.takeException(), isNull);
    });
  }

  for (final size in [const Size(390, 844), const Size(1440, 900)]) {
    testWidgets('보조 요약은 상세 선택과 독립적으로 학식과 T동 노트북 좌석을 표시한다 $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final date = DateTime(2026, 10, 1);
      await tester.pumpWidget(
        _subject(
          populated: true,
          campusTime: DateTime(date.year, date.month, date.day, 12),
        ),
      );
      await tester.pumpAndSettle();
      final menu = find.byKey(const ValueKey('home-service-menu'));
      final seat = find.byKey(const ValueKey('home-service-seat'));
      final preview = find.descendant(
        of: menu,
        matching: find.textContaining('돼지고기 두루치기'),
      );
      expect(preview, findsOneWidget);
      final previewText = tester.widget<Text>(preview);
      expect(
        previewText.data ?? previewText.textSpan!.toPlainText(),
        contains('후식 요구르트'),
      );
      expect(
        find.descendant(of: seat, matching: find.text('85석 남음')),
        findsOneWidget,
      );
      expect(find.text('선택 날짜'), findsNothing);
      expect(find.text('조회 시각'), findsNothing);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
      );
      final menuController = container.read(
        cafeteriaMenuControllerProvider.notifier,
      );
      menuController.selectDate(
        MenuDateRange.initialSelectedDateFor(date).add(const Duration(days: 1)),
      );
      menuController.selectCafeteria('교직원 식당');
      container
          .read(seatControllerProvider.notifier)
          .selectLocation(SeatLocation.rBuilding);
      await tester.pumpAndSettle();
      expect(preview, findsOneWidget);
      expect(
        find.descendant(of: seat, matching: find.text('85석 남음')),
        findsOneWidget,
      );
      expect(
        tester.getRect(preview).bottom,
        lessThanOrEqualTo(tester.getRect(menu).bottom),
      );
      expect(tester.takeException(), isNull);
    });
  }

  for (final size in [const Size(390, 844), const Size(1440, 900)]) {
    testWidgets('Logout restores the login form without type errors $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        _subject(
          sessionState: const SessionState(isLoggedIn: true, userId: 'C211136'),
          attendanceState: const AttendanceState(hasCheckedLecture: true),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('출결 화면 테스트'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('debug-tools-toggle')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('debug-tools-sheet')), findsOneWidget);
      Navigator.of(
        tester.element(find.byKey(const ValueKey('debug-tools-sheet'))),
      ).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.text('로그아웃'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('logout-confirmation-dialog')),
        findsOneWidget,
      );
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('logout-confirmation-dialog')),
          matching: find.widgetWithText(OutlinedButton, '취소'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('로그아웃'), findsOneWidget);
      await tester.tap(find.text('로그아웃'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('logout-confirmation-dialog')),
          matching: find.widgetWithText(FilledButton, '로그아웃'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNWidgets(2));
      expect(find.widgetWithText(ElevatedButton, '통합 로그인'), findsOneWidget);
      expect(find.text('로그아웃'), findsNothing);
      expect(tester.takeException(), isNull);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
      );
      (container.read(sessionControllerProvider.notifier)
              as _PreviewSessionController)
          .show(const SessionState(isLoggedIn: true, userId: 'C211136'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('debug-tools-toggle')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('debug-tools-sheet')), findsOneWidget);
      Navigator.of(
        tester.element(find.byKey(const ValueKey('debug-tools-sheet'))),
      ).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.text('로그아웃'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('logout-confirmation-dialog')),
          matching: find.widgetWithText(FilledButton, '로그아웃'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'Desktop login feedback stays in the information area beside the action',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(_subject(sessionState: const SessionState()));
      await tester.pumpAndSettle();
      final button = find.widgetWithText(ElevatedButton, '통합 로그인');
      final before = tester.getRect(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      final error = find.text('학번과 비밀번호를 모두 입력해 주세요.');
      expect(error, findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      expect(tester.getRect(error).right, lessThan(before.left));
      expect(tester.getSize(button), before.size);
      expect(tester.getRect(button).left, before.left);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
      );
      final controller = container.read(
        sessionControllerProvider.notifier,
      ) as _PreviewSessionController;
      controller.show(
        const SessionState(
          loginStatus: LoginStatus.loggingIn,
          statusMessage: '로그인하고 있어요.',
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.getRect(find.byType(ElevatedButton).first), before);
      expect(
        tester
            .widget<ElevatedButton>(find.byType(ElevatedButton).first)
            .onPressed,
        isNull,
      );
      // A long failure stays readable without moving the desktop action.
      controller.show(const SessionState(isLoggedIn: true));
      await tester.pumpAndSettle();
      controller.show(
        SessionState(
          loginStatus: LoginStatus.failed,
          statusMessage: List.filled(16, '서버 연결을 확인하고 있어요.').join('\n'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      final information = find.byKey(const ValueKey('login-status-message'));
      expect(
        find.descendant(of: information, matching: find.byType(Scrollable)),
        findsNothing,
      );
      expect(tester.getSize(button), before.size);
      expect(
        tester.getRect(information).right,
        lessThan(tester.getRect(button).left),
      );
      controller.show(const SessionState());
      await tester.pumpAndSettle();
      expect(tester.getRect(button), before);
      expect(tester.takeException(), isNull);
    },
  );

  for (final scenario in [
    (size: const Size(390, 620), inset: 320.0, scale: 1.0),
    (size: const Size(390, 520), inset: 320.0, scale: 1.0),
    (size: const Size(320, 620), inset: 280.0, scale: 2.0),
    (size: const Size(620, 320), inset: 160.0, scale: 1.0),
    (size: const Size(1204, 634), inset: 359.0, scale: 1.0),
  ]) {
    testWidgets('login keyboard keeps the focused field visible $scenario', (
      tester,
    ) async {
      tester.view.physicalSize = scenario.size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpWidget(
        _subject(sessionState: const SessionState(), textScale: scenario.scale),
      );
      await tester.pumpAndSettle();
      final id = find.byType(TextField).first;
      final password = find.byType(TextField).last;
      await tester.ensureVisible(id);
      await tester.pumpAndSettle();
      await tester.tap(id);
      await tester.enterText(id, 'C211136');
      tester.view.viewInsets = FakeViewPadding(bottom: scenario.inset);
      await tester.pumpAndSettle();
      final availableHeight = scenario.size.height - scenario.inset;
      expect(tester.getRect(id).top, greaterThanOrEqualTo(0));
      expect(tester.getRect(id).bottom, lessThanOrEqualTo(availableHeight));
      final pair = tester.getRect(id).expandToInclude(tester.getRect(password));
      if (pair.height + 32 <= availableHeight) {
        expect(
          tester.getRect(password).bottom,
          lessThanOrEqualTo(availableHeight),
        );
      }
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(password).focusNode!.hasFocus, isTrue);
      expect(tester.getRect(password).top, greaterThanOrEqualTo(0));
      expect(
        tester.getRect(password).bottom,
        lessThanOrEqualTo(availableHeight),
      );
      await tester.enterText(password, 'keyboard-password');
      await tester.pumpAndSettle();
      final field = tester.widget<TextField>(password);
      field.controller!.selection = const TextSelection.collapsed(offset: 3);
      for (final inset in [scenario.inset - 40, 0.0, scenario.inset]) {
        tester.view.viewInsets = FakeViewPadding(bottom: inset);
        await tester.pumpAndSettle();
        expect(
          tester.widget<TextField>(password).focusNode,
          same(field.focusNode),
        );
        expect(field.focusNode!.hasFocus, isTrue);
        expect(field.controller!.selection.baseOffset, 3);
        expect(tester.getRect(password).top, greaterThanOrEqualTo(0));
        expect(
          tester.getRect(password).bottom,
          lessThanOrEqualTo(scenario.size.height - inset),
        );
      }
      final login = find.widgetWithText(ElevatedButton, '통합 로그인');
      await tester.ensureVisible(login);
      await tester.pumpAndSettle();
      expect(login.hitTestable(), findsOneWidget);
      expect(tester.getRect(login).bottom, lessThanOrEqualTo(availableHeight));
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(id).controller!.text, 'C211136');
      expect(
        tester.widget<TextField>(password).controller!.text,
        'keyboard-password',
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'keyboard code entry cancellation restores the mobile home layout',
    (tester) async {
      tester.view.physicalSize = const Size(390, 620);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpWidget(
        _subject(
          sessionState: const SessionState(isLoggedIn: true, userId: 'C211136'),
          attendanceState: AttendanceState(
            hasCheckedLecture: true,
            currentLecture: Lecture(
              name: '테스트 수업',
              time: '화 14:00',
              attendanceParams: {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final panel = find.byKey(const ValueKey('home-service-attendance'));
      final auxiliary = find.byKey(const ValueKey('home-service-seat'));
      final before = tester.getRect(panel);
      final auxiliaryBefore = tester.getRect(auxiliary);
      await tester.tap(find.widgetWithText(ElevatedButton, '출결 번호 입력'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 320);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '0705');
      await tester.pump();
      final submit = find.widgetWithText(ElevatedButton, '제출');
      expect(tester.getRect(submit).bottom, lessThanOrEqualTo(300));
      expect(submit.hitTestable(), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('닫기'));
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      expect(find.byType(AttendanceCodeForm), findsNothing);
      expect(tester.getRect(panel), before);
      expect(tester.getRect(auxiliary), auxiliaryBefore);
      final action = find.widgetWithText(ElevatedButton, '출결 번호 입력');
      expect(action.hitTestable(), findsOneWidget);
      expect(tester.widget<ElevatedButton>(action).onPressed, isNotNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Desktop code dialog preserves the underlying panel and action', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      _subject(
        sessionState: const SessionState(isLoggedIn: true, userId: 'C211136'),
        attendanceState: AttendanceState(
          hasCheckedLecture: true,
          currentLecture: Lecture(
            name: '테스트 수업',
            time: '월 10:00',
            attendanceParams: {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final panel = find.byKey(const ValueKey('home-service-attendance'));
    final button = find.descendant(
      of: panel,
      matching: find.byType(ElevatedButton),
    );
    final panelBefore = tester.getRect(panel);
    final buttonBefore = tester.getRect(button);
    final titleBefore = tester.getRect(find.text('전자출결'));
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.byType(AttendanceCodeForm), findsOneWidget);
    expect(tester.getRect(panel), panelBefore);
    expect(tester.getRect(button), buttonBefore);
    expect(tester.getRect(find.text('전자출결')), titleBefore);
    // The background keeps its pre-dialog content while the form owns input.
    expect(button.hitTestable(), findsNothing);
    await tester.tap(find.bySemanticsLabel('닫기'));
    await tester.pumpAndSettle();
    expect(find.byType(AttendanceCodeForm), findsNothing);
    expect(tester.getRect(panel), panelBefore);
    expect(tester.getRect(button), buttonBefore);
    expect(tester.widget<ElevatedButton>(button).onPressed, isNotNull);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(HomeScreen)),
    );
    final attendance = container.read(
      attendanceProvider.notifier,
    ) as _PreviewAttendanceController;
    attendance.failNextAttendance = true;
    await tester.tap(button);
    await tester.pumpAndSettle();
    final error = find.text('위치 확인에 실패했어요.');
    expect(error, findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    expect(tester.getRect(error).right, lessThan(buttonBefore.left));
    expect(tester.getRect(button).left, buttonBefore.left);
    expect(tester.getRect(button).right, buttonBefore.right);
    expect(find.text('출결을 진행하지 못했어요'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final size in [
    const Size(390, 844),
    const Size(1228, 714),
    const Size(1440, 900),
  ]) {
    testWidgets('로그인과 수업 상태 변경에도 카드 중심과 버튼 위치 유지 $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        _subject(
          sessionState: const SessionState(),
          attendanceState: const AttendanceState(),
        ),
      );
      await tester.pumpAndSettle();
      final panel = find.byKey(const ValueKey('home-service-attendance'));
      final before = tester.getRect(panel);
      final body = find.byKey(const ValueKey('home-attendance-body'));
      final bodyBefore = tester.getRect(body);
      final headerBefore = tester.getRect(find.text('홍익인간'));
      final seatBefore = tester.getRect(
        find.byKey(const ValueKey('home-service-seat')),
      );
      final menuBefore = tester.getRect(
        find.byKey(const ValueKey('home-service-menu')),
      );
      final loginButton = tester.getRect(
        find.widgetWithText(ElevatedButton, '통합 로그인'),
      );
      if (size.width >= 960) {
        expect(find.text('전자출결'), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp('현재 단계:')), findsNothing);
        expect(loginButton.size, const Size(184, 52));
        expect(loginButton.right, closeTo(bodyBefore.right, 0.5));
        expect(loginButton.center.dy, closeTo(bodyBefore.center.dy, 10));
        final fields = find.byType(TextField);
        expect(
          tester.getRect(fields.last).top,
          greaterThan(tester.getRect(fields.first).bottom),
        );
        expect(
          loginButton.left,
          greaterThan(tester.getRect(fields.last).right),
        );
      } else {
        expect(loginButton.left, bodyBefore.left);
        expect(
          loginButton.top,
          greaterThan(tester.getRect(find.byType(TextField).last).bottom),
        );
      }
      expect(
        loginButton.width,
        size.width < 480 ? bodyBefore.width : lessThan(bodyBefore.width),
      );
      final titleTop = tester
          .getRect(find.text(size.width >= 960 ? '전자출결' : '통합 로그인').first)
          .top;
      if (size.width >= 1000) expect(before.width, lessThanOrEqualTo(800));
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
      );
      (container.read(sessionControllerProvider.notifier)
              as _PreviewSessionController)
          .show(const SessionState(isLoggedIn: true, userId: 'test-student'));
      final attendance = container.read(
        attendanceProvider.notifier,
      ) as _PreviewAttendanceController;
      // Logging in drops the heading's description line once.
      double? loggedInBodyOffset;
      for (final state in [
        const AttendanceState(phase: AttendancePhase.fetchingLecture),
        const AttendanceState(hasCheckedLecture: true),
        const AttendanceState(hasCheckedLecture: true, error: '연결을 확인해 주세요.'),
        AttendanceState(
          hasCheckedLecture: true,
          currentLecture: Lecture(
            name: '테스트 수업',
            time: '월 10:00 - 11:50',
            attendanceParams: {},
          ),
        ),
        for (final phase in [
          AttendancePhase.enteringCode,
          AttendancePhase.locating,
          AttendancePhase.submitting,
        ])
          AttendanceState(
            phase: phase,
            hasCheckedLecture: true,
            currentLecture: Lecture(
              name: '테스트 수업',
              time: '월 10:00 - 11:50',
              attendanceParams: {},
            ),
          ),
      ]) {
        attendance.show(state);
        await tester.pumpAndSettle();
        if (size.width >= 960) {
          final action = tester.getRect(find.byType(ElevatedButton).first);
          expect(action.center.dx, closeTo(loginButton.center.dx, 0.5));
          expectInside(tester, find.byType(ElevatedButton).first, panel);
          expect(action.size, loginButton.size);
          expect(find.bySemanticsLabel(RegExp('현재 단계:')), findsNothing);
        }
        expect(tester.getRect(panel).left, before.left);
        if (size.width < 600) {
          expectInside(tester, find.byType(ElevatedButton).first, panel);
        } else {
          // Centered on the side column until the card is taller than it.
          final sideCenter = (seatBefore.top + menuBefore.bottom) / 2;
          final rect = tester.getRect(panel);
          if (rect.height <= menuBefore.bottom - seatBefore.top) {
            expect(rect.center.dy, closeTo(sideCenter, 0.5));
          } else {
            expect(rect.top, closeTo(seatBefore.top, 0.5));
          }
        }
        expect(tester.getRect(panel).width, before.width);
        expect(tester.getRect(body).left, bodyBefore.left);
        if (size.width >= 600) {
          final offset = tester.getRect(body).top - tester.getRect(panel).top;
          expect(offset, lessThan(bodyBefore.top - before.top));
          expect(offset, closeTo(loggedInBodyOffset ??= offset, 0.5));
        }
        expect(tester.getRect(body).width, bodyBefore.width);
        if (size.width >= 600) {
          expect(
            tester.getRect(find.text('홍익인간')).top,
            closeTo(headerBefore.top, 0.5),
          );
          expect(tester.getRect(find.text('홍익인간')).size, headerBefore.size);
        } else {
          expect(
            tester
                .getRect(find.byKey(const ValueKey('home-page-header')))
                .bottom,
            lessThan(tester.getRect(panel).top),
          );
        }
        final content = tester.getRect(
          find.byKey(const ValueKey('home-attendance-main-content')),
        );
        if (size.width >= 600) {
          expect(
            tester.getRect(panel).bottom - content.bottom,
            closeTo(0, 0.5),
          );
        } else {
          expect(
            content.top,
            greaterThanOrEqualTo(tester.getRect(panel).top - 0.01),
          );
          expect(content.bottom, closeTo(tester.getRect(panel).bottom, 0.5));
        }
        final seat = tester.getRect(
          find.byKey(const ValueKey('home-service-seat')),
        );
        final menu = tester.getRect(
          find.byKey(const ValueKey('home-service-menu')),
        );
        if (size.width >= 600) {
          expect(seat.top, closeTo(seatBefore.top, 0.5));
          expect(menu.top, closeTo(menuBefore.top, 0.5));
        } else {
          expect(seat.top, greaterThan(tester.getRect(panel).bottom));
          expect(menu.top, seat.top);
        }
        expect(seat.size, seatBefore.size);
        expect(menu.size, menuBefore.size);
        if (state.hasCheckedLecture &&
            state.currentLecture == null &&
            state.error == null) {
          if (size.width >= 600) {
            expect(
              tester.getRect(panel).height,
              greaterThanOrEqualTo(content.height),
            );
          }
          final refreshButton = tester.getRect(
            find.widgetWithText(ElevatedButton, '수업 새로고침'),
          );
          if (size.width >= 960) {
            expect(refreshButton.center.dx, loginButton.center.dx);
            expect(refreshButton.top, greaterThan(tester.getRect(body).top));
            expect(refreshButton.bottom, lessThan(tester.getRect(body).bottom));
          } else {
            expect(refreshButton.left, bodyBefore.left);
          }
          expect(
            refreshButton.width,
            size.width < 480 ? bodyBefore.width : lessThan(bodyBefore.width),
          );
        }
        if (size.width >= 600) {
          expect(
            tester.getRect(find.text('전자출결')).top - tester.getRect(panel).top,
            closeTo(titleTop - before.top, 0.5),
          );
        }
      }
      expect(tester.takeException(), isNull);
    });
  }

  for (final scenario in [
    (width: 320.0, height: 620.0, scale: 2.0),
    (width: 768.0, height: 360.0, scale: 1.0),
    (width: 1024.0, height: 768.0, scale: 2.0),
    (width: 1228.0, height: 714.0, scale: 1.0),
  ]) {
    testWidgets('긴 열람실·식단 결과 접근 ${scenario.width} 배율 ${scenario.scale}', (
      tester,
    ) async {
      tester.view.physicalSize = Size(scenario.width, scenario.height);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        _subject(populated: true, textScale: scenario.scale),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('열람실'));
      await tester.tap(find.text('열람실'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('4층 노트북열람실2'));
      await tester.pumpAndSettle();
      final lastRoom = tester.getRect(find.text('4층 노트북열람실2'));
      expect(lastRoom.bottom, lessThanOrEqualTo(scenario.height));
      expect(lastRoom.top, greaterThanOrEqualTo(0));
      if (scenario.width == 1228) {
        final first = tester.getRect(find.text('제1열람실'));
        final second = tester.getRect(find.text('제2열람실'));
        expect(second.left, greaterThan(first.right));
        expect(second.top, first.top);
      }
      await tester.ensureVisible(find.text('학식 메뉴'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('학식 메뉴'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('계절 과일'));
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.text('계절 과일')).bottom,
        lessThanOrEqualTo(scenario.height),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('모바일에서 로그인 입력과 서비스 선택을 전환 후에도 유지한다', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_subject(sessionState: const SessionState()));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'test-student');
    await tester.enterText(find.byType(TextField).last, 'test-password');

    await tester.ensureVisible(find.text('열람실'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('열람실'));
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.byKey(const ValueKey('home-service-seat'))).top,
      lessThan(
        tester
            .getRect(find.byKey(const ValueKey('home-service-attendance')))
            .top,
      ),
    );
    await tester.ensureVisible(find.text('R동'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('R동'));
    await tester.pump();

    await tester.ensureVisible(find.text('학식 메뉴'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('학식 메뉴'));
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.byKey(const ValueKey('home-service-menu'))).top,
      lessThan(
        tester
            .getRect(find.byKey(const ValueKey('home-service-attendance')))
            .top,
      ),
    );
    await tester.ensureVisible(find.text('교직원 식당'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('교직원 식당'));
    await tester.pump();

    final menuContainer = ProviderScope.containerOf(
      tester.element(find.byType(HomeScreen)),
    );
    final menuState = menuContainer.read(cafeteriaMenuControllerProvider);
    final otherDate = menuState.dates.firstWhere(
      (date) => !MenuDateRange.isSameDate(date, menuState.selectedDate),
    );
    await tester.ensureVisible(
      find.text(MenuDateRange.weekdayLabel(otherDate)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(MenuDateRange.weekdayLabel(otherDate)));
    await tester.pump();

    await tester.ensureVisible(find.text('전자출결'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('전자출결'));
    await tester.pumpAndSettle();
    final fields = tester
        .widgetList<TextField>(find.byType(TextField))
        .toList();
    expect(fields.first.controller!.text, 'test-student');
    expect(fields.last.controller!.text, 'test-password');

    final container = ProviderScope.containerOf(
      tester.element(find.byType(HomeScreen)),
    );
    expect(
      container.read(seatControllerProvider).selectedLocation,
      SeatLocation.rBuilding,
    );
    expect(
      container.read(cafeteriaMenuControllerProvider).selectedCafeteria?.name,
      isNull,
    );
    expect(
      container.read(cafeteriaMenuControllerProvider).selectedCafeteriaName,
      '교직원 식당',
    );
    expect(
      MenuDateRange.isSameDate(
        container.read(cafeteriaMenuControllerProvider).selectedDate,
        otherDate,
      ),
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('좁은 화면과 키보드가 열린 상태에서도 세 기능에 접근할 수 있다', (tester) async {
    tester.view.physicalSize = const Size(320, 620);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2)),
        child: _subject(sessionState: const SessionState()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsNWidgets(2));
    await tester.ensureVisible(find.text('학식 메뉴'));
    await tester.pumpAndSettle();
    expect(find.text('열람실'), findsOneWidget);
    expect(find.text('학식 메뉴'), findsOneWidget);
    await tester.tap(find.text('학식 메뉴'));
    await tester.pumpAndSettle();
    expect(find.text('주간 식당 메뉴'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('넓은 홈 화면에서 주 영역은 크고 보조 영역은 오른쪽에 쌓인다', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_subject(sessionState: const SessionState()));
    await tester.pumpAndSettle();

    final attendance = tester.getRect(
      find.byKey(const ValueKey('home-service-attendance')),
    );
    final seat = tester.getRect(
      find.byKey(const ValueKey('home-service-seat')),
    );
    final menu = tester.getRect(
      find.byKey(const ValueKey('home-service-menu')),
    );
    expect(attendance.width, greaterThan(seat.width * 2));
    expect(seat.left, greaterThan(attendance.right));
    expect(menu.top, greaterThan(seat.bottom));
    expect(find.text('등록된 메뉴가 없어요'), findsOneWidget);
    expect(find.text('로그인 정보 처리 안내'), findsOneWidget);
    expect(find.text('공용 기기에서는 주의'), findsNothing);
    expect(find.text('로그인 후 진행'), findsNothing);

    await tester.tap(find.text('열람실'));
    await tester.pumpAndSettle();
    expect(find.text('건물 선택'), findsNothing);
    expect(find.byType(SeatLocationSelector), findsOneWidget);
    expect(find.text('열람실별 좌석'), findsNothing);

    await tester.tap(find.text('학식 메뉴'));
    await tester.pumpAndSettle();
    final promotedMenu = tester.getRect(
      find.byKey(const ValueKey('home-service-menu')),
    );
    expect(promotedMenu.width, attendance.width);
    expect(promotedMenu.top, greaterThan(0));
    expect(promotedMenu.bottom, lessThan(800));
    expect(find.text('날짜와 식당'), findsNothing);
    expect(find.text('선택한 식당의 메뉴'), findsNothing);
    final compactMenu = tester.getRect(
      find.byKey(const ValueKey('menu-compact-state')),
    );
    expect(compactMenu.width, greaterThan(560));
    expect(
      tester.getRect(find.text('등록된 메뉴가 없어요')).top,
      greaterThan(
        tester.getRect(find.byType(CafeteriaMenuDateSelector)).bottom,
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('로그인 상태에서 320px·큰 글자·키보드에도 출결과 보조 영역을 사용할 수 있다', (tester) async {
    tester.view.physicalSize = const Size(320, 620);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 240);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2)),
        child: _subject(
          sessionState: const SessionState(isLoggedIn: true, userId: 'C211136'),
          attendanceState: const AttendanceState(hasCheckedLecture: true),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('출결 가능한 수업이 없어요'), findsOneWidget);
    expect(find.text('1 수업 확인'), findsNothing);
    expect(find.text('2 번호 입력'), findsNothing);
    await tester.ensureVisible(find.text('수업 새로고침'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('열람실'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('열람실'));
    await tester.pumpAndSettle();
    expect(find.text('열람실 좌석 현황'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('넓은 출결 화면에서 다음 동작을 오른쪽 중앙에 표시한다', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _subject(
        sessionState: const SessionState(isLoggedIn: true, userId: 'C211136'),
        attendanceState: const AttendanceState(hasCheckedLecture: true),
      ),
    );
    await tester.pump();
    expect(find.text('출결 가능한 수업이 없어요'), findsOneWidget);
    final action = tester.getRect(
      find.widgetWithText(ElevatedButton, '수업 새로고침'),
    );
    final body = tester.getRect(
      find.byKey(const ValueKey('home-attendance-body')),
    );
    expect(action.center.dx, closeTo(body.right - 92, 0.5));
    expectInside(
      tester,
      find.widgetWithText(ElevatedButton, '수업 새로고침'),
      find.byKey(const ValueKey('home-service-attendance')),
    );
    expect(
      action.left,
      greaterThan(tester.getRect(find.text('출결 가능한 수업이 없어요')).right),
    );
    await tester.tap(find.text('열람실'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('전자출결'));
    await tester.pumpAndSettle();
    expect(find.text('출결 가능한 수업이 없어요'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('첨부 화면 비율에서 홈 제목과 출결 동작이 첫 화면에 보인다', (tester) async {
    tester.view.physicalSize = const Size(1228, 714);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _subject(
        sessionState: const SessionState(isLoggedIn: true, userId: 'C211136'),
        attendanceState: const AttendanceState(hasCheckedLecture: true),
      ),
    );
    await tester.pump();
    expect(tester.getRect(find.text('홍익인간')).top, greaterThanOrEqualTo(0));
    expect(tester.getRect(find.text('수업 새로고침')).bottom, lessThan(714));
    final panel = tester.getRect(
      find.byKey(const ValueKey('home-service-attendance')),
    );
    expect(panel.bottom, lessThanOrEqualTo(714));
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact attendance has no hidden heading or control spacing', (
    tester,
  ) async {
    await tester.runAsync(loadAppFonts);
    await tester.pump();
    tester.view.physicalSize = const Size(330, 542);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final boundaryKey = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundaryKey,
        child: _subject(
          themeMode: ThemeMode.dark,
          showDebugBanner: false,
          sessionState: const SessionState(isLoggedIn: true, userId: 'C211136'),
          attendanceState: const AttendanceState(hasCheckedLecture: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final title = tester.getRect(find.text('전자출결'));
    expect(find.text('수업을 확인하고 출결 번호를 입력해요.'), findsNothing);
    expect(
      tester.getRect(find.widgetWithText(TextButton, '로그아웃')).top,
      greaterThanOrEqualTo(title.bottom),
    );
    for (final control in [
      find.byKey(const ValueKey('attendance-history-button')),
      find.widgetWithText(TextButton, '로그아웃'),
    ]) {
      expect(tester.getSize(control).height, 32);
    }
    for (final control in [find.widgetWithText(ElevatedButton, '수업 새로고침')]) {
      expect(tester.getSize(control).height, 52);
    }
    final panel = find.byKey(const ValueKey('home-service-attendance'));
    expect(
      tester.getRect(panel).bottom,
      lessThan(
        tester.getRect(find.byKey(const ValueKey('home-service-seat'))).top,
      ),
    );
    expect(
      find.descendant(of: panel, matching: find.byType(Scrollable)),
      findsNothing,
    );
    final page = find
        .descendant(
          of: find.byKey(const ValueKey('home-page-scroll')),
          matching: find.byType(Scrollable),
        )
        .first;
    expect(tester.state<ScrollableState>(page).position.maxScrollExtent, 0);
    await tester.tap(find.byKey(const ValueKey('attendance-history-button')));
    await tester.pumpAndSettle();
    expect(find.byType(AttendanceRecordsView), findsOneWidget);
    await dismissAttendanceRecords(tester);
    await tester.pumpAndSettle();
    if (demoOutput.isNotEmpty) {
      await tester.runAsync(
        () => precacheImage(
          const AssetImage('assets/images/icon_foreground.png'),
          tester.element(find.byType(HomeScreen)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final boundary =
            boundaryKey.currentContext!.findRenderObject()
                as RenderRepaintBoundary;
        final rendered = await boundary.toImage(pixelRatio: 2);
        try {
          final bytes = await rendered.toByteData(
            format: ui.ImageByteFormat.png,
          );
          final file = File('$demoOutput/compact-attendance.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(bytes!.buffer.asUint8List());
        } finally {
          rendered.dispose();
        }
      });
    }
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 390.0, 1200.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'attendance heading shares space without overlapping width $width scale $scale',
        (tester) async {
          tester.view.physicalSize = Size(width, 600);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            _subject(
              textScale: scale,
              sessionState: const SessionState(
                isLoggedIn: true,
                userId: 'student',
              ),
              attendanceState: const AttendanceState(hasCheckedLecture: true),
            ),
          );
          await tester.pumpAndSettle();
          final button = find.byKey(
            const ValueKey('attendance-history-button'),
          );
          final visibleAction = width < 360 || scale > 1
              ? find.descendant(
                  of: button,
                  matching: find.byIcon(Icons.history_rounded),
                )
              : find.descendant(of: button, matching: find.text('출결 내역'));
          expect(find.text('수업을 확인하고 출결 번호를 입력해요.'), findsNothing);
          expect(tester.getSize(button).height, 32);
          final logout = find.widgetWithText(TextButton, '로그아웃');
          expect(
            tester.getSize(logout).height,
            scale == 1 ? 32 : greaterThanOrEqualTo(32),
          );
          expect(
            tester.getRect(visibleAction).overlaps(tester.getRect(logout)),
            isFalse,
          );
          expect(
            tester.getRect(find.text('전자출결')).right,
            lessThanOrEqualTo(tester.getRect(button).left),
          );
          await tester.ensureVisible(button);
          await tester.tap(button);
          await tester.pumpAndSettle();
          expect(find.byType(AttendanceRecordsView), findsOneWidget);
          await dismissAttendanceRecords(tester);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  for (final size in [const Size(390, 844), const Size(1200, 900)]) {
    testWidgets(
      'attendance body discovery keeps its first painted position $size',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        const output = String.fromEnvironment('ATTENDANCE_MOTION_OUTPUT');
        if (output.isNotEmpty) {
          await tester.runAsync(loadAppFonts);
          await (FontLoader('MaterialIcons')
                ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
              .load();
        }
        final boundaryKey = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundaryKey,
            child: _subject(
              showDebugBanner: false,
              sessionState: const SessionState(
                isLoggedIn: true,
                userId: 'student',
              ),
              attendanceState: const AttendanceState(hasCheckedLecture: true),
            ),
          ),
        );
        await tester.pumpAndSettle();
        Future<void> capture(String name) async {
          if (output.isEmpty) return;
          await tester.runAsync(() async {
            final boundary =
                boundaryKey.currentContext!.findRenderObject()
                    as RenderRepaintBoundary;
            final image = await boundary.toImage();
            try {
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final file = File('$output/body-${size.width.toInt()}-$name.png');
              await file.parent.create(recursive: true);
              await file.writeAsBytes(bytes!.buffer.asUint8List());
            } finally {
              image.dispose();
            }
          });
        }

        final heading = find.text('전자출결');
        final beforeHeading = tester.getRect(heading);
        final status = find.byKey(const ValueKey('attendance-status-message'));
        final beforeStatus = tester.getRect(status);
        await capture('before');
        final container = ProviderScope.containerOf(
          tester.element(find.byType(HomeScreen)),
        );
        (container.read(
          attendanceProvider.notifier,
        ) as _PreviewAttendanceController).show(
          AttendanceState(
            hasCheckedLecture: true,
            currentLecture: Lecture(
              name: '모바일 앱 프로그래밍',
              time: '월 10:00 - 11:50',
              attendanceParams: {},
            ),
          ),
        );
        await tester.pump();
        expect(tester.getRect(heading).top, closeTo(beforeHeading.top, 0.5));
        expect(tester.getRect(status.last).top, closeTo(beforeStatus.top, 0.5));
        await capture('0');
        var elapsed = 0;
        for (final time in [80, 140, 220, 280, 400, 480]) {
          while (elapsed < time) {
            final step = (time - elapsed).clamp(1, 16);
            await tester.pump(Duration(milliseconds: step));
            elapsed += step;
          }
          await capture('$time');
        }
        await tester.pumpAndSettle();
        final panel = tester.getRect(
          find.byKey(const ValueKey('home-service-attendance')),
        );
        final action = tester.getRect(
          find.widgetWithText(ElevatedButton, '출결 번호 입력'),
        );
        expect(action.bottom, lessThanOrEqualTo(panel.bottom + 0.5));
        expect(action.top, greaterThanOrEqualTo(panel.top - 0.5));
        expect(find.text('아직 출결 요청 기록이 없어요'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('finding a lecture does not add balance space or scale text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      _subject(
        showDebugBanner: false,
        sessionState: const SessionState(isLoggedIn: true, userId: 'student'),
        attendanceState: const AttendanceState(hasCheckedLecture: true),
      ),
    );
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(HomeScreen)),
    );
    final attendance = container.read(
      attendanceProvider.notifier,
    ) as _PreviewAttendanceController;
    attendance.show(
      AttendanceState(
        hasCheckedLecture: true,
        currentLecture: Lecture(
          name: 'Mobile app programming',
          time: '10:00–11:50',
          attendanceParams: {},
        ),
      ),
    );
    await tester.pump();

    final title = find.text('Mobile app programming');
    expect(title, findsOneWidget);
    final titleHeight = tester.getRect(title).height;
    for (var frame = 0; frame < 25; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.getRect(title).height, closeTo(titleHeight, 0.1));
    }
    await tester.pumpAndSettle();
    expect(
      tester
          .getSize(find.byKey(const ValueKey('home-service-attendance')))
          .height,
      closeTo(
        tester
            .getSize(find.byKey(const ValueKey('home-attendance-main-content')))
            .height,
        0.5,
      ),
    );
    expect(tester.takeException(), isNull);
  });

  for (final stage in ['login', 'recovering', 'empty', 'lecture', 'records']) {
    testWidgets('mobile attendance compresses actual body gaps $stage', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        _subject(
          themeMode: ThemeMode.dark,
          sessionState: SessionState(
            isLoggedIn: !['login', 'recovering'].contains(stage),
            loginStatus: stage == 'recovering'
                ? LoginStatus.recoveringSession
                : LoginStatus.required,
            userId: 'student',
          ),
          attendanceState: AttendanceState(
            hasCheckedLecture: true,
            currentLecture: stage == 'lecture'
                ? Lecture(
                    name: '기계학습기초',
                    time: '화 13:00 - 14:50',
                    attendanceParams: {},
                  )
                : null,
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (stage == 'records') {
        final container = ProviderScope.containerOf(
          tester.element(find.byType(HomeScreen)),
        );
        for (var index = 0; index < 2; index++) {
          await container
              .read(attendanceHistoryRepositoryProvider)
              .save(
                'student',
                AttendanceRequestRecord(
                  id: 'density-$index',
                  lectureName: '기계학습기초',
                  requestedAt: DateTime.utc(2026, 10, 1, index),
                  authCode: '0123',
                  hasServerResponse: true,
                  message: 'Recorded response',
                ),
              );
        }
        container.invalidate(attendanceHistoryProvider('student'));
        await tester.pumpAndSettle();
      }
      final panel = find.byKey(const ValueKey('home-service-attendance'));
      final content = find.byKey(
        const ValueKey('home-attendance-main-content'),
      );
      HomeAttendanceDensity density() =>
          HomeAttendanceDensityScope.of(tester.element(content));
      expect(density(), HomeAttendanceDensity.regular);
      final regularHeight = tester.getSize(content).height;
      final summary = find.byKey(const ValueKey('home-service-seat'));
      final summaryHeight = tester.getSize(summary).height;
      final seen = <HomeAttendanceDensity>[];
      for (var height = 1000.0; height >= 250; height -= 10) {
        tester.view.physicalSize = Size(390, height);
        await tester.pumpAndSettle();
        final current = density();
        if (seen.isEmpty || seen.last != current) seen.add(current);
        // Previews give way before the main card does.
        if (current != HomeAttendanceDensity.regular) {
          expect(tester.getSize(summary).height, lessThan(summaryHeight));
        }
        final reduction = tester
            .widget<HomeServiceWorkspace>(find.byType(HomeServiceWorkspace))
            .attendanceHeightReduction!(current);
        expect(
          tester.getSize(content).height,
          closeTo(regularHeight - reduction, 0.5),
        );
        expect(
          tester.getSize(panel).height,
          closeTo(tester.getSize(content).height, 0.5),
        );
        expect(
          find.descendant(
            of: panel,
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Scrollable &&
                  axisDirectionToAxis(widget.axisDirection) == Axis.vertical,
            ),
          ),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      }
      expect(seen, HomeAttendanceDensity.values);
    });
  }

  testWidgets(
    'mobile attendance keeps auxiliary columns and only scrolls below its minimum height',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        _subject(
          sessionState: const SessionState(isLoggedIn: true, userId: 'student'),
          attendanceState: const AttendanceState(hasCheckedLecture: true),
        ),
      );
      await tester.pumpAndSettle();
      final panel = find.byKey(const ValueKey('home-service-attendance'));
      final action = find.widgetWithText(ElevatedButton, '수업 새로고침');
      final page = find
          .descendant(
            of: find.byKey(const ValueKey('home-page-scroll')),
            matching: find.byType(Scrollable),
          )
          .first;
      final originalHeight = tester.getSize(panel).height;

      for (final height in [844.0, 600.0, 480.0, 460.0, 240.0, 600.0]) {
        tester.view.physicalSize = Size(390, height);
        await tester.pumpAndSettle();
        final seat = tester.getRect(
          find.byKey(const ValueKey('home-service-seat')),
        );
        final menu = tester.getRect(
          find.byKey(const ValueKey('home-service-menu')),
        );
        final position = tester.state<ScrollableState>(page).position;
        expect(
          find.descendant(of: panel, matching: find.byType(Scrollable)),
          findsNothing,
        );
        if (height <= 240) {
          expect(position.maxScrollExtent, greaterThan(0));
          await tester.ensureVisible(action);
          await tester.pumpAndSettle();
        } else {
          expect(position.maxScrollExtent, 0, reason: 'height $height');
          expect(position.pixels, 0);
          expect(tester.getRect(action).bottom, lessThanOrEqualTo(height));
        }
        if (height <= 480) {
          expect(seat.top, menu.top);
          expect(seat.bottom, menu.bottom);
          expect(menu.left, greaterThan(seat.right));
        }
        if (height == 844) {
          expect(menu.top, seat.top);
        }
        if (height == 600) {
          expect(
            tester.getSize(panel).height,
            lessThanOrEqualTo(originalHeight + 0.01),
          );
        }
        if (height == 440) {
          final content = tester.getRect(
            find.byKey(const ValueKey('home-attendance-main-content')),
          );
          expect(tester.getRect(panel).bottom - content.bottom, lessThan(16));
        }
        expect(
          tester.getRect(panel).bottom,
          lessThanOrEqualTo(seat.top + 0.01),
        );
        await tester.tap(action);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    },
  );

  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'mobile lecture remains fully readable with page fallback at scale $scale',
      (tester) async {
        tester.view.physicalSize = const Size(390, 600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        const course = '[101617] 기계학습기초';
        await tester.pumpWidget(
          _subject(
            textScale: scale,
            sessionState: const SessionState(
              isLoggedIn: true,
              userId: 'student',
            ),
            attendanceState: AttendanceState(
              hasCheckedLecture: true,
              currentLecture: Lecture(
                name: course,
                time: '화 13:00 - 14:50',
                attendanceParams: {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final panel = find.byKey(const ValueKey('home-service-attendance'));
        final page = find
            .descendant(
              of: find.byKey(const ValueKey('home-page-scroll')),
              matching: find.byType(Scrollable),
            )
            .first;
        expect(
          find.descendant(of: panel, matching: find.byType(Scrollable)),
          findsNothing,
        );
        expect(
          tester.state<ScrollableState>(page).position.maxScrollExtent,
          scale == 1 ? 0 : greaterThan(0),
        );
        final action = find.widgetWithText(ElevatedButton, '출결 번호 입력');
        await tester.ensureVisible(action);
        await tester.pumpAndSettle();
        expect(tester.getRect(action).bottom, lessThanOrEqualTo(600));
        await tester.tap(action);
        await tester.pumpAndSettle();
        expect(find.byType(AttendanceCodeForm), findsOneWidget);
        await tester.tap(find.bySemanticsLabel('닫기'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('모바일 전자출결 주 영역은 내용 높이에 맞추고 보조 영역 위에 정렬한다', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _subject(
        sessionState: const SessionState(isLoggedIn: true, userId: 'C211136'),
        attendanceState: const AttendanceState(hasCheckedLecture: true),
      ),
    );
    await tester.pumpAndSettle();
    final attendance = tester.getRect(
      find.byKey(const ValueKey('home-service-attendance')),
    );
    final seat = tester.getRect(
      find.byKey(const ValueKey('home-service-seat')),
    );
    final menu = tester.getRect(
      find.byKey(const ValueKey('home-service-menu')),
    );
    final content = tester.getRect(
      find.byKey(const ValueKey('home-attendance-main-content')),
    );
    // The pass content includes its own heading and body padding.
    expect(content.bottom, closeTo(attendance.bottom, 0.5));
    expect(attendance.height, closeTo(content.height, 0.5));
    expect(content.top, closeTo(attendance.top, 0.5));
    final body = tester.getRect(
      find.byKey(const ValueKey('home-attendance-body')),
    );
    expect(body.left, closeTo(attendance.left + 14, 0.5));
    expect(body.bottom, closeTo(attendance.bottom - 14, 0.5));
    // The student card button (52) sits between the two.
    expect(seat.top, closeTo(attendance.bottom + 10 + 52 + 10, 0.001));
    expect(menu.top, seat.top);
    expect(menu.left, seat.right + 12);
    expect(seat.bottom, lessThanOrEqualTo(844));
    expect(tester.getRect(find.text('수업 새로고침')).bottom, lessThan(seat.top));
    expect(tester.takeException(), isNull);
  });

  testWidgets('높은 데스크톱은 헤더를 두 카드 열 위 가운데에 둔다', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_subject(populated: true));
    await tester.pumpAndSettle();
    final headerRow = tester.getRect(
      find.byKey(const ValueKey('home-page-header')),
    );
    final header = tester.getRect(find.text('홍익인간'));
    final panel = tester.getRect(
      find.byKey(const ValueKey('home-service-attendance')),
    );
    final seat = tester.getRect(
      find.byKey(const ValueKey('home-service-seat')),
    );
    expect(header.top, greaterThan(40));
    expect(headerRow.center.dx, closeTo(720, 1));
    expect(headerRow.overlaps(panel), isFalse);
    expect(seat.top - headerRow.bottom, closeTo(56, 1));
    final menu = tester.getRect(
      find.byKey(const ValueKey('home-service-menu')),
    );
    expect(header.bottom, lessThan(seat.top));
    expect(menu.top, seat.bottom + 12);
    expect(menu.bottom, isNot(panel.bottom));
    expect((panel.center.dy - (seat.top + menu.bottom) / 2).abs(), lessThan(1));
    expect(seat.height, lessThan(250));
    expect(menu.height, lessThan(250));
    expect(panel.bottom, lessThan(800));
    expect(tester.takeException(), isNull);
  });

  testWidgets('모바일에서 긴 주 영역을 스크롤해도 두 보조 행은 그 아래에 남는다', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_subject(populated: true));
    await tester.pumpAndSettle();
    final seatBefore = tester.getRect(
      find.byKey(const ValueKey('home-service-seat')),
    );
    final menuBefore = tester.getRect(
      find.byKey(const ValueKey('home-service-menu')),
    );
    await tester.tap(find.text('학식 메뉴'));
    await tester.pumpAndSettle();
    final attendanceDock = tester.getRect(
      find.byKey(const ValueKey('home-service-attendance')),
    );
    final seatDock = tester.getRect(
      find.byKey(const ValueKey('home-service-seat')),
    );
    expect(attendanceDock.size, menuBefore.size);
    expect(seatDock.size, seatBefore.size);
    expect(attendanceDock.top, seatDock.top);
    expect(attendanceDock.left, seatDock.right + 12);
    expect(
      seatDock.top,
      closeTo(
        tester.getRect(find.byKey(const ValueKey('home-service-menu'))).bottom +
            10,
        0.001,
      ),
    );

    await tester.ensureVisible(find.text('계절 과일'));
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.text('계절 과일')).bottom,
      lessThanOrEqualTo(seatDock.top),
    );
    expect(
      tester.getRect(find.byKey(const ValueKey('home-service-attendance'))),
      attendanceDock,
    );
    expect(
      tester.getRect(find.byKey(const ValueKey('home-service-seat'))),
      seatDock,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('넓은 화면의 열람실과 학식은 선택과 결과를 분리해 표시한다', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_subject(populated: true));
    await tester.pump();
    await tester.tap(find.text('열람실'));
    await tester.pumpAndSettle();
    expect(find.text('제1열람실'), findsOneWidget);
    expect(find.text('열람실별 좌석'), findsNothing);
    expect(
      tester.getSize(find.byType(SeatLocationSelector)).width,
      lessThanOrEqualTo(240),
    );
    expect(tester.getSize(find.byType(SeatLocationSelector)).height, 44);
    expect(
      tester.getRect(find.text('제1열람실')).top,
      greaterThan(tester.getRect(find.byType(SeatLocationSelector)).bottom),
    );

    await tester.tap(find.text('학식 메뉴'));
    await tester.pumpAndSettle();
    expect(find.text('선택한 식당의 메뉴'), findsNothing);
    expect(find.text('백미밥'), findsOneWidget);
    final dateSelector = tester.getRect(find.byType(CafeteriaMenuDateSelector));
    final cafeteriaSelector = tester.getRect(find.byType(CafeteriaSelector));
    expect(dateSelector.width, lessThanOrEqualTo(280));
    expect(cafeteriaSelector.width, lessThanOrEqualTo(280));
    expect(dateSelector.height, 44);
    expect(cafeteriaSelector.height, 44);
    expect(dateSelector.right, lessThan(cafeteriaSelector.left));
    expect(
      tester.getRect(find.text('백미밥')).top,
      greaterThan(
        tester.getRect(find.byType(CafeteriaMenuDateSelector)).bottom,
      ),
    );
    expect(tester.takeException(), isNull);
  });
  for (final service in [HomeService.seat, HomeService.menu]) {
    for (final theme in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets(
        'splash stays visible during real detail scrolling $service $theme',
        (tester) async {
          await tester.runAsync(loadAppFonts);
          tester.view.physicalSize = const Size(390, 440);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            _subject(
              populated: true,
              themeMode: theme,
              splashMessages: const ['공강 만세!'],
            ),
          );
          await tester.pumpAndSettle();
          await tester.ensureVisible(find.text(service.title));
          await tester.tap(find.text(service.title));
          await tester.pumpAndSettle();
          final detail = find.descendant(
            of: find.byKey(ValueKey('home-service-${service.name}')),
            matching: find.byType(Scrollable),
          );
          final position = tester.state<ScrollableState>(detail).position;
          expect(position.maxScrollExtent, greaterThan(0));
          final splash = find.byKey(const ValueKey('home-splash-text'));
          expect(splash, findsOneWidget);
          final bounds = tester.getRect(splash);
          for (final fraction in [0.25, 0.5, 0.75, 1.0, 0.0]) {
            position.jumpTo(position.maxScrollExtent * fraction);
            await tester.pumpAndSettle();
            expect(splash, findsOneWidget);
            expect(tester.getRect(splash), bounds);
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'detail scroll precedes page fallback $service scale $scale',
        (tester) async {
          tester.view.physicalSize = const Size(390, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(_subject(populated: true, textScale: scale));
          await tester.pumpAndSettle();
          await tester.ensureVisible(find.text(service.title));
          await tester.pumpAndSettle();
          await tester.tap(find.text(service.title));
          await tester.pumpAndSettle();
          final panel = find.byKey(ValueKey('home-service-${service.name}'));
          final page = find
              .descendant(
                of: find.byKey(const ValueKey('home-page-scroll')),
                matching: find.byType(Scrollable),
              )
              .first;
          final detail = find.descendant(
            of: panel,
            matching: find.byType(Scrollable),
          );
          final initial = tester.getRect(panel);
          final fitHeight = scale == 1 ? 440.0 : 640.0;
          tester.view.physicalSize = Size(390, fitHeight);
          await tester.pumpAndSettle();
          expect(
            tester.state<ScrollableState>(page).position.maxScrollExtent,
            0,
          );
          expect(detail, findsOneWidget);
          final detailPosition = tester.state<ScrollableState>(detail).position;
          expect(detailPosition.maxScrollExtent, greaterThan(0));
          detailPosition.jumpTo(detailPosition.maxScrollExtent);
          await tester.pumpAndSettle();
          expect(tester.state<ScrollableState>(page).position.pixels, 0);
          final summaries = [
            for (final other in HomeService.values.where(
              (item) => item != service,
            ))
              tester.getRect(
                find.byKey(ValueKey('home-service-${other.name}')),
              ),
          ];
          expect(summaries.first.top, summaries.last.top);
          expect(summaries.first.height, summaries.last.height);
          expect(
            tester.getRect(panel).bottom,
            lessThanOrEqualTo(summaries.first.top),
          );
          tester.view.physicalSize = Size(390, scale == 1 ? 300 : 400);
          await tester.pumpAndSettle();
          expect(
            tester.state<ScrollableState>(page).position.maxScrollExtent,
            greaterThan(0),
          );
          tester.view.physicalSize = const Size(390, 844);
          await tester.pumpAndSettle();
          expect(
            tester.state<ScrollableState>(page).position.maxScrollExtent,
            0,
          );
          expect(tester.state<ScrollableState>(page).position.pixels, 0);
          expect(tester.getRect(panel), initial);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'mobile summaries reclaim spare space and keep seat text visible $mode $scale',
        (tester) async {
          const output = String.fromEnvironment('HOME_LAYOUT_OUTPUT');
          tester.view.physicalSize = const Size(390, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.runAsync(loadAppFonts);
          await tester.pump();
          if (output.isNotEmpty) {
            await (FontLoader('MaterialIcons')
                  ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
                .load();
          }
          final boundaryKey = GlobalKey();
          await tester.pumpWidget(
            RepaintBoundary(
              key: boundaryKey,
              child: _subject(
                populated: true,
                textScale: scale,
                themeMode: mode,
                showDebugBanner: false,
                sessionState: const SessionState(
                  isLoggedIn: true,
                  userId: 'student',
                ),
                attendanceState: const AttendanceState(hasCheckedLecture: true),
              ),
            ),
          );
          await tester.pumpAndSettle();
          if (output.isNotEmpty) {
            await tester.runAsync(
              () => precacheImage(
                const AssetImage('assets/images/icon_foreground.png'),
                tester.element(find.byType(HomeScreen)),
              ),
            );
            await tester.pumpAndSettle();
          }
          final container = ProviderScope.containerOf(
            tester.element(find.byType(HomeScreen)),
          );
          for (var index = 0; index < 2; index++) {
            await container
                .read(attendanceHistoryRepositoryProvider)
                .save(
                  'student',
                  AttendanceRequestRecord(
                    id: 'space-$index',
                    lectureName: index == 0 ? '[10151] 운영체제' : '[10161] 기계학습기초',
                    requestedAt: DateTime.utc(2026, 10, 6, 1, index),
                    authCode: '0123',
                    hasServerResponse: true,
                    message: '출석확인이 완료되었습니다.[출석]',
                  ),
                );
          }
          container.invalidate(attendanceHistoryProvider('student'));
          await tester.pumpAndSettle();
          double? fullHeight;
          double? miniHeight;
          for (final height in [
            844.0,
            680.0,
            640.0,
            620.0,
            600.0,
            540.0,
            480.0,
            844.0,
          ]) {
            tester.view.physicalSize = Size(390, height);
            await tester.pumpAndSettle();
            final attendance = tester.getRect(
              find.byKey(const ValueKey('home-service-attendance')),
            );
            final seatFinder = find.byKey(const ValueKey('home-service-seat'));
            final seat = tester.getRect(seatFinder);
            final menu = tester.getRect(
              find.byKey(const ValueKey('home-service-menu')),
            );
            expect(seat.height, menu.height);
            expect(seat.top, greaterThan(attendance.bottom));
            fullHeight ??= seat.height;
            miniHeight = math.min(miniHeight ?? seat.height, seat.height);
            final number = find.descendant(
              of: seatFinder,
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is RichText &&
                    widget.text.toPlainText().endsWith('85석 남음'),
              ),
            );
            expect(number, findsOneWidget);
            final paragraph = tester.renderObject<RenderParagraph>(number);
            final boxes = paragraph.getBoxesForSelection(
              TextSelection(
                baseOffset: 0,
                extentOffset: paragraph.text.toPlainText().length,
              ),
            );
            expect(boxes, isNotEmpty);
            expect(paragraph.didExceedMaxLines, isFalse);
            for (final box in boxes) {
              const padding = 8;
              expect(
                paragraph.localToGlobal(Offset(box.left, box.top)).dy,
                greaterThanOrEqualTo(seat.top + padding - 0.5),
              );
              expect(
                paragraph.localToGlobal(Offset(box.right, box.bottom)).dy,
                lessThanOrEqualTo(seat.bottom - padding + 0.5),
              );
            }
            if (height == 844) expect(seat.height, fullHeight);
            expect(tester.takeException(), isNull);
            if (output.isNotEmpty && height == 640) {
              if (scale > 1) {
                await tester.ensureVisible(seatFinder);
                await tester.pumpAndSettle();
              }
              await tester.runAsync(() async {
                final boundary =
                    boundaryKey.currentContext!.findRenderObject()
                        as RenderRepaintBoundary;
                final image = await boundary.toImage(pixelRatio: 1.5);
                try {
                  final bytes = await image.toByteData(
                    format: ui.ImageByteFormat.png,
                  );
                  final file = File(
                    '$output/${mode.name}-$scale-history-short.png',
                  );
                  await file.parent.create(recursive: true);
                  await file.writeAsBytes(bytes!.buffer.asUint8List());
                } finally {
                  image.dispose();
                }
              });
            }
          }
          for (final service in [
            HomeService.menu,
            HomeService.seat,
            HomeService.attendance,
          ]) {
            final panel = find.byKey(ValueKey('home-service-${service.name}'));
            await tester.ensureVisible(panel);
            await tester.tap(panel);
            await tester.pumpAndSettle();
            for (final auxiliary in HomeService.values.where(
              (item) => item != service,
            )) {
              final card = tester.getRect(
                find.byKey(ValueKey('home-service-${auxiliary.name}')),
              );
              expect(card.height, greaterThanOrEqualTo(miniHeight! - 0.5));
            }
            expect(tester.takeException(), isNull);
          }
        },
      );
    }
  }

  for (final (outcome, checks) in const [
    ('closed', 1),
    ('declined', 0),
    ('signed out', 0),
    ('switched account', 0),
  ]) {
    testWidgets('student card $outcome: seat is checked $checks time(s)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({
        if (outcome != 'declined') 'student_card_notice_accepted:STUDENT': true,
        'student_card_notice_accepted:OTHER': true,
        for (final user in ['STUDENT', 'OTHER']) ...{
          'seat_assignment_notice_accepted_$user': true,
          'seat_expiry_reminder_enabled_$user': true,
        },
      });
      final client = _CountingCardClient();
      final session = _CardSessionController();
      await tester.pumpWidget(
        _subject(
          attendanceState: const AttendanceState(hasCheckedLecture: true),
          overrides: [
            sessionControllerProvider.overrideWith(() => session),
            studentCardClientProvider.overrideWithValue(client),
            seatReminderSchedulerProvider.overrideWithValue(
              _SilentReminderScheduler(),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('student-card-button')));
      await tester.pumpAndSettle();
      final card = find.byType(StudentCardModalView);
      expect(card, outcome == 'declined' ? findsNothing : findsOneWidget);
      expect(client.seatChecks, 0);

      switch (outcome) {
        case 'closed':
          Navigator.of(tester.element(card)).pop();
        case 'declined':
          await tester.tap(find.text('닫기'));
        case 'signed out':
          session.show(const SessionState(rememberMe: true, userId: 'student'));
        case _:
          session.show(
            const SessionState(
              isLoggedIn: true,
              rememberMe: true,
              userId: 'other',
            ),
          );
      }
      await tester.pumpAndSettle();

      expect(card, findsNothing);
      expect(find.text('동의하고 보기'), findsNothing);
      expect(client.seatChecks, checks);
    });
  }
}

void expectInside(WidgetTester tester, Finder inner, Finder outer) {
  final rect = tester.getRect(inner);
  final bounds = tester.getRect(outer).inflate(0.5);
  expect(bounds.contains(rect.topLeft), isTrue);
  expect(bounds.contains(rect.bottomRight), isTrue);
}

Widget _subject({
  SessionState? sessionState,
  AttendanceState? attendanceState,
  bool populated = false,
  double? textScale,
  ThemeMode themeMode = ThemeMode.system,
  DateTime? campusTime,
  NotifierProvider<_PreviewCampusClock, DateTime>? campusClock,
  bool showDebugBanner = true,
  Future<(String?, String?)>? initialInput,
  Future<UpdateCheckResult> Function()? updateChecker,
  List<String>? splashMessages,
  List<Override> overrides = const [],
}) {
  final previewTime = campusTime ?? DateTime(2026, 10, 1, 12);
  return ProviderScope(
    overrides: [
      homeSplashAnimationProvider.overrideWithValue(false),
      homeSplashFeedProvider.overrideWithValue(
        const AsyncData((events: [], messages: [])),
      ),
      if (splashMessages != null)
        homeSplashMessagesProvider.overrideWithValue(splashMessages),
      if (campusClock != null)
        homeCampusTimeProvider.overrideWith((ref) => ref.watch(campusClock)),
      if (campusClock != null)
        campusClockProvider.overrideWith(
          (ref) =>
              () => ref.read(campusClock),
        ),
      if (campusClock == null)
        homeCampusTimeProvider.overrideWithValue(previewTime),
      if (campusClock == null)
        campusClockProvider.overrideWithValue(() => previewTime),
      schoolTransportProvider.overrideWithValue(_FakeSchoolTransport()),
      seatControllerProvider.overrideWith(
        () => _PreviewSeatController(populated),
      ),
      cafeteriaMenuControllerProvider.overrideWith(
        () => _PreviewCafeteriaMenuController(populated),
      ),
      if (sessionState != null)
        sessionControllerProvider.overrideWith(
          () => _PreviewSessionController(
            sessionState,
            initialInput,
            updateChecker,
          ),
        ),
      if (attendanceState != null)
        attendanceProvider.overrideWith(
          () => _PreviewAttendanceController(attendanceState),
        ),
      ...overrides,
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: showDebugBanner,
      navigatorKey: navigatorKey,
      builder: (context, child) {
        final scaled = textScale == null
            ? child!
            : MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(textScale)),
                child: child!,
              );
        return scaled;
      },
      theme: themeData,
      themeMode: themeMode,
      darkTheme: darkThemeData,
      home: const HomeScreen(),
    ),
  );
}

class _PreviewSessionController extends SessionController {
  _PreviewSessionController(
    this.initial, [
    this.initialInput,
    Future<UpdateCheckResult> Function()? updateChecker,
  ]) : super(updateChecker: updateChecker);
  final SessionState initial;
  final Future<(String?, String?)>? initialInput;
  int loginPagePreparations = 0;
  void show(SessionState value) => state = value;

  @override
  SessionState build() => initial;

  @override
  Future<void> prepareLoginPage({bool Function()? canContinue}) async =>
      loginPagePreparations++;

  @override
  Future<void> logout() async {
    ref.read(attendanceProvider.notifier).resetSession();
    state = state.copyWith(
      loginStatus: LoginStatus.required,
      isLoggedIn: false,
      autoLogin: false,
      statusMessage: '로그아웃했어요.',
    );
  }

  @override
  Future<(String?, String?)> initializeApp() async =>
      await initialInput ?? (null, null);

  @override
  Future<void> restoreInitialSession(String id, String pw) async {}
}

class _CardSessionController extends _PreviewSessionController {
  _CardSessionController()
    : super(
        const SessionState(
          isLoggedIn: true,
          rememberMe: true,
          userId: 'student',
        ),
      );

  @override
  Future<(String, String)?> resolveCurrentCredentials() async =>
      (state.userId!, 'test-password');
}

class _CountingCardClient extends DemoStudentCardClient {
  _CountingCardClient() : super(deviceStore: StudentCardDeviceStore());
  var seatChecks = 0;

  @override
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
  }) async {
    seatChecks++;
    return const [];
  }
}

class _SilentReminderScheduler extends SeatReminderScheduler {
  @override
  Future<void> cancel() async {}
}

class _PreviewAttendanceController extends AttendanceController {
  _PreviewAttendanceController(this.initial);
  final AttendanceState initial;
  bool failNextAttendance = false;
  AttendanceSubmissionResult? nextPreviewResult;
  Completer<void>? previewSubmissionGate;
  int automaticRefreshCount = 0;
  int manualRefreshCount = 0;
  void show(AttendanceState value) => state = value;

  @override
  AttendanceState build() => initial;

  @override
  Future<bool> canPrepareLocationSilently() async => false;

  @override
  Future<Never> getUsersLocation({
    Future<bool> Function()? confirmPermission,
  }) async => throw StateError('Layout tests do not request device location.');

  @override
  Future<void> fetchLecture({
    bool forceRefresh = false,
    bool isAutomatic = false,
  }) async {
    if (isAutomatic) automaticRefreshCount++;
    if (!isAutomatic) manualRefreshCount++;
  }

  @override
  Future<AttendanceSubmissionResult?> performAttendance({
    required Future<String?> Function() requestAuthCode,
    required bool Function() canContinue,
    String? userId,
    Future<bool> Function(AttendanceSubmissionResult previousResult)?
    confirmUnconfirmedRetry,
    Future<bool> Function()? confirmLocationPermission,
  }) async {
    if (failNextAttendance) {
      failNextAttendance = false;
      throw Exception('위치 확인에 실패했어요.');
    }
    final previewResult = nextPreviewResult;
    if (previewResult != null) {
      final code = await requestAuthCode();
      if (code == null || !canContinue()) return null;
      state = state.copyWith(phase: AttendancePhase.submitting);
      await previewSubmissionGate?.future;
      if (!canContinue()) return null;
      state = AttendanceState(
        hasCheckedLecture: true,
        submissionResult: previewResult,
      );
      return previewResult;
    }
    return super.performAttendance(
      userId: userId,
      requestAuthCode: requestAuthCode,
      canContinue: canContinue,
      confirmUnconfirmedRetry: confirmUnconfirmedRetry,
      confirmLocationPermission: confirmLocationPermission,
    );
  }
}

class _PreviewSeatController extends SeatController {
  _PreviewSeatController(this.populated);
  final bool populated;
  Completer<void>? refreshCompleter;

  void show(SeatState next) => state = next;

  @override
  SeatState build() => SeatState(
    statuses: populated
        ? {
            SeatLocation.tBuilding: SeatStatus(
              location: SeatLocation.tBuilding,
              updatedAt: DateTime(2026, 9, 23, 12, 0),
              seats: const [
                Seat(
                  name: '계',
                  totalSeats: 200,
                  usedSeats: 80,
                  availableSeats: 120,
                  usageRate: 40,
                ),
                Seat(
                  name: '제1열람실',
                  totalSeats: 60,
                  usedSeats: 40,
                  availableSeats: 20,
                  usageRate: 66.7,
                ),
                Seat(
                  name: '제2열람실',
                  totalSeats: 40,
                  usedSeats: 25,
                  availableSeats: 15,
                  usageRate: 62.5,
                ),
                Seat(
                  name: '3층 노트북열람실1',
                  totalSeats: 50,
                  usedSeats: 10,
                  availableSeats: 40,
                  usageRate: 20,
                ),
                Seat(
                  name: '4층 노트북열람실2',
                  totalSeats: 50,
                  usedSeats: 5,
                  availableSeats: 45,
                  usageRate: 10,
                ),
              ],
            ),
          }
        : const {},
  );

  @override
  Future<void> fetchSelectedStatus({bool forceRefresh = false}) async {}

  @override
  Future<void> fetchStatusForLocation(
    SeatLocation location, {
    bool forceRefresh = false,
  }) async {}

  @override
  Future<void> refresh() async {
    final pending = refreshCompleter;
    if (pending == null) return;
    final location = state.selectedLocation;
    state = state.copyWith(
      loadingLocations: {...state.loadingLocations, location},
    );
    await pending.future;
    state = state.copyWith(
      loadingLocations: {...state.loadingLocations}..remove(location),
    );
  }

  @override
  void selectLocation(SeatLocation location) {
    state = state.copyWith(selectedLocation: location);
  }
}

class _PreviewCafeteriaMenuController extends CafeteriaMenuController {
  _PreviewCafeteriaMenuController(this.populated);
  final bool populated;
  final List<DateTime> requestedDates = [];

  @override
  CafeteriaMenuState build() {
    final base = MenuDateRange.dateOnly(ref.read(campusClockProvider)());
    final dates = MenuDateRange.displayWeekdaysFor(base);
    final selected = MenuDateRange.initialSelectedDateFor(base);
    return CafeteriaMenuState(
      baseDate: base,
      selectedDate: selected,
      dates: dates,
      menus: [
        DailyMenu(
          date: selected,
          weekday: MenuDateRange.weekdayLabel(selected),
          cafeterias:
              const [
                    CafeteriaMenu(name: '기숙사 식당', priceInfo: '', meals: []),
                    CafeteriaMenu(name: '교직원 식당', priceInfo: '', meals: []),
                  ]
                  .map(
                    (cafeteria) => populated && cafeteria.isDormitory
                        ? const CafeteriaMenu(
                            name: '기숙사 식당',
                            priceInfo: '5,000원',
                            meals: [
                              MealMenu(
                                type: MealType.lunch,
                                time: '11:30~14:00',
                                items: [
                                  '백미밥',
                                  '미역국',
                                  '돼지고기 두루치기',
                                  '계절 나물 무침',
                                  '배추김치',
                                  '후식 요구르트',
                                ],
                              ),
                              MealMenu(
                                type: MealType.dinner,
                                time: '17:00~19:00',
                                items: [
                                  '볶음밥',
                                  '유부 장국',
                                  '치킨 가라아게',
                                  '샐러드와 드레싱',
                                  '깍두기',
                                  '계절 과일',
                                ],
                              ),
                            ],
                          )
                        : cafeteria,
                  )
                  .toList(),
        ),
      ],
    );
  }

  @override
  Future<void> fetchInitialMenu({bool forceRefresh = false}) async {}

  @override
  Future<void> fetchMenuForDate(
    DateTime date, {
    DateTime? baseDate,
    bool forceRefresh = false,
  }) async {
    requestedDates.add(date);
  }

  @override
  Future<void> fetchMenus({
    DateTime? baseDate,
    bool forceRefresh = false,
  }) async {}

  @override
  Future<void> refresh() async {}
}

class _PreviewCampusClock extends Notifier<DateTime> {
  _PreviewCampusClock(this.initial);
  final DateTime initial;
  @override
  DateTime build() => initial;
  void show(DateTime next) => state = next;
}

class _FakeSchoolTransport implements SchoolTransport {
  @override
  Future<Response<T>> get<T>(
    String target, {
    Map<String, dynamic>? queryParameters,
    SchoolRequestOptions options = const SchoolRequestOptions(),
  }) {
    throw UnsupportedError('이 테스트에서는 학교 서버 요청을 사용하지 않습니다.');
  }

  @override
  Future<Response<T>> post<T>(
    String target, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    SchoolRequestOptions options = const SchoolRequestOptions(),
  }) {
    throw UnsupportedError('이 테스트에서는 학교 서버 요청을 사용하지 않습니다.');
  }

  @override
  Future<void> clearAuthSession() async {}

  @override
  Future<bool> hasAuthSession() async => false;

  @override
  Future<bool> hasCookie(Uri target, String name) async => false;

  @override
  Future<void> saveAuthCookies(List<Cookie> cookies) async {}
}
