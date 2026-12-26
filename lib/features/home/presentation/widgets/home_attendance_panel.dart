import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hongik_ingan/features/attendance/presentation/attendance_section.dart';
import 'package:hongik_ingan/features/attendance/presentation/attendance_body_motion.dart';
import 'package:hongik_ingan/features/attendance/presentation/attendance_records_view.dart';
import 'package:hongik_ingan/features/attendance/presentation/attendance_history_summary.dart';

import '../home_attendance_presentation.dart';
import '../layouts/home_service_workspace.dart';
import 'home_attendance_action_layout.dart';
import 'home_content_size_reporter.dart';
import 'home_attendance_density.dart';
import 'home_login_transition.dart';
import 'home_panel_heading.dart';

class HomeAttendancePanel extends StatefulWidget {
  const HomeAttendancePanel({
    super.key,
    required this.presentation,
    required this.initializingSession,
    required this.animateLayout,
    required this.onInteractionChanged,
    required this.onContentSizeChanged,
    required this.sessionContentBuilder,
    required this.loginStatus,
    this.showLoginSubtitle = true,
    this.studentCard,
  });

  final HomeAttendancePresentation presentation;
  final bool initializingSession;
  final bool animateLayout;
  final ValueChanged<bool> onInteractionChanged;
  final VoidCallback onContentSizeChanged;
  final Widget Function(bool isLoggedIn) sessionContentBuilder;
  final Widget loginStatus;

  /// 로그인 오류가 보일 때는 오류보다 먼저 읽히지 않게 숨긴다.
  final bool showLoginSubtitle;

  /// Shown under the action where the action has a column of its own.
  final Widget? studentCard;

  @override
  State<HomeAttendancePanel> createState() => _HomeAttendancePanelState();
}

class _HomeAttendancePanelState extends State<HomeAttendancePanel> {
  bool _loginFormWasPresented = false;
  double _headingHeight = 48;

  @override
  Widget build(BuildContext context) {
    final density = HomeAttendanceDensityScope.of(context);
    const loginSubtitle = '로그인하면 수업 정보를 자동으로 확인해요.';
    final presentation = widget.presentation;
    final hasAttendanceSession = presentation.isLoggedIn;
    final recovering = presentation.recovering;
    final userId = presentation.userId;
    final heldPresentation = presentation.held ? presentation.attendance : null;
    final showHistorySummary = presentation.showHistory;
    final historyWidth =
        MediaQuery.textScalerOf(context).scale(14) > 19 ||
            MediaQuery.sizeOf(context).width < 360
        ? 32.0
        : 104.0;
    final mobile = MediaQuery.sizeOf(context).width < 600;
    final historySnapshot = presentation.history;
    final historyKey = historySnapshot?.when(
      data: (records) => Object.hashAll(
        records
            .take(2)
            .map(
              (record) => Object.hash(
                record.id,
                record.lectureName,
                record.requestedAt,
                record.message,
                record.hasKnownResult,
              ),
            ),
      ),
      loading: () => 'loading',
      error: (_, _) => 'error',
    );
    final padding = homePanelPadding(context, density);
    if (!widget.initializingSession && !hasAttendanceSession) {
      _loginFormWasPresented = !recovering;
    }
    final content = hasAttendanceSession
        ? AttendanceSection(
            presentationState: heldPresentation,
            recoveryPhase: presentation.recoveryPhase,
            sessionLoading: presentation.sessionLoading,
            onInteractionChanged: widget.onInteractionChanged,
            lectureGap: density.itemGap,
            presentationBuilder: (presentation) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AttendanceMotionPart(
                  fade: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      widget.sessionContentBuilder(true),
                      const Divider(height: 1),
                      SizedBox(height: density.sectionGap),
                    ],
                  ),
                ),
                HomeAttendanceActionLayout(
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Preserve the status state while its description changes.
                      AttendanceMotionPart(
                        key: const ValueKey('attendance-motion-status'),
                        fade: false,
                        clip: false,
                        child: presentation.status,
                      ),
                      AttendanceMotionPart(
                        key: const ValueKey('attendance-motion-lecture'),
                        contentKey: presentation.lectureKey,
                        child: presentation.lecture,
                      ),
                    ],
                  ),
                  footer: AttendanceMotionPart(
                    key: const ValueKey('attendance-motion-history'),
                    contentKey: historyKey,
                    child: !showHistorySummary || userId == null
                        ? null
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SizedBox(height: density.sectionGap),
                              const Divider(height: 1),
                              AttendanceHistorySummary(
                                userId: userId,
                                historySnapshot: historySnapshot,
                                onRecordPressed: () => showAttendanceRecords(
                                  context,
                                  userId,
                                  initialTab: AttendanceRecordsTab.requests,
                                ),
                                recordGap: density.contentGap,
                              ),
                            ],
                          ),
                  ),
                  action: AttendanceMotionPart(
                    fade: false,
                    clip: false,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        presentation.action,
                        if (widget.studentCard case final card? when !mobile)
                          Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: card,
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          )
        : recovering
        ? ConstrainedBox(
            // Keep the recovering card visually balanced beside the wide layout.
            constraints: BoxConstraints(minHeight: mobile ? 0 : 114),
            child: Align(
              alignment: Alignment.center,
              child: HomeAttendanceActionLayout(
                content: widget.loginStatus,
                action: const ElevatedButton(
                  onPressed: null,
                  child: Text('로그인 확인 중'),
                ),
              ),
            ),
          )
        : widget.sessionContentBuilder(false);
    Widget buildPanel(Widget body, Animation<double> incoming) => Column(
      key: const ValueKey('home-attendance-main-content'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AttendanceMotionPart(
          fade: false,
          child: Padding(
            padding: padding.copyWith(bottom: density.headingGap / 2),
            child: HomeContentSizeReporter(
              onSize: (size) {
                if (!mounted || (_headingHeight - size.height).abs() < 0.5) {
                  return;
                }
                widget.onContentSizeChanged();
                setState(() => _headingHeight = size.height);
              },
              child: HomePanelHeading(
                service: HomeService.attendance,
                title: '전자출결',
                trailing: hasAttendanceSession
                    ? const AttendanceRecordsButton()
                    : null,
                trailingWidth: historyWidth,
                subtitle:
                    hasAttendanceSession ||
                        recovering ||
                        !widget.showLoginSubtitle
                    ? null
                    : loginSubtitle,
                transition: incoming,
              ),
            ),
          ),
        ),
        SizedBox(height: density.headingGap / 2),
        Padding(
          padding: padding.copyWith(top: 0),
          child: KeyedSubtree(
            key: const ValueKey('home-attendance-body'),
            child: body,
          ),
        ),
      ],
    );
    return HomeLoginTransition(
      isLoggedIn: hasAttendanceSession,
      animateLogin: _loginFormWasPresented,
      bottomAligned: mobile,
      child: content,
      frameBuilder: (context, body, incoming) => HomeAttendanceActionScope(
        bodyTop: padding.top + _headingHeight + density.headingGap,
        bottomPadding: padding.bottom,
        child: AttendanceBodyMotion(
          enabled: widget.animateLayout,
          bottomAligned: mobile,
          child: buildPanel(body, incoming),
        ),
      ),
    );
  }
}
