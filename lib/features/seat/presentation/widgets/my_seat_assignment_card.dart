import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:hongik_ingan/core/presentation/app_motion.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_animated_switcher.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_dialog.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/core/theme/theme.dart';
import 'package:hongik_ingan/features/home/application/home_controller.dart';
import 'package:hongik_ingan/features/student_card/data/heyoung_student_card_client.dart';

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
    final store = ref.read(seatAssignmentStoreProvider);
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
    final store = ref.read(seatAssignmentStoreProvider);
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
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        final colorScheme = theme.colorScheme;
        final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;
        return AppDialog(
          title: Row(
            children: [
              const Expanded(child: Text('내 좌석 배정 정보')),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '별도 동의',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.primary,
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const AppDialogInfoRow(
                icon: Icons.notifications_none_rounded,
                title: '최근 3일 알림 중 좌석 정보만 읽어요',
                description: '배정·반납 정보만 골라 확인하며, 다른 알림과 이름은 저장하거나 보내지 않아요.',
              ),
              const SizedBox(height: 14),
              const AppDialogInfoRow(
                icon: Icons.lock_outline_rounded,
                title: '기기에서 바로 요청해요',
                description: '학번과 비밀번호는 중계 서버 없이 헤이영 서버로 직접 보내요.',
              ),
              const SizedBox(height: 14),
              const AppDialogInfoRow(
                icon: Icons.info_outline_rounded,
                title: '비공식 연동 기능이에요',
                description: '예고 없이 중단되거나 공식 헤이영 앱 로그인이 풀릴 수 있어요.',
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
                      const TextSpan(text: '만료 알림을 켜면 '),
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
            homeControllerProvider.select((state) => state.isLoading),
          );
          final state = modalRef.watch(seatAssignmentProvider);
          final reduceMotion = MediaQuery.disableAnimationsOf(modalContext);
          final bodyKey = seatAssignmentModalBodyKey(state);
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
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
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final assignedRecord = state.assignment?.current;
    final label = assignedRecord != null
        ? '내 좌석 · ${assignedRecord.seatNumber}번'
        : '내 좌석';

    return AnimatedSize(
      duration: reduceMotion ? Duration.zero : AppMotion.contentDuration,
      curve: Curves.easeOutCubic,
      alignment: Alignment.centerRight,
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
        label: AppAnimatedSwitcher(child: Text(label, key: ValueKey(label))),
      ),
    );
  }
}
