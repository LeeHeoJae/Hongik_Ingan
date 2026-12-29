import 'dart:async';

import 'package:hongik_ingan/core/haptics/app_haptics.dart';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hongik_ingan/core/app_info.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_dialog.dart';
import 'package:hongik_ingan/core/presentation/widgets/keep_words_text.dart';
import 'package:hongik_ingan/core/presentation/widgets/press_scale.dart';
import 'package:hongik_ingan/core/theme/theme.dart';
import 'package:hongik_ingan/core/time/campus_clock.dart';
import 'package:hongik_ingan/features/attendance/application/attendance_controller.dart';
import 'package:hongik_ingan/features/attendance/application/attendance_history_provider.dart';
import 'package:hongik_ingan/features/attendance/application/timetable_provider.dart';
import 'package:hongik_ingan/features/attendance/presentation/location_status.dart';
import 'package:hongik_ingan/features/attendance/presentation/timetable_sheet.dart';
import 'package:hongik_ingan/features/auth/application/session_controller.dart';
import 'package:hongik_ingan/features/auth/domain/login_result.dart';
import 'package:hongik_ingan/features/cafeteria_menu/application/cafeteria_menu_controller.dart';
import 'package:hongik_ingan/features/cafeteria_menu/domain/cafeteria_menu.dart';
import 'package:hongik_ingan/features/seat/application/seat_assignment_provider.dart';
import 'package:hongik_ingan/features/seat/application/seat_controller.dart';
import 'package:hongik_ingan/features/student_card/data/heyoung_student_card_client.dart';
import 'package:hongik_ingan/features/student_card/presentation/student_card_sheet.dart';
import 'package:hongik_ingan/features/update/domain/update_check_result.dart';
import 'package:hongik_ingan/features/update/presentation/update_dialog.dart';

import 'layouts/home_service_workspace.dart';
import 'layouts/home_page_layout.dart';
import 'home_attendance_presentation.dart';
import 'home_campus_time_provider.dart';
import 'widgets/home_attendance_panel.dart';
import 'widgets/home_login_panel.dart';
import 'widgets/security_code_dialog.dart';
import 'widgets/student_dashboard.dart';
import 'widgets/home_campus_summary.dart';
import 'widgets/home_seat_panel.dart';
import 'widgets/home_menu_panel.dart';
import 'widgets/home_install_host.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with WidgetsBindingObserver {
  final TextEditingController _idController = TextEditingController();
  final TextEditingController _pwController = TextEditingController();
  bool _campusServicesPrefetchStarted = false;
  bool _wasBackgrounded = false;
  bool _versionDialogOpen = false;
  bool _securityCodeDialogOpen = false;
  bool _initializingSession = true;
  bool _assetsPrecached = false;
  String? _loginError;
  HomeService _primaryService = HomeService.attendance;
  final _attendanceHold = HomeAttendancePresentationHold();
  Timer? _campusServicesPrefetchTimer;
  late final _seatReminderScheduler = ref.read(seatReminderSchedulerProvider);

  @override
  void initState() {
    super.initState();
    AppHaptics.instance.setActive(true);
    WidgetsBinding.instance.addObserver(this);
    _seatReminderScheduler.setOpenMySeatHandler(() {
      if (mounted) {
        ref.read(openMySeatRequestProvider.notifier).request();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_initializeApp());
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_assetsPrecached) return;
    _assetsPrecached = true;
    unawaited(
      precacheImage(
        const AssetImage('assets/images/icon_foreground.png'),
        context,
        onError: (Object _, StackTrace? _) {},
      ),
    );
  }

  Future<void> _initializeApp() async {
    try {
      await _restoreInitialSession();
    } finally {
      if (mounted) {
        setState(() => _initializingSession = false);
        _scheduleLoginPagePreparation();
        unawaited(_checkPendingOpenMySeat());
      }
    }
  }

  Future<void> _checkPendingOpenMySeat() async {
    final open = await ref
        .read(seatReminderSchedulerProvider)
        .consumePendingOpenMySeat();
    if (!mounted || !open) return;
    ref.read(openMySeatRequestProvider.notifier).request();
  }

  void _scheduleLoginPagePreparation() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _initializingSession ||
          _primaryService != HomeService.attendance) {
        return;
      }
      final session = ref.read(sessionControllerProvider);
      if (session.isLoggedIn ||
          session.isLoading ||
          session.isSecurityCodeStage ||
          session.loginStatus == LoginStatus.failed) {
        return;
      }
      unawaited(
        ref
            .read(sessionControllerProvider.notifier)
            .prepareLoginPage(
              canContinue: () =>
                  mounted &&
                  !_initializingSession &&
                  _primaryService == HomeService.attendance,
            ),
      );
    });
  }

  Future<void> _restoreInitialSession() async {
    final idValue = _idController.value;
    final pwValue = _pwController.value;
    final controller = ref.read(sessionControllerProvider.notifier);
    final earlyRestore = controller.initialRestore;
    final saved = await controller.initializeApp();
    if (!mounted) return;
    if (saved.$1 != null && _idController.value == idValue) {
      _idController.text = saved.$1!;
    }
    if (saved.$2 != null && _pwController.value == pwValue) {
      _pwController.text = saved.$2!;
    }
    if (earlyRestore != null) {
      // main에서 첫 화면 전에 이미 시작한 세션 확인을 이어서 기다린다.
      await earlyRestore;
      if (mounted && ref.read(sessionControllerProvider).isLoggedIn) {
        _pwController.clear();
      }
      return;
    }
    await controller.restoreInitialSession(
      _idController.text,
      _pwController.text,
    );
    if (mounted && ref.read(sessionControllerProvider).isLoggedIn) {
      _pwController.clear();
    }
  }

  HomeAttendancePresentation _readAttendancePresentation() {
    final session = ref.read(sessionControllerProvider);
    return HomeAttendancePresentation(
      isLoggedIn: session.isLoggedIn,
      recovering:
          _initializingSession ||
          (session.isLoading &&
              session.loginStatus != LoginStatus.loggingIn &&
              session.loginStatus != LoginStatus.verifyingSecurityCode),
      userId: session.userId,
      recoveryPhase: session.recoveryPhase,
      sessionLoading: session.isLoading,
      attendance: ref.read(attendanceProvider),
      history: session.userId == null
          ? null
          : ref.read(attendanceHistoryProvider(session.userId!)),
    );
  }

  void _onAttendanceInteractionChanged(bool active) {
    if (!mounted || _attendanceHold.active == active) return;
    setState(
      () => _attendanceHold.updateInteraction(
        active,
        _readAttendancePresentation(),
      ),
    );
  }

  @override
  void dispose() {
    AppHaptics.instance.setActive(false);
    WidgetsBinding.instance.removeObserver(this);
    _seatReminderScheduler.setOpenMySeatHandler(null);
    _campusServicesPrefetchTimer?.cancel();
    _idController.dispose();
    _pwController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    AppHaptics.instance.setActive(state == AppLifecycleState.resumed);

    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      _wasBackgrounded = true;
      return;
    }

    if (state != AppLifecycleState.resumed || !_wasBackgrounded) {
      return;
    }

    _wasBackgrounded = false;
    ref.invalidate(homeCampusTimeProvider);
    unawaited(_fetchSummaryMenu());
    final isLoggedIn = ref.read(sessionControllerProvider).isLoggedIn;
    if (isLoggedIn) {
      unawaited(
        ref
            .read(sessionControllerProvider.notifier)
            .revalidateSessionOnResume(_idController.text, _pwController.text),
      );
    }
  }

  void _ensureCampusServicesPrefetch() {
    if (_campusServicesPrefetchStarted) return;
    _campusServicesPrefetchStarted = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _campusServicesPrefetchTimer = Timer(
        // 웹 식단은 CDN 캐시에서 바로 오므로 미루지 않는다.
        const Duration(milliseconds: kIsWeb ? 0 : 700),
        () {
          if (!mounted) return;
          unawaited(_fetchSummaryMenu());
        },
      );
    });
  }

  Future<void> _fetchSummaryMenu() async {
    final now = ref.read(homeCampusTimeProvider);
    await ref
        .read(cafeteriaMenuControllerProvider.notifier)
        .fetchMenuForDate(
          MenuDateRange.initialSelectedDateFor(now),
          baseDate: now,
        );
    if (!mounted) return;
    await _fetchTomorrowMenuIfNeeded(ref.read(homeCampusTimeProvider));
  }

  Future<void> _fetchTomorrowMenuIfNeeded(DateTime now) {
    final menus = ref.read(cafeteriaMenuControllerProvider).menus;
    if (!HomeCampusSummary.needsTomorrowMenu(menus, now)) {
      return Future<void>.value();
    }
    return ref
        .read(cafeteriaMenuControllerProvider.notifier)
        .fetchMenuForDate(
          DateTime(now.year, now.month, now.day + 1),
          baseDate: now,
        );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(sessionControllerProvider, (previous, next) {
      if (next.isLoading || next.isLoggedIn) _loginError = null;
      if (next.isLoggedIn && _pwController.text.isNotEmpty) {
        _pwController.clear();
      }
      if (previous?.isLoggedIn == true && !next.isLoggedIn) {
        _pwController.clear();
        _scheduleLoginPagePreparation();
      }
    });
    ref.listen(attendanceProvider, (previous, next) {
      final lecture = next.currentLecture;
      if (_initializingSession ||
          lecture == null ||
          !next.hasCheckedLecture ||
          next.phase != AttendancePhase.idle ||
          next.error != null ||
          next.sessionExpired ||
          next.isLectureStale ||
          next.submissionResult != null ||
          !ref.read(sessionControllerProvider).isLoggedIn) {
        return;
      }
      final oldLecture = previous?.currentLecture;
      if (oldLecture == null ||
          lecture.name != oldLecture.name ||
          lecture.time != oldLecture.time ||
          !mapEquals(lecture.attendanceParams, oldLecture.attendanceParams)) {
        AppHaptics.instance.complete();
      }
    });
    ref.listen(homeCampusTimeProvider, (previous, next) {
      if (!_wasBackgrounded && previous != null) {
        if (!MenuDateRange.isSameDate(previous, next)) {
          unawaited(_fetchSummaryMenu());
        } else {
          unawaited(_fetchTomorrowMenuIfNeeded(next));
        }
      }
    });
    final session = ref.watch(
      sessionControllerProvider.select(
        (state) => (
          isLoading: state.isLoading,
          isLoggedIn: state.isLoggedIn,
          loginStatus: state.loginStatus,
          statusMessage: state.statusMessage,
          rememberMe: state.rememberMe,
          autoLogin: state.autoLogin,
          userId: state.userId,
          recoveryPhase: state.recoveryPhase,
          isSecurityCodeStage: state.isSecurityCodeStage,
        ),
      ),
    );
    if (session.isSecurityCodeStage && !_securityCodeDialogOpen) {
      _securityCodeDialogOpen = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_showSecurityCodeDialog());
        }
      });
    }
    final userId = session.userId;
    final holdBackdrop = _attendanceHold.needsKeyboard
        ? _attendanceHold.resolveKeyboard(
            MediaQuery.viewInsetsOf(context).bottom,
          )
        : false;
    _ensureCampusServicesPrefetch();
    final attendance = ref.watch(attendanceProvider);
    final history = userId == null
        ? null
        : ref.watch(attendanceHistoryProvider(userId));
    final attendanceLayoutKey = (
      (
        session.isLoading,
        session.isLoggedIn,
        session.loginStatus,
        session.statusMessage,
        session.rememberMe,
        session.autoLogin,
        session.userId,
        session.recoveryPhase,
      ),
      (
        attendance.currentLecture,
        attendance.phase,
        attendance.hasCheckedLecture,
        attendance.error,
        attendance.sessionExpired,
        attendance.submissionResult,
      ),
      _loginError,
      history,
      // 위치 문구가 바뀌면 출결 카드의 높이를 다시 잰다.
      ref.watch(locationReadingProvider),
    );

    final presentation = _attendanceHold.resolve(
      HomeAttendancePresentation(
        isLoggedIn: session.isLoggedIn,
        recovering:
            _initializingSession ||
            (session.isLoading &&
                session.loginStatus != LoginStatus.loggingIn &&
                session.loginStatus != LoginStatus.verifyingSecurityCode),
        userId: userId,
        recoveryPhase: session.recoveryPhase,
        sessionLoading: session.isLoading,
        attendance: attendance,
        history: history,
      ),
    );
    // Android only, and only once there is an account to show.
    final studentCard = isStudentCardSupported && session.isLoggedIn
        ? _buildStudentCardButton(context, session.isLoading)
        : null;
    return Title(
      title: '${_primaryService.title} · 홍익인간',
      color: Theme.of(context).colorScheme.primary,
      child: HomeInstallHost(
        onShowVersionInfo: _showVersionInfo,
        builder: (context, showAppInfo, installOverlay) => HomePageLayout(
          presentation: presentation,
          holdBackdrop: holdBackdrop,
          attendanceLayoutKey: attendanceLayoutKey,
          primaryService: _primaryService,
          onPrimaryChanged: _onPrimaryChanged,
          onShowAppInfo: showAppInfo,
          studentCard: studentCard,
          installOverlay: installOverlay,
          detailBuilder:
              (
                context,
                service,
                isPrimary,
                animateLayout,
                onContentSizeChanged,
              ) => _buildServiceDetail(
                service,
                isPrimary,
                presentation,
                animateLayout,
                onContentSizeChanged,
                studentCard,
              ),
        ),
      ),
    );
  }

  Future<void> _openStudentCard(BuildContext context) async {
    final userId =
        ref.read(sessionControllerProvider).userId ?? _idController.text;
    await showStudentCardModal(context, userId);
    if (!mounted) return;
    final session = ref.read(sessionControllerProvider);
    if (session.isLoggedIn &&
        session.userId?.toUpperCase() == userId.toUpperCase()) {
      unawaited(ref.read(seatAssignmentProvider.notifier).checkAfterQrClosed());
    }
  }

  Widget _buildStudentCardButton(BuildContext context, bool isBusy) =>
      PressScale(
        child: FilledButton.icon(
          key: const ValueKey('student-card-button'),
          style: tonalButtonStyle(context),
          onPressed: isBusy ? null : () => unawaited(_openStudentCard(context)),
          icon: const Icon(Icons.qr_code_2_rounded, size: 22),
          label: const Text('학생증 QR'),
        ),
      );

  Widget _buildServiceDetail(
    HomeService service,
    bool isPrimary,
    HomeAttendancePresentation presentation,
    bool animateLayout,
    VoidCallback onContentSizeChanged,
    Widget? studentCard,
  ) => switch (service) {
    HomeService.attendance => HomeAttendancePanel(
      presentation: presentation,
      initializingSession: _initializingSession,
      animateLayout: animateLayout,
      onInteractionChanged: _onAttendanceInteractionChanged,
      onContentSizeChanged: onContentSizeChanged,
      studentCard: studentCard,
      sessionContentBuilder: _buildSessionContent,
      loginStatus: HomeLoginStatus(
        error: _loginError,
        initializing: _initializingSession,
      ),
      showLoginSubtitle:
          _loginError == null &&
          switch (ref.read(sessionControllerProvider).loginStatus) {
            LoginStatus.failed ||
            LoginStatus.expired ||
            LoginStatus.verificationFailed => false,
            _ => true,
          },
    ),
    HomeService.seat => HomeSeatPanel(isPrimary: isPrimary),
    HomeService.menu => const HomeMenuPanel(),
  };

  void _onPrimaryChanged(HomeService service) {
    if (service == _primaryService) return;
    AppHaptics.instance.cancel();
    setState(() => _primaryService = service);
    switch (service) {
      case HomeService.attendance:
        _scheduleLoginPagePreparation();
        break;
      case HomeService.seat:
        unawaited(
          ref.read(seatControllerProvider.notifier).fetchSelectedStatus(),
        );
        break;
      case HomeService.menu:
        unawaited(
          ref.read(cafeteriaMenuControllerProvider.notifier).fetchMenus(),
        );
        break;
    }
  }

  Widget _buildSessionContent(bool isLoggedIn) {
    return KeyedSubtree(
      key: ValueKey(isLoggedIn),
      child: isLoggedIn
          ? _buildStudentDashboard()
          : HomeLoginPanel(
              idController: _idController,
              pwController: _pwController,
              error: _loginError,
              onLogin: () async {
                await _login();
              },
            ),
    );
  }

  Widget _buildStudentDashboard() {
    return Consumer(
      builder: (context, ref, child) {
        final userId = ref.watch(
          sessionControllerProvider.select((state) => state.userId),
        );
        final periods = ref.watch(timetableProvider);
        return StudentDashboard(
          userId: userId ?? _idController.text,
          onTimetable: periods.isEmpty
              ? null
              : () => unawaited(
                  showTimetableSheet(
                    context,
                    periods,
                    ref.read(campusClockProvider)(),
                  ),
                ),
          onLogout: () => unawaited(_confirmLogout()),
        );
      },
    );
  }

  Future<void> _confirmLogout() async {
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppDialog(
        key: const ValueKey('logout-confirmation-dialog'),
        title: const Text('로그아웃할까요?'),
        content: const KeepWordsText('로그아웃하면 자동 로그인과 저장된 비밀번호도 함께 해제돼요.'),
        secondaryAction: OutlinedButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('취소'),
        ),
        action: FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('로그아웃'),
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    _pwController.clear();
    unawaited(ref.read(sessionControllerProvider.notifier).logout());
  }

  Future<LoginResult?> _login({String? securityCode}) async {
    if (ref.read(sessionControllerProvider).isLoading) return null;
    setState(() => _loginError = null);
    final result = await ref
        .read(sessionControllerProvider.notifier)
        .login(
          _idController.text,
          _pwController.text,
          securityCode: securityCode,
        );
    if (!mounted) return result;
    if (result.isFailure) {
      AppHaptics.instance.error();
    } else if (result.isSuccess) {
      _pwController.clear();
      AppHaptics.instance.complete();
    }
    if (result.isFailure && securityCode == null && mounted) {
      setState(() => _loginError = result.displayMessage);
    }
    return result;
  }

  Future<void> _showSecurityCodeDialog() async {
    if (!ref.read(sessionControllerProvider).isSecurityCodeStage) {
      _securityCodeDialogOpen = false;
      return;
    }
    try {
      await showAppDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (context) =>
            SecurityCodeDialog(onSubmit: (code) => _login(securityCode: code)),
      );
    } finally {
      _securityCodeDialogOpen = false;
      if (mounted) {
        ref
            .read(sessionControllerProvider.notifier)
            .invalidateSecurityCodeChallenge();
      }
    }
  }

  Future<void> _showVersionInfo() async {
    if (_versionDialogOpen) return;
    _versionDialogOpen = true;
    final container = ProviderScope.containerOf(context, listen: false);
    try {
      final closed = showAppDialog<void>(
        context: context,
        builder: (context) => UncontrolledProviderScope(
          container: container,
          child: Consumer(
            builder: (context, ref, child) => UpdateDialog(
              currentVersion: AppInfo.version,
              result: ref.watch(
                sessionControllerProvider.select((state) => state.updateCheck),
              ),
              onRetry: () => ref
                  .read(sessionControllerProvider.notifier)
                  .fetchUpdateInfo(userInitiated: true),
            ),
          ),
        ),
      );
      if (ref.read(sessionControllerProvider).updateCheck.status ==
          UpdateCheckStatus.idle) {
        unawaited(
          ref
              .read(sessionControllerProvider.notifier)
              .fetchUpdateInfo(userInitiated: true),
        );
      }
      await closed;
    } finally {
      _versionDialogOpen = false;
    }
  }
}
