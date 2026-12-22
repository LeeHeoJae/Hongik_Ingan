import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hongik_ingan/core/presentation/app_motion.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/features/attendance/domain/class_period.dart';
import 'package:hongik_ingan/features/attendance/presentation/class_schedule_text.dart';
import 'package:hongik_ingan/features/seat/application/seat_assignment_provider.dart';

import 'home_service_effects.dart';
import 'home_workspace_geometry.dart';

import '../widgets/home_content_size_reporter.dart';
import '../widgets/home_attendance_action_layout.dart';
import '../widgets/home_attendance_density.dart';
import '../widgets/home_header.dart';

part 'home_service_summary.dart';
part 'home_service_types.dart';

class HomeServiceWorkspace extends ConsumerStatefulWidget {
  const HomeServiceWorkspace({
    super.key,
    required this.viewportHeight,
    required this.detailBuilder,
    required this.summaryBuilder,
    required this.headerBuilder,
    this.mobile = false,
    this.compactHeader = false,
    this.studentCard,
    this.onPrimaryChanged,
    this.onContentSizeChanged,
    this.attentionScope,
    this.attendanceLayoutKey,
    this.attendanceHeightReduction,
    this.animateLayout = true,
    this.holdLayout = false,
  });

  /// Height of the page. A taller arrangement scrolls with it.
  final double viewportHeight;
  final HomeServiceDetailBuilder detailBuilder;
  final HomeServiceSummaryBuilder summaryBuilder;
  final HomeHeaderBuilder headerBuilder;

  /// Stacks the cards near the thumb instead of below a centered header.
  final bool mobile;
  final bool compactHeader;

  /// Button right below the main card, on phones only.
  final Widget? studentCard;
  final ValueChanged<HomeService>? onPrimaryChanged;
  final VoidCallback? onContentSizeChanged;
  final String? attentionScope;
  final Object? attendanceLayoutKey;
  final double Function(HomeAttendanceDensity)? attendanceHeightReduction;
  final bool animateLayout;
  final bool holdLayout;

  double _attendanceReduction(HomeAttendanceDensity density) =>
      attendanceHeightReduction?.call(density) ?? density.heightReduction;

  @override
  ConsumerState<HomeServiceWorkspace> createState() =>
      _HomeServiceWorkspaceState();
}

class _HomeServiceWorkspaceState extends ConsumerState<HomeServiceWorkspace> {
  bool _awaitingAttendanceMeasurement = false;
  HomeWorkspaceGeometry? _geometry;
  (Size, double, bool)? _geometryViewport;
  final Map<HomeService, double> _contentHeights = {};
  final Map<HomeService, double> _summaryHeights = {};
  final List<HomeService> _slots = [
    HomeService.seat,
    HomeService.attendance,
    HomeService.menu,
  ];

  /// Tallest menu or seat list since its card was opened. The page is laid out
  /// for it, so another day or building only moves the card's lower edge.
  double? _tallestDetail;

  // Keep the incoming primary surface above cards crossing its path.
  Iterable<HomeService> get _paintOrder sync* {
    for (final service in HomeService.values) {
      if (service != _slots[1]) yield service;
    }
    yield _slots[1];
  }

  final Map<HomeService, FocusNode> _detailFocusNodes = {
    for (final service in HomeService.values)
      service: FocusNode(debugLabel: '${service.name} detail'),
  };

  @override
  void didUpdateWidget(covariant HomeServiceWorkspace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.attendanceLayoutKey != oldWidget.attendanceLayoutKey) {
      _awaitingAttendanceMeasurement = true;
    }
  }

  @override
  void dispose() {
    for (final node in _detailFocusNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  void _promote(HomeService service) {
    final selectedSlot = _slots.indexOf(service);
    if (selectedSlot == 1) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _slots[selectedSlot] = _slots[1];
      _slots[1] = service;
      _tallestDetail = null;
    });
    widget.onPrimaryChanged?.call(service);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _detailFocusNodes[service]?.requestFocus();
    });
  }

  void _reportContent(HomeService service, double height) {
    if (!mounted) return;
    final awaited =
        service == HomeService.attendance && _awaitingAttendanceMeasurement;
    final changed = ((_contentHeights[service] ?? -1) - height).abs() >= 0.5;
    if (!awaited && !changed) return;
    setState(() {
      _contentHeights[service] = height;
      if (service == HomeService.attendance) {
        _awaitingAttendanceMeasurement = false;
        // A held backdrop still has to show the presentation it holds.
        if (widget.holdLayout && changed) _geometry = null;
      }
    });
    if (changed) widget.onContentSizeChanged?.call();
  }

  void _reportSummary(HomeService service, double height) {
    if (!mounted || ((_summaryHeights[service] ?? -1) - height).abs() < 0.5) {
      return;
    }
    setState(() => _summaryHeights[service] = height);
    widget.onContentSizeChanged?.call();
  }

  HomeWorkspaceGeometry _resolveGeometry(
    WidgetRef ref,
    double width,
    TextScaler scaler,
  ) {
    final textScale = scaler.scale(14) / 14;
    final primary = _slots[1];
    final attendanceIsPrimary = primary == HomeService.attendance;
    final measured = _contentHeights[primary];
    var mainHeight = measured ?? 280.0;
    if (!attendanceIsPrimary && measured != null) {
      mainHeight = _tallestDetail = math.max(_tallestDetail ?? 0, measured);
    }
    if (widget.mobile) {
      final auxWidth = (width - 12) / 2;
      final hasWarning = [
        _slots[0],
        _slots[2],
      ].any((service) => widget.summaryBuilder(service, ref).warning != null);
      double summaryHeight(bool mini) => _SummaryContent.heightFor(
        scaler,
        auxWidth,
        mini: mini,
        hasWarning: hasWarning,
      );
      final geometry = HomeWorkspaceGeometry.mobile(
        width: width,
        viewportHeight: widget.viewportHeight,
        mainHeight: mainHeight,
        attendanceIsPrimary: attendanceIsPrimary,
        textScale: textScale,
        summaryHeight: summaryHeight(false),
        miniSummaryHeight: summaryHeight(true),
        studentCardHeight: widget.studentCard == null
            ? 0
            : math.max(52, scaler.scale(17) * 1.4 + 16),
        compactHeader: widget.compactHeader,
        attendanceHeightReduction: widget.attendanceHeightReduction,
      );
      return attendanceIsPrimary
          ? geometry
          : geometry.withMainHeight(measured ?? mainHeight);
    }
    final geometry = HomeWorkspaceGeometry.large(
      width: width,
      viewportHeight: widget.viewportHeight,
      mainHeight: mainHeight,
      attendanceIsPrimary: attendanceIsPrimary,
      textScale: textScale,
      firstSummaryHeight: _summaryHeights[_slots[0]] ?? 200,
      secondSummaryHeight: _summaryHeights[_slots[2]] ?? 200,
      compactHeader: widget.compactHeader,
    );
    return attendanceIsPrimary
        ? geometry
        : geometry.withMainHeight(measured ?? mainHeight);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(openMySeatRequestProvider, (previous, next) {
      if (previous != next && next > 0) {
        _promote(HomeService.seat);
      }
    });
    final scaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, constraints) => Consumer(
        builder: (context, ref, _) =>
            _buildWorkspace(context, ref, constraints.maxWidth, scaler),
      ),
    );
  }

  Widget _buildWorkspace(
    BuildContext context,
    WidgetRef ref,
    double width,
    TextScaler scaler,
  ) {
    // Wait for the incoming content's natural size before starting a new
    // transition. A stale size must not become an intermediate animation target.
    final viewport = (
      // Unlike the viewport height, this ignores the keyboard of a dialog.
      Size(width, MediaQuery.sizeOf(context).height),
      scaler.scale(14),
      widget.mobile,
    );
    if ((!widget.holdLayout && !_awaitingAttendanceMeasurement) ||
        _geometry == null ||
        _geometryViewport != viewport) {
      if (_geometryViewport != viewport) _tallestDetail = null;
      _geometryViewport = viewport;
      _geometry = _resolveGeometry(ref, width, scaler);
    }
    final geometry = _geometry!;
    final duration =
        !widget.animateLayout || MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : AppMotion.layoutDuration;
    final studentCard = widget.studentCard;
    final studentCardRect = geometry.studentCard;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: geometry.height),
      duration: duration,
      curve: Curves.easeInOutCubic,
      builder: (context, animatedHeight, child) =>
          SizedBox(height: animatedHeight, child: child),
      child: FocusTraversalGroup(
        policy: OrderedTraversalPolicy(),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // Cards trading places pass over the button, not under it.
            if (studentCard != null && studentCardRect != null)
              AnimatedPositioned.fromRect(
                key: const ValueKey('home-student-card'),
                duration: duration,
                curve: Curves.easeInOutCubic,
                rect: studentCardRect,
                child: _ordered(0.5, studentCard),
              ),
            for (final service in _paintOrder)
              _buildPositionedService(
                context: context,
                service: service,
                geometry: geometry,
                duration: duration,
              ),
            // Paint splash overflow above card surfaces.
            AnimatedPositioned(
              key: const ValueKey('home-header-position'),
              duration: duration,
              curve: Curves.easeInOutCubic,
              left: 0,
              right: 0,
              top: geometry.headerTop,
              child: _ordered(
                -1,
                HomeAnimatedHeader(
                  metrics: geometry.header,
                  duration: duration,
                  builder: widget.headerBuilder,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _ordered(double order, Widget child) => FocusTraversalOrder(
    order: NumericFocusOrder(order),
    child: Semantics(sortKey: OrdinalSortKey(order), child: child),
  );

  Widget _buildPositionedService({
    required BuildContext context,
    required HomeService service,
    required HomeWorkspaceGeometry geometry,
    required Duration duration,
  }) {
    final slot = _slots.indexOf(service);
    final isPrimary = slot == 1;
    final attendance = service == HomeService.attendance;
    // The phone card grows upward, away from the action under the thumb.
    final bottomAnchored = widget.mobile && attendance;
    final density = attendance
        ? geometry.density
        : HomeAttendanceDensity.regular;
    final detail = HomeContentSizeReporter(
      measurementKey: attendance ? widget.attendanceLayoutKey : null,
      // Compare every density against the same natural height to avoid
      // fit oscillation.
      onSize: (size) => _reportContent(
        service,
        size.height + (attendance ? widget._attendanceReduction(density) : 0),
      ),
      child: HomeAttendanceDensityScope(
        density: density,
        child: widget.detailBuilder(service, isPrimary),
      ),
    );
    return AnimatedPositioned.fromRect(
      key: ValueKey(service),
      duration: duration,
      curve: Curves.easeInOutCubic,
      rect: isPrimary
          ? geometry.main
          : slot == 0
          ? geometry.first
          : geometry.second,
      child: _ordered(
        isPrimary
            ? 0
            : slot == 0
            ? 1
            : 2,
        Consumer(
          builder: (context, ref, child) => HomeServiceAttentionSurface(
            serviceName: service.name,
            attentionKey: widget.summaryBuilder(service, ref).attentionKey,
            attentionScope: widget.attentionScope,
            isPrimary: isPrimary,
            child: LayoutBuilder(
              builder: (context, constraints) => HomeAttendanceCardScope(
                height: constraints.maxHeight,
                child: child!,
              ),
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                left: 0,
                top: bottomAnchored ? null : 0,
                right: 0,
                bottom: bottomAnchored ? 0 : null,
                child: HomeServiceContentLayer(
                  key: ValueKey('home-service-${service.name}-detail-layer'),
                  visible: isPrimary,
                  duration: duration,
                  contentSize: geometry.main.size,
                  child: SizedBox.fromSize(
                    size: geometry.main.size,
                    child: TickerMode(
                      enabled: isPrimary,
                      child: Focus(
                        key: ValueKey(
                          'home-service-${service.name}-detail-focus',
                        ),
                        focusNode: _detailFocusNodes[service],
                        skipTraversal: true,
                        includeSemantics: false,
                        child: attendance
                            ? OverflowBox(
                                alignment: bottomAnchored
                                    ? Alignment.bottomLeft
                                    : Alignment.topLeft,
                                minHeight: 0,
                                maxHeight: double.infinity,
                                child: detail,
                              )
                            : SingleChildScrollView(
                                key: PageStorageKey(
                                  'home-detail-${service.name}',
                                ),
                                primary: false,
                                keyboardDismissBehavior:
                                    ScrollViewKeyboardDismissBehavior.onDrag,
                                child: detail,
                              ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: HomeServiceContentLayer(
                  key: ValueKey('home-service-${service.name}-summary-layer'),
                  visible: !isPrimary,
                  duration: duration,
                  child: _buildSummary(
                    service,
                    slot == 2 ? geometry.second.size : geometry.first.size,
                    geometry.miniSummaries,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSummary(HomeService service, Size size, bool mini) => Consumer(
    builder: (context, ref, child) {
      final data = widget.summaryBuilder(service, ref);
      final summary = _SummaryContent(
        service: service,
        data: data,
        compact: widget.mobile,
        mini: mini,
      );
      return Semantics(
        button: true,
        liveRegion: data.attentionKey != null,
        label: [
          service.title,
          if (data.eyebrow != null) data.eyebrow!,
          data.status,
          if (data.leadingMenuIndex != null)
            '${data.leadingMenuIndex == 0 ? 'A안' : 'B안'} 투표 수 우세',
          if (data.secondary != null) data.secondary!,
          if (data.warning != null) data.warning!,
          '주 영역으로 이동',
        ].join(', '),
        onTap: () => _promote(service),
        child: InkWell(
          onTap: () => _promote(service),
          enableFeedback: false,
          child: ExcludeSemantics(
            child: widget.mobile
                ? OverflowBox(
                    alignment: Alignment.topLeft,
                    minWidth: size.width,
                    maxWidth: size.width,
                    minHeight: size.height,
                    maxHeight: size.height,
                    child: summary,
                  )
                : OverflowBox(
                    alignment: Alignment.topLeft,
                    minWidth: size.width,
                    maxWidth: size.width,
                    minHeight: 0,
                    maxHeight: double.infinity,
                    // Measure at the final auxiliary width, including while
                    // offstage. Intermediate animation widths must not
                    // retarget the transition.
                    child: HomeContentSizeReporter(
                      measurementKey: size.width,
                      onSize: (size) => _reportSummary(service, size.height),
                      child: summary,
                    ),
                  ),
          ),
        ),
      );
    },
  );
}
