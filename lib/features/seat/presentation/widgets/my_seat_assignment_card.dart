import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:hongik_ingan/core/presentation/app_motion.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_animated_switcher.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_dialog.dart';
import 'package:hongik_ingan/core/presentation/widgets/feature_hint_tooltip.dart';
import 'package:hongik_ingan/core/presentation/widgets/press_scale.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/core/theme/theme.dart';
import 'package:hongik_ingan/core/time/campus_clock.dart';
import 'package:hongik_ingan/features/auth/application/session_controller.dart';
import 'package:hongik_ingan/features/student_card/data/heyoung_student_card_client.dart';

import '../../../student_card/application/student_card_provider.dart';
import '../../../student_card/presentation/student_card_sheet.dart';
import '../../application/seat_assignment_provider.dart';
import '../../domain/seat_assignment.dart';
import 'seat_assignment_debug_panel.dart';
import 'seat_assignment_modal_body.dart';

class MySeatAssignmentCard extends ConsumerStatefulWidget {
  const MySeatAssignmentCard({super.key, this.autoCheckEnabled = false});

  final bool autoCheckEnabled;

  @override
  ConsumerState<MySeatAssignmentCard> createState() =>
      _MySeatAssignmentCardState();
}

class _MySeatAssignmentCardState extends ConsumerState<MySeatAssignmentCard>
    with WidgetsBindingObserver {
  static const _hintId = 'my_seat_intro';

  int _lastHandledOpenRequest = 0;
  bool _isOpen = false;
  bool _needsIntroHint = false;
  String? _hintCheckedUserId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.autoCheckEnabled) {
      _scheduleAutoCheck();
      _maybeOpenFromNotification();
      _checkIntroHintEligibility();
    }
  }

  @override
  void didUpdateWidget(covariant MySeatAssignmentCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.autoCheckEnabled && widget.autoCheckEnabled) {
      _scheduleAutoCheck();
      _maybeOpenFromNotification();
      _checkIntroHintEligibility();
    }
  }

  void _checkIntroHintEligibility() {
    final auth = ref.read(sessionControllerProvider);
    final userId = auth.userId;
    if (!auth.isLoggedIn || userId == null || userId.isEmpty) return;
    final normalized = userId.toUpperCase();
    if (_hintCheckedUserId == normalized) return;
    _hintCheckedUserId = normalized;
    unawaited(_loadIntroHintEligibility(userId));
  }

  Future<void> _loadIntroHintEligibility(String userId) async {
    final store = ref.read(seatAssignmentStoreProvider);
    final heyoungStore = ref.read(studentCardDeviceStoreProvider);
    final accepted =
        await store.hasAcceptedNotice(userId) &&
        await heyoungStore.hasAcceptedNotice(userId);
    if (!mounted) return;
    if (accepted) {
      unawaited(FeatureHintTooltip.markSeen(_hintId));
      if (_needsIntroHint) setState(() => _needsIntroHint = false);
      return;
    }
    if (!_needsIntroHint) setState(() => _needsIntroHint = true);
  }

  void _maybeOpenFromNotification() {
    final requestId = ref.read(openMySeatRequestProvider);
    if (requestId == 0 || requestId == _lastHandledOpenRequest) return;
    final auth = ref.read(sessionControllerProvider);
    final userId = auth.userId;
    if (!auth.isLoggedIn || userId == null || userId.isEmpty) return;
    _lastHandledOpenRequest = requestId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.autoCheckEnabled) return;
      unawaited(_handleOpen(context, ref, userId));
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.autoCheckEnabled) {
      _scheduleAutoCheck();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _scheduleAutoCheck() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.autoCheckEnabled) return;
      unawaited(
        ref.read(seatAssignmentProvider.notifier).autoCheckIfEligible(),
      );
    });
  }

  Future<bool> _ensureNoticeAccepted(
    BuildContext context,
    WidgetRef ref,
    String userId,
  ) async {
    final store = ref.read(seatAssignmentStoreProvider);
    final heyoungStore = ref.read(studentCardDeviceStoreProvider);
    final heyoungAccepted = await heyoungStore.hasAcceptedNotice(userId);
    if (!context.mounted) return false;
    if (!heyoungAccepted) {
      final agreed = await showHeyoungLoginConsentDialog(
        context,
        confirmLabel: '동의하고 계속',
      );
      if (agreed != true || !context.mounted) return false;
      await heyoungStore.acceptNotice(userId);
      if (!context.mounted) return false;
    }

    final seatAccepted = await store.hasAcceptedNotice(userId);
    if (!context.mounted) return false;
    if (seatAccepted) return true;

    final agreed = await _showNoticeDialog(context);
    if (agreed != true || !context.mounted) return false;
    await store.acceptNotice(userId);
    return context.mounted;
  }

  /// 퇴실 시각이 지나지 않은 배정. 알림을 끄면 자동으로 다시 확인하지 않는다.
  SeatAssignmentRecord? _activeRecord(SeatAssignmentState state) {
    final record = state.assignment?.current;
    final now = ref.read(campusClockProvider)();
    return record != null && record.checkOutAt.isAfter(now) ? record : null;
  }

  // 창이 열려 있을 때 만료 알림을 눌러도 겹쳐 열지 않는다.
  Future<void> _handleOpen(
    BuildContext context,
    WidgetRef ref,
    String userId,
  ) async {
    if (_isOpen) return;
    _isOpen = true;
    try {
      await _openAssignment(context, ref, userId);
    } finally {
      _isOpen = false;
    }
  }

  Future<void> _openAssignment(
    BuildContext context,
    WidgetRef ref,
    String userId,
  ) async {
    unawaited(FeatureHintTooltip.markSeen(_hintId));
    if (_needsIntroHint && mounted) {
      setState(() => _needsIntroHint = false);
    }
    final store = ref.read(seatAssignmentStoreProvider);
    final heyoungStore = ref.read(studentCardDeviceStoreProvider);
    final alreadyAccepted =
        await store.hasAcceptedNotice(userId) &&
        await heyoungStore.hasAcceptedNotice(userId);
    if (!context.mounted) return;
    if (!alreadyAccepted) {
      final agreed = await _ensureNoticeAccepted(context, ref, userId);
      if (!agreed || !context.mounted) return;
      await ref.read(seatAssignmentProvider.notifier).setReminderEnabled(true);
      if (!context.mounted) return;
    }

    final notifier = ref.read(seatAssignmentProvider.notifier);
    final state = ref.read(seatAssignmentProvider);
    final expired =
        state.assignment?.current != null && _activeRecord(state) == null;
    if ((!alreadyAccepted || state.assignment == null || expired) &&
        !state.isLoading) {
      unawaited(notifier.fetchAssignment());
    }
    await _showAssignmentModal(context, userId);
  }

  Future<void> _handleCheck(
    BuildContext context,
    WidgetRef ref,
    String userId,
  ) async {
    final accepted = await _ensureNoticeAccepted(context, ref, userId);
    if (!accepted || !context.mounted) return;
    await ref.read(seatAssignmentProvider.notifier).fetchAssignment();
  }

  Future<bool?> _showNoticeDialog(BuildContext context) {
    return showAppDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        final colorScheme = theme.colorScheme;
        final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;
        return AppDialog(
          title: const Text('내 좌석'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const AppDialogInfoRow(
                title: '최근 3일 알림 중 좌석 정보만 읽어요',
                description: '배정·반납 정보만 골라 확인하며, 다른 알림과 이름은 저장하거나 보내지 않아요.',
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: palette.cardSurfaceMuted,
                  borderRadius: BorderRadius.circular(12),
                ),
                foregroundDecoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: palette.mutedCardOutline),
                ),
                child: Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: '동의하면 만료 30분 전 알림이 켜지고, '),
                      TextSpan(
                        text: '열람실 탭 진입·앱 복귀·QR 창 닫기',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      const TextSpan(text: ' 시 좌석을 자동으로 확인해요.'),
                    ],
                  ),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: palette.textSecondary,
                    height: 1.45,
                  ),
                ),
              ),
            ],
          ),
          secondaryAction: OutlinedButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('닫기'),
          ),
          action: FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('동의하고 확인'),
          ),
        );
      },
    );
  }

  Future<void> _showAssignmentModal(BuildContext context, String userId) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final media = MediaQuery.of(context);
    final isSheet = media.size.width < 600;
    final body = UncontrolledProviderScope(
      container: container,
      child: Consumer(
        builder: (modalContext, modalRef, _) {
          final auth = modalRef.watch(
            sessionControllerProvider.select(
              (state) => (
                isLoggedIn: state.isLoggedIn,
                userId: state.userId,
                isLoading: state.isLoading,
              ),
            ),
          );
          if (!auth.isLoggedIn ||
              auth.userId?.toUpperCase() != userId.toUpperCase()) {
            final route = ModalRoute.of(modalContext);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (route == null || !route.isActive) return;
              if (route.isCurrent) {
                route.navigator?.pop();
              } else {
                route.navigator?.removeRoute(route);
              }
            });
            return const SizedBox.shrink();
          }
          final state = modalRef.watch(seatAssignmentProvider);
          final reduceMotion = MediaQuery.disableAnimationsOf(modalContext);
          final bodyKey = seatAssignmentModalBodyKey(state);
          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              16,
              isSheet ? 8 : 20,
              16,
              isSheet ? 28 : 20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LayoutBuilder(
                  builder: (context, constraints) => AnimatedSize(
                    duration: reduceMotion
                        ? Duration.zero
                        : AppMotion.contentDuration,
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: AppAnimatedSwitcher(
                      layoutBuilder: AppAnimatedSwitcher.layoutForCurrentChild(
                        constraints.maxWidth,
                      ),
                      child: KeyedSubtree(
                        key: ValueKey(bodyKey),
                        child: SeatAssignmentModalBody(
                          authBusy: auth.isLoading,
                          state: state,
                          onCheck: () => unawaited(
                            _handleCheck(modalContext, modalRef, userId),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (kDebugMode) ...[
                  const SizedBox(height: 16),
                  const Divider(height: 1),
                  const SizedBox(height: 8),
                  const SeatAssignmentDebugPanel(),
                ],
              ],
            ),
          );
        },
      ),
    );

    if (isSheet) {
      await showAppBottomSheet<void>(context: context, builder: (_) => body);
      return;
    }

    await showAppDialog<void>(
      context: context,
      builder: (_) => Dialog(
        constraints: const BoxConstraints(maxWidth: 400),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(width: 400, child: body),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!isStudentCardSupported) return const SizedBox.shrink();

    ref.listen<int>(openMySeatRequestProvider, (previous, next) {
      if (widget.autoCheckEnabled && previous != next && next > 0) {
        _maybeOpenFromNotification();
      }
    });

    ref.listen(sessionControllerProvider, (previous, next) {
      if (!widget.autoCheckEnabled) return;
      final previousId = previous?.userId?.toUpperCase();
      final nextId = next.userId?.toUpperCase();
      final becameSignedIn = previous?.isLoggedIn != true && next.isLoggedIn;
      final switchedUser = next.isLoggedIn && previousId != nextId;
      if (becameSignedIn || switchedUser) {
        _hintCheckedUserId = null;
        _needsIntroHint = false;
        _scheduleAutoCheck();
        _checkIntroHintEligibility();
      }
    });

    final auth = ref.watch(
      sessionControllerProvider.select(
        (state) => (
          isLoggedIn: state.isLoggedIn,
          userId: state.userId,
          isBusy: state.isLoading,
        ),
      ),
    );
    final userId = auth.userId;
    if (!auth.isLoggedIn || userId == null || userId.isEmpty) {
      return const SizedBox.shrink();
    }

    final state = ref.watch(seatAssignmentProvider);
    final theme = Theme.of(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final assignedRecord = _activeRecord(state);
    final label = assignedRecord != null
        ? '내 좌석 · ${assignedRecord.seatNumber}번'
        : '내 좌석';
    final now = ref.read(campusClockProvider)();
    final passiveTooltip = auth.isBusy
        ? '로그인 확인이 끝나면 확인할 수 있어요'
        : assignedRecord != null
        ? '${assignedRecord.roomName} · '
              '${formatSeatRecordTime(assignedRecord.checkOutAt, reference: now)}까지 '
              '(${formatSeatRemaining(assignedRecord.checkOutAt, now: now)})'
        : null;

    return FeatureHintTooltip(
      hintId: _hintId,
      message: '좌석 만료 30분 전 알림을 받을 수 있어요',
      enabled:
          widget.autoCheckEnabled &&
          _needsIntroHint &&
          !auth.isBusy &&
          assignedRecord == null,
      passiveMessage: passiveTooltip,
      child: AnimatedSize(
        duration: reduceMotion ? Duration.zero : AppMotion.contentDuration,
        curve: Curves.easeOutCubic,
        alignment: Alignment.centerRight,
        child: PressScale(
          child: FilledButton.icon(
            key: const ValueKey('my-seat-assignment-card'),
            onPressed: auth.isBusy
                ? null
                : () => unawaited(_handleOpen(context, ref, userId)),
            style: tonalButtonStyle(context).copyWith(
              minimumSize: const WidgetStatePropertyAll(Size(0, 44)),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: const WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 14),
              ),
              shape: WidgetStatePropertyAll(
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              textStyle: WidgetStatePropertyAll(
                theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            icon: state.isLoading && assignedRecord == null
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : null,
            label: AppAnimatedSwitcher(
              child: Text(label, key: ValueKey(label)),
            ),
          ),
        ),
      ),
    );
  }
}
