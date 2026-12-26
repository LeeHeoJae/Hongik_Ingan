import 'dart:async';

import 'package:hongik_ingan/features/attendance/application/timetable_provider.dart';
import 'package:hongik_ingan/features/attendance/domain/class_period.dart';
import 'package:hongik_ingan/core/time/campus_clock.dart';
import 'package:hongik_ingan/core/haptics/app_haptics.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_animated_switcher.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_dialog.dart';
import 'package:hongik_ingan/core/presentation/widgets/keep_words_text.dart';
import 'package:hongik_ingan/features/attendance/application/attendance_controller.dart';
import 'package:hongik_ingan/features/attendance/application/attendance_location_service.dart';
import 'package:hongik_ingan/features/attendance/domain/attendance_submission_result.dart';
import 'package:hongik_ingan/features/attendance/domain/lecture.dart';
import 'package:hongik_ingan/features/attendance/presentation/location_permission_dialog.dart';
import 'package:hongik_ingan/features/attendance/presentation/location_status.dart';
import 'package:hongik_ingan/features/home/application/home_controller.dart';
import 'package:hongik_ingan/features/home/domain/session_recovery_result.dart';

import 'attendance_auto_refresh.dart';
import 'attendance_code_form.dart';
import 'attendance_dialog_state.dart';
import 'attendance_status_message.dart';
import 'timetable_sheet.dart';

class AttendancePresentation {
  const AttendancePresentation({
    required this.lecture,
    required this.lectureKey,
    required this.status,
    required this.action,
  });

  final Widget? lecture;
  final Object? lectureKey;
  final AttendanceStatusMessage status;
  final Widget action;
}

/// 홈 전자출결 영역
///
/// 출결 화면과 사용자 동작을 담당한다.
class AttendanceSection extends ConsumerStatefulWidget {
  const AttendanceSection({
    super.key,
    this.layoutBuilder,
    this.presentationBuilder,
    this.lectureGap = 4,
    this.onInteractionChanged,
    this.presentationState,
    this.recoveryPhase = SessionRecoveryPhase.idle,
    this.sessionLoading = false,
  });

  final Widget Function(Widget content, Widget action)? layoutBuilder;
  final Widget Function(AttendancePresentation presentation)?
  presentationBuilder;
  final double lectureGap;
  final ValueChanged<bool>? onInteractionChanged;
  final AttendanceState? presentationState;
  final SessionRecoveryPhase recoveryPhase;
  final bool sessionLoading;
  @override
  ConsumerState<AttendanceSection> createState() => _AttendanceSectionState();
}

class _AttendanceSectionState extends ConsumerState<AttendanceSection> {
  Completer<String?>? _codeRequest;
  DialogRoute<String>? _codeRoute;
  DialogRoute<void>? _flowRoute;
  ValueNotifier<AttendanceDialogState>? _flow;
  String? _interactionError;
  int _backdropHolds = 0;
  Future<void>? _flowExit;

  void _holdBackdrop() {
    if (_backdropHolds++ == 0) widget.onInteractionChanged?.call(true);
  }

  void _releaseBackdrop() {
    if (_backdropHolds > 0 && --_backdropHolds == 0) {
      widget.onInteractionChanged?.call(false);
    }
  }

  @override
  void dispose() {
    _codeRequest?.complete(null);
    _codeRequest = null;
    final route = _codeRoute;
    final resultRoute = _flowRoute;
    final releaseBackdrop = _backdropHolds > 0
        ? widget.onInteractionChanged
        : null;
    _codeRoute = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      releaseBackdrop?.call(false);
      if (route?.navigator?.mounted == true && route!.isActive) {
        route.navigator!.removeRoute(route);
      }
      if (resultRoute?.navigator?.mounted == true && resultRoute!.isActive) {
        resultRoute.navigator!.removeRoute(resultRoute);
      }
    });
    super.dispose();
  }

  void _finishCodeEntry(String? code) {
    final request = _codeRequest;
    if (request == null) return;
    _codeRequest = null;
    final route = _codeRoute;
    _codeRoute = null;
    if (route?.navigator?.mounted == true && route!.isActive) {
      route.navigator!.removeRoute(route);
    }
    request.complete(code);
  }

  Future<String?> _requestAttendanceDialog(
    BuildContext context,
    WidgetBuilder builder,
  ) {
    if (!context.mounted) return Future.value(null);
    final request = Completer<String?>();
    _codeRequest = request;
    final route = createAppDialogRoute<String>(
      context: context,
      builder: builder,
      barrierDismissible: false,
    );
    _codeRoute = route;
    _holdBackdrop();
    final exit = route.completed.then((_) {
      if (mounted) _releaseBackdrop();
    });
    unawaited(
      Navigator.of(context, rootNavigator: true).push(route).then((code) {
        if (identical(_codeRequest, request)) _finishCodeEntry(code);
      }),
    );
    // Keep the retry confirmation's backdrop until its exit has finished.
    return request.future.then((value) async {
      await exit;
      return value;
    });
  }

  Future<String?> _requestFlowCode(
    BuildContext context,
    Lecture lecture,
    VoidCallback onRetry,
  ) {
    final request = Completer<String?>();
    _codeRequest = request;
    if (_flow != null && _flowRoute?.isActive == true) {
      _flow!.value = const AttendanceDialogState.input();
      return request.future;
    }
    final flow = ValueNotifier(const AttendanceDialogState.input());
    _flow = flow;
    final route = AttendanceCodeRoute<void>(
      context: context,
      builder: (dialogContext) => AttendanceCodeDialog(
        lecture: lecture,
        flow: flow,
        onSubmit: (code) {
          final activeRequest = _codeRequest;
          if (activeRequest == null || activeRequest.isCompleted) return;
          _codeRequest = null;
          flow.value = const AttendanceDialogState.processing('위치를 확인하고 있어요.');
          activeRequest.complete(code);
        },
        onCancel: () => Navigator.of(dialogContext).pop(),
        onRetry: () {
          onRetry();
        },
      ),
    );
    _flowRoute = route;
    _holdBackdrop();
    _flowExit = route.completed.then((_) {
      if (identical(_flowRoute, route)) _flowRoute = null;
      if (identical(_flow, flow)) _flow = null;
      flow.dispose();
      if (mounted) _releaseBackdrop();
    });
    unawaited(
      Navigator.of(context, rootNavigator: true).push(route).then((_) {
        if (_codeRequest != null) {
          final activeRequest = _codeRequest!;
          _codeRequest = null;
          if (!activeRequest.isCompleted) activeRequest.complete(null);
        }
      }),
    );
    return request.future;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(ref.read(attendanceProvider.notifier).fetchLecture());
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(attendanceProvider, (previous, next) {
      if (_flow?.value.stage == AttendanceDialogStage.processing &&
          (next.phase == AttendancePhase.locating ||
              next.phase == AttendancePhase.submitting)) {
        final message = next.phase == AttendancePhase.submitting
            ? '출결 번호를 제출하고 있어요.'
            : '위치를 확인하고 있어요.';
        if (_flow!.value.message != message) {
          _flow!.value = AttendanceDialogState.processing(message);
        }
      }
      if (next.phase == AttendancePhase.fetchingLecture) {
        _interactionError = null;
      }
    });
    final currentAttendance = ref.watch(attendanceProvider);
    final attendance = widget.presentationState ?? currentAttendance;
    final recoveryMessage =
        attendance.submissionResult == null &&
            (attendance.phase == AttendancePhase.idle ||
                attendance.phase == AttendancePhase.fetchingLecture)
        ? widget.recoveryPhase.message
        : null;
    final lecture = attendance.currentLecture;
    final recoveryFailed =
        recoveryMessage != null && !widget.recoveryPhase.isActive;
    final colorScheme = Theme.of(context).colorScheme;
    final isFetching = attendance.phase == AttendancePhase.fetchingLecture;
    final submissionResult = attendance.submissionResult;
    final displayError =
        _interactionError ??
        (submissionResult == null && recoveryMessage == null
            ? attendance.error
            : null);
    final periods = ref.watch(timetableProvider);
    final campusNow = ref.read(campusClockProvider)();
    final schedule = classScheduleFor(periods, campusNow);
    final description =
        submissionResult?.message ??
        (recoveryMessage != null
            ? (lecture != null ? '이전 조회 정보' : null)
            : null) ??
        // 연결 지연은 제목이 이미 알려준다.
        (displayError == AttendanceController.connectionDelayMessage
            ? null
            : displayError) ??
        ((isFetching || attendance.isLectureStale) && lecture != null
            ? '이전 조회 정보'
            : _statusDescription(
                attendance,
                scheduleLabel: schedule?.label,
                autoRefreshPaused: AttendanceAutoRefresh.isPausedOf(context),
              ));
    final hasConfirmedLecture =
        submissionResult == null &&
        lecture != null &&
        attendance.error == null &&
        !attendance.sessionExpired &&
        !attendance.isLectureStale &&
        !isFetching;
    final hasDisplayLecture = attendance.hasDisplayLecture;
    final canEnterCode =
        hasConfirmedLecture && !attendance.isBusy && !widget.sessionLoading;
    final palette =
        Theme.of(context).extension<HongikPalette>() ?? HongikPalette.light;

    return LayoutBuilder(
      builder: (context, constraints) {
        final mobile = MediaQuery.sizeOf(context).width < 600;
        Widget timetableButton() => TextButton.icon(
          key: const ValueKey('attendance-timetable-button'),
          onPressed: () =>
              unawaited(showTimetableSheet(context, periods, campusNow)),
          style: TextButton.styleFrom(
            foregroundColor: palette.textSecondary,
            minimumSize: const Size(32, 32),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.standard,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            textStyle: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontSize: 13,
              height: 1.3,
              fontWeight: FontWeight.w500,
            ),
          ),
          icon: const Icon(Icons.calendar_today_rounded, size: 14),
          label: const Text('시간표'),
        );
        final statusMessage = AttendanceStatusMessage(
          key: const ValueKey('attendance-status-message'),
          title: _interactionError != null
              ? '출결을 진행하지 못했어요'
              : recoveryMessage ?? _statusTitle(attendance),
          description: description,
          schedule: description == schedule?.label ? schedule : null,
          onScheduleTap: description == schedule?.label && periods.isNotEmpty
              ? () => unawaited(showTimetableSheet(context, periods, campusNow))
              : null,
          isProminent: !hasDisplayLecture,
          trailing: mobile && hasDisplayLecture
              ? const LocationStatusLine()
              : !hasDisplayLecture &&
                    periods.isNotEmpty &&
                    description != schedule?.label
              ? timetableButton()
              : null,
          isError:
              displayError != null ||
              recoveryFailed ||
              (submissionResult?.isError ?? false),
          isReady: canEnterCode,
          icon: submissionResult != null
              ? submissionResult.isError
                    ? Icons.error_outline_rounded
                    : Icons.info_outline_rounded
              : displayError != null || recoveryFailed
              ? Icons.error_outline_rounded
              : recoveryMessage != null && widget.recoveryPhase.isActive
              ? Icons.refresh_rounded
              // 패널 제목의 체크 아이콘과 겹치므로 따로 두지 않는다.
              : canEnterCode
              ? null
              : switch (attendance.phase) {
                  AttendancePhase.fetchingLecture => Icons.refresh_rounded,
                  AttendancePhase.enteringCode => Icons.keyboard_rounded,
                  AttendancePhase.locating => Icons.location_searching_rounded,
                  AttendancePhase.submitting => Icons.cloud_upload_outlined,
                  AttendancePhase.idle => Icons.schedule_rounded,
                },
        );
        final lectureContent = hasDisplayLecture && lecture != null
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 상태 아래 설명을 수업명과 구분한다.
                  if (description != null) const SizedBox(height: 8),
                  KeepWordsText(
                    lecture.name,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: colorScheme.onSurface,
                      fontSize: !mobile
                          ? 36
                          : MediaQuery.sizeOf(context).width < 360
                          ? 30
                          : 32,
                      fontWeight: FontWeight.w800,
                      height: 1.25,
                    ),
                  ),
                  SizedBox(height: widget.lectureGap),
                  SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: mobile
                          ? WrapAlignment.spaceBetween
                          : WrapAlignment.start,
                      spacing: 12,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          lecture.time,
                          style: Theme.of(context).textTheme.bodyLarge
                              ?.copyWith(
                                color: colorScheme.onSurface,
                                fontWeight: FontWeight.w500,
                              ),
                        ),
                        // 아래 버튼이 같은 새로고침을 할 때는 숨긴다.
                        if (!attendance.isLectureStale &&
                            attendance.error == null &&
                            !recoveryFailed)
                          TextButton.icon(
                            onPressed: attendance.isBusy
                                ? null
                                : _refreshLecture,
                            style: TextButton.styleFrom(
                              foregroundColor: palette.textSecondary,
                              minimumSize: const Size(32, 32),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              visualDensity: VisualDensity.standard,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              textStyle: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    fontSize: 13,
                                    height: 1.3,
                                    fontWeight: FontWeight.w500,
                                  ),
                            ),
                            icon: const Icon(Icons.refresh_rounded, size: 16),
                            label: const Text('수업 정보 새로고침'),
                          ),
                        if (!mobile) const LocationStatusLine(),
                        if (periods.isNotEmpty) timetableButton(),
                      ],
                    ),
                  ),
                ],
              )
            : null;
        final lectureInformation = lectureContent == null
            ? null
            : KeyedSubtree(
                key: const ValueKey('attendance-lecture-information'),
                child: lectureContent,
              );
        final actionTitle = widget.sessionLoading
            ? '연결 확인 중'
            : switch (attendance.phase) {
                AttendancePhase.fetchingLecture =>
                  submissionResult != null
                      ? '수업 확인 중'
                      : hasDisplayLecture
                      ? '수업 조회 중'
                      // 바로 위 상태 제목이 조회 중임을 알려준다.
                      : '수업 새로고침',
                AttendancePhase.enteringCode => '번호 입력 중',
                AttendancePhase.locating => '위치 확인 중',
                AttendancePhase.submitting => '출결 제출 중',
                AttendancePhase.idle =>
                  submissionResult != null
                      ? '수업 다시 확인'
                      : attendance.error != null ||
                            (recoveryMessage != null &&
                                !widget.recoveryPhase.isActive)
                      ? '다시 시도'
                      : _interactionError != null && hasConfirmedLecture
                      ? '출결 다시 시도'
                      : !hasConfirmedLecture
                      ? '수업 새로고침'
                      : '출결 번호 입력',
              };
        final reduceMotion = MediaQuery.disableAnimationsOf(context);
        // Checking again is only a fallback while there is nothing to submit.
        final isFallback =
            !hasDisplayLecture &&
            submissionResult == null &&
            displayError == null &&
            !recoveryFailed;
        final icon = canEnterCode
            ? Icons.edit_note_rounded
            : isFallback
            ? Icons.refresh_rounded
            : null;
        final actionIcon = icon == null
            ? const SizedBox.shrink()
            : Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Icon(icon, size: 22),
              );
        final action = ElevatedButton(
          onPressed: attendance.isBusy || widget.sessionLoading
              ? null
              : !hasConfirmedLecture
              ? _refreshLecture
              : () => _handleAttendance(context),
          style:
              (isFallback ? Theme.of(context).outlinedButtonTheme.style : null)
                  ?.copyWith(enableFeedback: false) ??
              ElevatedButton.styleFrom(enableFeedback: false),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (reduceMotion)
                actionIcon
              else
                AnimatedSize(
                  duration: const Duration(milliseconds: 120),
                  child: actionIcon,
                ),
              Flexible(
                child: AppAnimatedSwitcher(
                  duration: const Duration(milliseconds: 120),
                  layoutBuilder: (current, previous) => Stack(
                    alignment: Alignment.center,
                    children: [
                      for (final outgoing in previous)
                        Positioned.fill(child: outgoing),
                      current ?? const SizedBox.shrink(),
                    ],
                  ),
                  child: Text(
                    actionTitle,
                    key: ValueKey(actionTitle),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ],
          ),
        );
        if (widget.presentationBuilder case final builder?) {
          return builder(
            AttendancePresentation(
              lecture: lectureInformation,
              lectureKey: lectureInformation == null
                  ? null
                  : (lecture!.name, lecture.time),
              status: statusMessage,
              action: action,
            ),
          );
        }
        final statusContent = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [statusMessage, ?lectureInformation],
        );
        final layout =
            widget.layoutBuilder?.call(statusContent, action) ??
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [statusContent, const SizedBox(height: 16), action],
            );

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [layout],
        );
      },
    );
  }

  String _statusTitle(AttendanceState attendance) {
    final result = attendance.submissionResult;
    if (result != null) {
      return result.isUnconfirmed ? '출결 결과를 확인해 주세요' : '출결 안내';
    }
    if (attendance.isLectureStale && !attendance.sessionExpired) {
      return attendance.error == null ? '수업 정보 확인 중' : '학교 연결이 늦어지고 있어요';
    }
    if (attendance.error != null) return '수업을 불러오지 못했어요';
    return switch (attendance.phase) {
      AttendancePhase.fetchingLecture => '수업 조회 중',
      AttendancePhase.enteringCode => '출결 번호 입력 중',
      AttendancePhase.locating => '위치 확인 중',
      AttendancePhase.submitting => '출결 제출 중',
      AttendancePhase.idle =>
        attendance.currentLecture != null
            ? '번호 입력 가능'
            : attendance.hasCheckedLecture
            ? '출결 가능한 수업이 없어요'
            : '아직 수업을 확인하지 않았어요',
    };
  }

  String? _statusDescription(
    AttendanceState attendance, {
    required bool autoRefreshPaused,
    required String? scheduleLabel,
  }) {
    return switch (attendance.phase) {
      // 자동 확인 때마다 안내가 사라지지 않도록 수업 없음 상태의 설명은 남긴다.
      AttendancePhase.fetchingLecture =>
        attendance.hasCheckedLecture &&
                !attendance.isRetryingFailedLecture &&
                attendance.currentLecture == null &&
                attendance.submissionResult == null
            ? scheduleLabel
            : null,
      AttendancePhase.enteringCode => '수업에서 안내한 출결 번호를 입력해 주세요.',
      AttendancePhase.locating => null,
      AttendancePhase.submitting => null,
      AttendancePhase.idle =>
        attendance.hasCheckedLecture &&
                attendance.currentLecture == null &&
                attendance.submissionResult == null
            ? autoRefreshPaused
                  ? attendancePausedDescription
                  : scheduleLabel
            : null,
    };
  }

  /// 인증번호 입력창 중복 열기 방지
  bool _openingAttendance = false;

  void _refreshLecture() {
    setState(() => _interactionError = null);
    unawaited(
      AppHaptics.instance.runAction(
        () => ref.read(attendanceProvider.notifier).refreshLectureForInput(),
        isCurrent: () => mounted,
        hasError: () => ref.read(attendanceProvider).error != null,
      ),
    );
  }

  String _errorMessage(Object error) =>
      error.toString().replaceFirst('Exception: ', '');

  Future<void> _handleAttendance(BuildContext context) async {
    if (_openingAttendance) return;
    _openingAttendance = true;
    _holdBackdrop();
    setState(() => _interactionError = null);
    final controller = ref.read(attendanceProvider.notifier);
    final session = ref.read(homeControllerProvider);
    var sessionChanged = false;
    int? submissionRevision;
    var retrySignal = Completer<void>();
    var submitted = false;
    final subscription = ref.listenManual(homeControllerProvider, (_, next) {
      if (!next.isLoggedIn || next.userId != session.userId) {
        sessionChanged = true;
        if (mounted) _finishCodeEntry(null);
        final resultRoute = _flowRoute;
        if (resultRoute?.navigator?.mounted == true && resultRoute!.isActive) {
          resultRoute.navigator!.removeRoute(resultRoute);
        }
      }
    });
    try {
      if (!context.mounted || sessionChanged || !session.isLoggedIn) return;
      final attendance = ref.read(attendanceProvider);
      final lecture = attendance.currentLecture;
      if (lecture == null ||
          attendance.error != null ||
          attendance.isLectureStale) {
        if (attendance.error != null) AppHaptics.instance.error();
        return;
      }
      controller.deferFlowRefresh = true;
      // 결과 창에서 다시 입력을 누르면 true, 창을 닫으면 false.
      Future<bool> waitForRetry() async {
        final retry = await Future.any<bool>([
          retrySignal.future.then((_) => true),
          _flowExit!.then((_) => false),
        ]);
        if (!retry || !context.mounted || sessionChanged) return false;
        controller.prepareNoticeRetry(lecture);
        retrySignal = Completer<void>();
        return true;
      }

      while (context.mounted && !sessionChanged) {
        final submission = controller.performAttendance(
          userId: session.userId,
          confirmUnconfirmedRetry: (_) async =>
              await _requestAttendanceDialog(
                context,
                (dialogContext) => AppDialog(
                  key: const ValueKey('attendance-retry-confirmation'),
                  title: const Text('출결 결과 확인'),
                  content: const KeepWordsText(
                    '이전 요청이 처리됐는지 확인하지 못했어요. 다시 입력하면 요청을 한 번 더 보내니, 학교 출결 내역을 먼저 확인해 주세요.',
                  ),
                  secondaryAction: OutlinedButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: const Text('취소'),
                  ),
                  action: FilledButton(
                    onPressed: () => Navigator.of(dialogContext).pop('retry'),
                    child: const Text('다시 입력'),
                  ),
                ),
              ) ==
              'retry',
          requestAuthCode: () => _requestFlowCode(context, lecture, () {
            if (!retrySignal.isCompleted) retrySignal.complete();
          }),
          confirmLocationPermission: () async =>
              context.mounted &&
              !sessionChanged &&
              await showLocationPermissionDialog(context),
          canContinue: () =>
              context.mounted && session.isLoggedIn && !sessionChanged,
        );
        submissionRevision = controller.submissionRevision;
        final AttendanceSubmissionResult? result;
        try {
          result = await submission;
        } catch (e) {
          // 위치 확인 등 전송 전 오류는 같은 창에서 다시 시도할 수 있다.
          if (context.mounted && !sessionChanged && _flow != null) {
            _flow!.value = AttendanceDialogState.result(
              AttendanceSubmissionResult.failure(_errorMessage(e)),
              openSettings: e is LocationSettingsException
                  ? e.openSettings
                  : null,
              canRetry: true,
            );
            if (await waitForRetry()) continue;
          }
          rethrow;
        }
        submitted = submitted || result != null;
        if (context.mounted && !sessionChanged && result != null) {
          switch (result.outcome) {
            case AttendanceOutcome.success:
              AppHaptics.instance.attendanceSuccess();
            case AttendanceOutcome.failure:
              AppHaptics.instance.attendanceFailure();
            case AttendanceOutcome.unknown:
              break;
          }
          _flow?.value = AttendanceDialogState.result(result);
          if (await waitForRetry()) continue;
        }
        break;
      }
    } catch (e) {
      if (context.mounted && !sessionChanged) {
        setState(() => _interactionError = _errorMessage(e));
      }
    } finally {
      final hadFlow = _flowExit != null;
      // 재시도 확인을 취소하면 결과 화면이 남으므로 함께 닫는다.
      if (_flowRoute != null &&
          _codeRequest == null &&
          _flow?.value.stage != AttendanceDialogStage.input) {
        final route = _flowRoute!;
        if (route.isActive) route.navigator?.removeRoute(route);
      }
      await _flowExit;
      _flowExit = null;
      if (!sessionChanged && submissionRevision != null) {
        controller.finishAttendanceFlow(submissionRevision);
      }
      controller.deferFlowRefresh = false;
      if (submitted && !sessionChanged && context.mounted) {
        unawaited(controller.fetchLecture(forceRefresh: true));
      }
      _openingAttendance = false;
      if (hadFlow) AppHaptics.instance.cancel();
      subscription.close();
      if (mounted) _releaseBackdrop();
    }
  }
}
