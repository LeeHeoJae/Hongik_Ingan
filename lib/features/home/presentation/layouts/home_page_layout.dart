import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hongik_ingan/core/time/campus_clock.dart';
import 'package:hongik_ingan/features/attendance/debug/debug_tools.dart';
import 'package:hongik_ingan/features/cafeteria_menu/application/meal_choice_controller.dart';
import 'package:hongik_ingan/features/attendance/presentation/attendance_auto_refresh.dart';
import 'package:hongik_ingan/features/attendance/presentation/location_status.dart';
import 'package:hongik_ingan/features/seat/application/seat_controller.dart';
import 'package:hongik_ingan/features/seat/domain/seat.dart';
import 'package:hongik_ingan/features/seat/presentation/seat_auto_refresh.dart';

import '../home_attendance_presentation.dart';
import '../home_service_summary_provider.dart';
import '../widgets/home_campus_summary.dart';
import '../widgets/home_splash_space.dart';
import '../widgets/login_form.dart';
import 'home_service_workspace.dart';
import 'home_workspace_geometry.dart';
import '../widgets/home_header.dart';

typedef HomePageDetailBuilder = Widget Function(
  BuildContext context,
  HomeService service,
  bool isPrimary,
  bool animateLayout,
  VoidCallback onContentSizeChanged,
);

/// Owns page geometry and motion; service panels own their displayed content.
class HomePageLayout extends ConsumerStatefulWidget {
  const HomePageLayout({
    super.key,
    required this.presentation,
    required this.holdBackdrop,
    required this.attendanceLayoutKey,
    required this.primaryService,
    required this.onPrimaryChanged,
    required this.onShowAppInfo,
    required this.studentCard,
    required this.installOverlay,
    required this.detailBuilder,
  });

  final HomeAttendancePresentation presentation;
  final bool holdBackdrop;
  final Object attendanceLayoutKey;
  final HomeService primaryService;
  final ValueChanged<HomeService> onPrimaryChanged;
  final VoidCallback onShowAppInfo;
  final Widget? studentCard;
  final Widget installOverlay;
  final HomePageDetailBuilder detailBuilder;

  @override
  ConsumerState<HomePageLayout> createState() => _HomePageLayoutState();
}

class _HomePageLayoutState extends ConsumerState<HomePageLayout> {
  final GlobalKey _serviceWorkspaceKey = GlobalKey();
  double _previousKeyboardInset = 0;
  bool _keyboardResizing = false;
  Size? _previousViewportSize;
  bool _viewportResizing = false;
  int _viewportResizeGeneration = 0;
  int _viewportLayoutRevision = 0;
  bool get _layoutResizing => _keyboardResizing || _viewportResizing;
  Timer? _keyboardSettleTimer;

  @override
  void dispose() {
    _keyboardSettleTimer?.cancel();
    super.dispose();
  }

  void _resumeViewportMotion(int generation, int revision) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || generation != _viewportResizeGeneration) return;
      if (revision != _viewportLayoutRevision) {
        _resumeViewportMotion(generation, _viewportLayoutRevision);
      } else {
        setState(() => _viewportResizing = false);
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) {
    final viewportSize = MediaQuery.sizeOf(context);
    if (_previousViewportSize != viewportSize) {
      final hadViewport = _previousViewportSize != null;
      _previousViewportSize = viewportSize;
      if (hadViewport) {
        _viewportResizing = true;
        final generation = ++_viewportResizeGeneration;
        final revision = _viewportLayoutRevision;
        // Observe a full frame of natural-size reporting before resuming.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || generation != _viewportResizeGeneration) return;
          _resumeViewportMotion(generation, revision);
        });
      }
    }
    final rawKeyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final keyboardInset = widget.holdBackdrop ? 0.0 : rawKeyboardInset;
    final keyboardIsVisible = keyboardInset > 0;
    if (_previousKeyboardInset != keyboardInset) {
      _previousKeyboardInset = keyboardInset;
      _keyboardResizing = true;
      _keyboardSettleTimer?.cancel();
      _keyboardSettleTimer = Timer(const Duration(milliseconds: 100), () {
        if (mounted) setState(() => _keyboardResizing = false);
      });
    }
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: widget.holdBackdrop
          ? media.copyWith(
              viewInsets: EdgeInsets.zero,
              padding: media.padding.copyWith(bottom: media.viewPadding.bottom),
            )
          : media,
      child: Scaffold(
        resizeToAvoidBottomInset: !widget.holdBackdrop,
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: SafeArea(
          child: HomeSplashSpace(
            child: Stack(
              children: [
                const LocationTracker(),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final mobile = constraints.maxWidth < 600;
                    final horizontalPadding = !mobile
                        ? 28.0
                        : constraints.maxWidth < 360
                        ? 12.0
                        : 16.0;
                    final page = SingleChildScrollView(
                      key: const ValueKey('home-page-scroll'),
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: EdgeInsets.symmetric(
                        horizontal: horizontalPadding,
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: HomeWorkspaceGeometry.maximumWidthFor(
                              constraints.maxWidth - horizontalPadding * 2,
                            ),
                          ),
                          child: _buildWorkspace(
                            constraints.maxHeight,
                            mobile: mobile,
                            keyboardIsVisible: keyboardIsVisible,
                          ),
                        ),
                      ),
                    );
                    return NotificationListener<ScrollMetricsNotification>(
                      onNotification: LoginForm.handleScrollMetrics,
                      child: page,
                    );
                  },
                ),
                if (kDebugMode)
                  const Positioned(
                    right: 16,
                    bottom: 16,
                    child: DebugTools(key: ValueKey('home-debug-tools')),
                  ),
                Positioned.fill(child: widget.installOverlay),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWorkspace(
    double viewportHeight, {
    required bool mobile,
    required bool keyboardIsVisible,
  }) => SeatAutoRefresh(
    enabled: widget.primaryService != HomeService.seat,
    onRefresh: () => ref
        .read(seatControllerProvider.notifier)
        .fetchStatusForLocation(SeatLocation.tBuilding),
    child: AttendanceAutoRefresh(
      child: HomeServiceWorkspace(
        key: _serviceWorkspaceKey,
        attentionScope: widget.presentation.isLoggedIn
            ? widget.presentation.userId
            : null,
        viewportHeight: viewportHeight,
        mobile: mobile,
        compactHeader: keyboardIsVisible,
        studentCard: mobile ? widget.studentCard : null,
        attendanceHeightReduction: widget.presentation.heightReduction,
        animateLayout: !_layoutResizing,
        holdLayout: widget.holdBackdrop,
        attendanceLayoutKey: widget.attendanceLayoutKey,
        // Resizing must settle on the new natural heights before moving again.
        onContentSizeChanged: () => _viewportLayoutRevision++,
        detailBuilder: (service, isPrimary) => widget.detailBuilder(
          context,
          service,
          isPrimary,
          service == HomeService.attendance && !_layoutResizing,
          () => _viewportLayoutRevision++,
        ),
        summaryBuilder: _buildServiceSummary,
        onPrimaryChanged: widget.onPrimaryChanged,
        headerBuilder: (metrics) => HomeHeader(
          metrics: metrics,
          centered: !mobile,
          onShowAppInfo: widget.onShowAppInfo,
        ),
      ),
    ),
  );

  HomeServiceSummaryData _buildServiceSummary(
    HomeService service,
    WidgetRef summaryRef,
  ) {
    final summary = summaryRef.watch(homeServiceSummaryProvider(service));
    if (service == HomeService.menu &&
        widget.primaryService != HomeService.menu &&
        TickerMode.valuesOf(summaryRef.context).enabled &&
        summary.hasMenuChoices) {
      final now = summaryRef.watch(homeCampusTimeProvider);
      summaryRef.watch(activeMealChoiceProvider(campusDateKey(now)));
    }
    return summary;
  }
}
