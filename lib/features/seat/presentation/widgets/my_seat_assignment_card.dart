import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:hongik_ingan/core/presentation/app_motion.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_animated_switcher.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_dialog.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/features/home/application/home_controller.dart';
import 'package:hongik_ingan/features/student_card/application/student_card_provider.dart';
import 'package:hongik_ingan/features/student_card/data/heyoung_student_card_client.dart';
import 'package:hongik_ingan/features/student_card/presentation/student_card_sheet.dart';

import '../../application/seat_assignment_provider.dart';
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
  int _lastHandledOpenRequest = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.autoCheckEnabled) {
      _scheduleAutoCheck();
      _maybeOpenFromNotification();
    }
  }

  @override
  void didUpdateWidget(covariant MySeatAssignmentCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.autoCheckEnabled && widget.autoCheckEnabled) {
      _scheduleAutoCheck();
      _maybeOpenFromNotification();
    }
  }

  void _maybeOpenFromNotification() {
    final requestId = ref.read(openMySeatRequestProvider);
    if (requestId == 0 || requestId == _lastHandledOpenRequest) return;
    final auth = ref.read(homeControllerProvider);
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
    final store = ref.read(studentCardDeviceStoreProvider);
    final accepted = await store.hasAcceptedNotice(userId);
    if (!context.mounted) return false;
    if (accepted) return true;
    final agreed = await _showNoticeDialog(context);
    if (agreed != true || !context.mounted) return false;
    await store.acceptNotice(userId);
    return context.mounted;
  }

  Future<void> _handleOpen(
    BuildContext context,
    WidgetRef ref,
    String userId,
  ) async {
    final store = ref.read(studentCardDeviceStoreProvider);
    final alreadyAccepted = await store.hasAcceptedNotice(userId);
    if (!context.mounted) return;
    if (!alreadyAccepted) {
      final agreed = await _showNoticeDialog(context);
      if (agreed != true || !context.mounted) return;
      await store.acceptNotice(userId);
      if (!context.mounted) return;
      await ref.read(seatAssignmentProvider.notifier).setReminderEnabled(true);
      if (!context.mounted) return;
    }

    final notifier = ref.read(seatAssignmentProvider.notifier);
    final state = ref.read(seatAssignmentProvider);
    if ((!alreadyAccepted || state.assignment == null) && !state.isLoading) {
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
      builder: (dialogContext) => AlertDialog(
        constraints: const BoxConstraints(maxWidth: 400),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('내 좌석 배정 정보'),
        content: const SingleChildScrollView(
          child: HeyoungNoticeRows(privacyDetail: '학생증 QR과 같은 동의를 공유해요.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('닫기'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: const Text('동의하고 확인'),
          ),
        ],
      ),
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
            homeControllerProvider.select((state) => state.isLoading),
          );
          final state = modalRef.watch(seatAssignmentProvider);
          final reduceMotion = MediaQuery.disableAnimationsOf(modalContext);
          final bodyKey = seatAssignmentModalBodyKey(state);
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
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
                          authBusy: auth,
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
      await showModalBottomSheet<void>(
        context: context,
        sheetAnimationStyle: media.disableAnimations
            ? AnimationStyle.noAnimation
            : null,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (_) => SafeArea(top: false, child: body),
      );
      return;
    }

    await showAppDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        constraints: const BoxConstraints(maxWidth: 400),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        contentPadding: const EdgeInsets.only(top: 16),
        clipBehavior: Clip.antiAlias,
        content: SizedBox(width: 400, child: body),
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

    ref.listen(homeControllerProvider, (previous, next) {
      if (!widget.autoCheckEnabled) return;
      final previousId = previous?.userId?.toUpperCase();
      final nextId = next.userId?.toUpperCase();
      final becameSignedIn = previous?.isLoggedIn != true && next.isLoggedIn;
      final switchedUser = next.isLoggedIn && previousId != nextId;
      if (becameSignedIn || switchedUser) {
        _scheduleAutoCheck();
      }
    });

    final auth = ref.watch(
      homeControllerProvider.select(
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
    final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final assignedRecord = state.assignment?.current;
    final label = assignedRecord != null
        ? '내 좌석 · ${assignedRecord.seatNumber}번'
        : '내 좌석';
    final isActive = assignedRecord != null || state.reminderEnabled;

    return AnimatedSize(
      duration: reduceMotion ? Duration.zero : AppMotion.contentDuration,
      curve: Curves.easeOutCubic,
      alignment: Alignment.centerRight,
      child: OutlinedButton.icon(
        key: const ValueKey('my-seat-assignment-card'),
        onPressed: auth.isBusy
            ? null
            : () => unawaited(_handleOpen(context, ref, userId)),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 38),
          maximumSize: const Size(double.infinity, 44),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          backgroundColor: assignedRecord != null
              ? palette.cardSurfaceMuted
              : null,
          foregroundColor: isActive ? palette.brandBlue : palette.textSecondary,
          side: BorderSide(
            color: assignedRecord != null
                ? palette.brandBlue.withValues(alpha: 0.45)
                : palette.controlOutline,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: theme.textTheme.bodyMedium?.copyWith(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        icon: AppAnimatedSwitcher(
          child: state.isLoading && assignedRecord == null
              ? const SizedBox(
                  key: ValueKey('my-seat-icon-loading'),
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(
                  key: ValueKey(
                    assignedRecord != null
                        ? 'my-seat-icon-assigned'
                        : 'my-seat-icon-idle',
                  ),
                  assignedRecord != null
                      ? Icons.event_seat_rounded
                      : Icons.event_seat_outlined,
                  size: 16,
                ),
        ),
        label: AppAnimatedSwitcher(child: Text(label, key: ValueKey(label))),
      ),
    );
  }
}
