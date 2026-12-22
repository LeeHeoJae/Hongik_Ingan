import 'dart:async';

import 'package:hongik_ingan/core/haptics/app_haptics.dart';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hongik_ingan/core/app_info.dart';
import 'package:hongik_ingan/core/logging/logger.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_dialog.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/features/attendance/application/attendance_controller.dart';
import 'package:hongik_ingan/features/attendance/application/attendance_history_provider.dart';
import 'package:hongik_ingan/features/attendance/presentation/location_status.dart';
import 'package:hongik_ingan/features/home/application/home_controller.dart';
import 'package:hongik_ingan/features/home/domain/login_result.dart';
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
import 'widgets/home_attendance_panel.dart';
import 'widgets/home_login_panel.dart';
import 'widgets/security_code_dialog.dart';
import 'home_splash_messages.dart';
import 'widgets/home_splash_brand.dart';
import 'widgets/home_splash_space.dart';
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
  int _splashMessageRevision = 0;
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
      final home = ref.read(homeControllerProvider);
      if (home.isLoggedIn ||
          home.isLoading ||
          home.isSecurityCodeStage ||
          home.loginStatus == LoginStatus.failed) {
        return;
      }
      unawaited(
        ref
            .read(homeControllerProvider.notifier)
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
    final controller = ref.read(homeControllerProvider.notifier);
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
      if (mounted && ref.read(homeControllerProvider).isLoggedIn) {
        _pwController.clear();
      }
      return;
    }
    await controller.restoreInitialSession(
      _idController.text,
      _pwController.text,
    );
    if (mounted && ref.read(homeControllerProvider).isLoggedIn) {
      _pwController.clear();
    }
  }

  HomeAttendancePresentation _readAttendancePresentation() {
    final home = ref.read(homeControllerProvider);
    return HomeAttendancePresentation(
      isLoggedIn: home.isLoggedIn,
      recovering:
          _initializingSession ||
          (home.isLoading &&
              home.loginStatus != LoginStatus.loggingIn &&
              home.loginStatus != LoginStatus.verifyingSecurityCode),
      userId: home.userId,
      recoveryPhase: home.recoveryPhase,
      sessionLoading: home.isLoading,
      attendance: ref.read(attendanceProvider),
      history: home.userId == null
          ? null
          : ref.read(attendanceHistoryProvider(home.userId!)),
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
    final isLoggedIn = ref.read(homeControllerProvider).isLoggedIn;
    if (isLoggedIn) {
      unawaited(
        ref
            .read(homeControllerProvider.notifier)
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

  Future<void> _fetchSummaryMenu() {
    final now = ref.read(homeCampusTimeProvider);
    return ref
        .read(cafeteriaMenuControllerProvider.notifier)
        .fetchMenuForDate(
          MenuDateRange.initialSelectedDateFor(now),
          baseDate: now,
        );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(homeControllerProvider, (previous, next) {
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
          !ref.read(homeControllerProvider).isLoggedIn) {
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
      if (!_wasBackgrounded &&
          previous != null &&
          !MenuDateRange.isSameDate(previous, next)) {
        unawaited(_fetchSummaryMenu());
      }
    });
    final home = ref.watch(
      homeControllerProvider.select(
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
    if (home.isSecurityCodeStage && !_securityCodeDialogOpen) {
      _securityCodeDialogOpen = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_showSecurityCodeDialog());
        }
      });
    }
    final userId = home.userId;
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
        home.isLoading,
        home.isLoggedIn,
        home.loginStatus,
        home.statusMessage,
        home.rememberMe,
        home.autoLogin,
        home.userId,
        home.recoveryPhase,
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
        isLoggedIn: home.isLoggedIn,
        recovering:
            _initializingSession ||
            (home.isLoading &&
                home.loginStatus != LoginStatus.loggingIn &&
                home.loginStatus != LoginStatus.verifyingSecurityCode),
        userId: userId,
        recoveryPhase: home.recoveryPhase,
        sessionLoading: home.isLoading,
        attendance: attendance,
        history: history,
      ),
    );
    return HomeInstallHost(
      onShowVersionInfo: _showVersionInfo,
      builder: (context, showAppInfo, installOverlay) => HomePageLayout(
        presentation: presentation,
        holdBackdrop: holdBackdrop,
        attendanceLayoutKey: attendanceLayoutKey,
        primaryService: _primaryService,
        onPrimaryChanged: _onPrimaryChanged,
        header: _buildHeader(Theme.of(context).colorScheme, showAppInfo),
        footer: Column(
          mainAxisSize: MainAxisSize.min,
          children: [const LocationTracker(), _buildStudentCardFooter()],
        ),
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
            ),
      ),
    );
  }

  Widget _buildHeader(ColorScheme colorScheme, VoidCallback showAppInfo) {
    return Stack(
      key: const ValueKey('home-page-header'),
      clipBehavior: Clip.none,
      children: [
        Positioned(top: 0, right: 0, child: _buildInfoButton(showAppInfo)),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            HomeSplashObstacle(
              child: Semantics(
                label: '홍익인간 앱 로고',
                hint: '누르면 스플래시 문구를 바꾸고, 길게 누르면 문제 해결용 로그를 공유합니다',
                image: true,
                button: true,
                child: Material(
                  color: colorScheme.brightness == Brightness.light
                      ? AppColor.hkMidnightBlue
                      : colorScheme.primary,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    onTap: () => setState(() => _splashMessageRevision++),
                    onLongPress: shareLogFile,
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: Padding(
                        padding: const EdgeInsets.all(3),
                        child: Image.asset(
                          'assets/images/icon_foreground.png',
                          excludeFromSemantics: true,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Builder(
                builder: (context) => HomeSplashBrand(
                  messages: ref.watch(homeSplashMessagesProvider),
                  messageRevision: _splashMessageRevision,
                  hidden: MediaQuery.viewInsetsOf(context).bottom > 0,
                ),
              ),
            ),
            const SizedBox(width: 48, height: 48),
          ],
        ),
      ],
    );
  }

  // Paint below the splash; its IgnorePointer keeps this target clickable.
  Widget _buildInfoButton(VoidCallback showAppInfo) => SizedBox(
    width: 48,
    height: 48,
    child: IconButton(
      tooltip: '앱 정보 및 문제 해결',
      onPressed: showAppInfo,
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      // 새 버전이 있으면 앱 정보에서 확인하도록 점을 붙인다.
      icon: Consumer(
        builder: (context, ref, child) {
          final hasUpdate =
              !kIsWeb &&
              ref.watch(
                homeControllerProvider.select(
                  (state) =>
                      state.updateCheck.status == UpdateCheckStatus.available,
                ),
              );
          return Badge(
            key: const ValueKey('app-info-update-badge'),
            isLabelVisible: hasUpdate,
            smallSize: 8,
            backgroundColor: Theme.of(context)
                .extension<HongikPalette>()
                ?.success,
            child: Icon(
              Icons.info_outline_rounded,
              semanticLabel: hasUpdate ? '업데이트 가능' : null,
            ),
          );
        },
      ),
    ),
  );

  Widget _buildStudentCardFooter() {
    if (!isStudentCardSupported) return const SizedBox.shrink();
    return Consumer(
      builder: (context, ref, child) {
        final (isLoggedIn, userId, isBusy) = ref.watch(
          homeControllerProvider.select(
            (state) => (state.isLoggedIn, state.userId, state.isLoading),
          ),
        );
        final colorScheme = Theme.of(context).colorScheme;
        final palette =
            Theme.of(context).extension<HongikPalette>() ?? HongikPalette.light;
        // 로그인할 때 화면이 밀리지 않도록 로그아웃 상태에서도 자리를 유지한다.
        return Visibility(
          visible: isLoggedIn,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: Padding(
            padding: const EdgeInsets.only(top: 18),
            child: Center(
              child: TextButton.icon(
                key: const ValueKey('student-card-button'),
                onPressed: isBusy
                    ? null
                    : () => unawaited(
                        showStudentCardModal(
                          context,
                          userId ?? _idController.text,
                        ),
                      ),
                style: TextButton.styleFrom(
                  foregroundColor: colorScheme.onSurface,
                  backgroundColor: palette.cardSurfaceMuted,
                  minimumSize: const Size(44, 44),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.standard,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  shape: const StadiumBorder(),
                ),
                icon: const Icon(Icons.qr_code_2_rounded, size: 20),
                label: const Text('학생증 QR'),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildServiceDetail(
    HomeService service,
    bool isPrimary,
    HomeAttendancePresentation presentation,
    bool animateLayout,
    VoidCallback onContentSizeChanged,
  ) => switch (service) {
    HomeService.attendance => HomeAttendancePanel(
      presentation: presentation,
      initializingSession: _initializingSession,
      animateLayout: animateLayout,
      onInteractionChanged: _onAttendanceInteractionChanged,
      onContentSizeChanged: onContentSizeChanged,
      sessionContentBuilder: _buildSessionContent,
      loginStatus: HomeLoginStatus(
        error: _loginError,
        initializing: _initializingSession,
      ),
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
          homeControllerProvider.select((state) => state.userId),
        );
        return StudentDashboard(
          userId: userId ?? _idController.text,
          onLogout: () {
            _pwController.clear();
            unawaited(ref.read(homeControllerProvider.notifier).logout());
          },
        );
      },
    );
  }

  Future<LoginResult?> _login({String? securityCode}) async {
    if (ref.read(homeControllerProvider).isLoading) return null;
    setState(() => _loginError = null);
    final result = await ref
        .read(homeControllerProvider.notifier)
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
    if (!ref.read(homeControllerProvider).isSecurityCodeStage) {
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
            .read(homeControllerProvider.notifier)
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
                homeControllerProvider.select((state) => state.updateCheck),
              ),
              onRetry: () => ref
                  .read(homeControllerProvider.notifier)
                  .fetchUpdateInfo(userInitiated: true),
            ),
          ),
        ),
      );
      if (ref.read(homeControllerProvider).updateCheck.status ==
          UpdateCheckStatus.idle) {
        unawaited(
          ref
              .read(homeControllerProvider.notifier)
              .fetchUpdateInfo(userInitiated: true),
        );
      }
      await closed;
    } finally {
      _versionDialogOpen = false;
    }
  }
}
