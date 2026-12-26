import 'package:material_ui/material_ui.dart';
import 'package:hongik_ingan/core/haptics/app_haptics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_content_fade.dart';
import 'package:hongik_ingan/core/presentation/widgets/compact_warning_icon.dart';
import 'package:hongik_ingan/core/presentation/widgets/content_state_message.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/features/seat/application/seat_controller.dart';
import 'package:hongik_ingan/features/seat/presentation/widgets/my_seat_assignment_card.dart';
import 'package:hongik_ingan/features/seat/presentation/widgets/seat_history_results.dart';
import 'package:hongik_ingan/features/seat/presentation/widgets/seat_location_selector.dart';

class SeatStatusContent extends ConsumerStatefulWidget {
  const SeatStatusContent({
    super.key,
    this.naturalHeight = false,
    this.showMySeatAssignment = false,
    this.autoCheckMySeatAssignment = false,
  });

  final bool naturalHeight;
  final bool showMySeatAssignment;
  final bool autoCheckMySeatAssignment;

  @override
  ConsumerState<SeatStatusContent> createState() => _SeatStatusContentState();
}

class _SeatStatusContentState extends ConsumerState<SeatStatusContent> {
  final _historyRetry = ValueNotifier<VoidCallback?>(null);

  @override
  void dispose() {
    _historyRetry.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(seatControllerProvider);
    final controller = ref.read(seatControllerProvider.notifier);
    final status = state.status;
    final summary = status?.summary;
    final hasRooms = summary != null && status!.rooms.isNotEmpty;
    final summaryLabel = !hasRooms
        ? null
        : ValueListenableBuilder<VoidCallback?>(
            valueListenable: _historyRetry,
            builder: (context, historyRetry, _) {
              final seatError = state.error;
              final warningMessage = seatError != null && historyRetry != null
                  ? '새 좌석 정보와 추이를 불러오지 못했어요. 눌러서 다시 시도해요.'
                  : seatError != null
                  ? '새 좌석 정보를 불러오지 못해 이전 정보를 보여드려요. $seatError 눌러서 다시 시도해요.'
                  : historyRetry != null
                  ? '좌석 추이를 불러오지 못했어요. 눌러서 다시 시도해요.'
                  : null;
              final warningSemanticLabel =
                  seatError != null && historyRetry != null
                  ? '새 좌석 정보와 추이를 불러오지 못했어요. 다시 시도'
                  : seatError != null
                  ? '새 좌석 정보를 불러오지 못했어요. 다시 시도'
                  : historyRetry != null
                  ? '좌석 추이를 불러오지 못했어요. 다시 시도'
                  : null;
              final VoidCallback? onRetry =
                  seatError != null || historyRetry != null
                  ? () {
                      if (seatError != null) {
                        controller.refresh();
                      }
                      historyRetry?.call();
                    }
                  : null;
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      '건물 전체 ${summary.availableSeats}석 남음',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color:
                            (Theme.of(context).extension<HongikPalette>() ??
                                    HongikPalette.light)
                                .textSecondary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  if (warningMessage != null) ...[
                    const SizedBox(width: 2),
                    CompactWarningIcon(
                      message: warningMessage,
                      semanticLabel: warningSemanticLabel,
                      onRetry: onRetry,
                    ),
                  ],
                ],
              );
            },
          );
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final columns = constraints.maxWidth >= 560 * scale ? 2 : 1;
        final roomWidth = (constraints.maxWidth - (columns - 1) * 8) / columns;
        final selector = ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 180 * scale),
          child: SeatLocationSelector(
            selectedLocation: state.selectedLocation,
            onSelected: controller.selectLocation,
          ),
        );
        final keepButtonInline =
            widget.showMySeatAssignment && constraints.maxWidth >= 300 * scale;
        final headerRow = keepButtonInline
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(child: selector),
                      const SizedBox(width: 8),
                      MySeatAssignmentCard(
                        autoCheckEnabled: widget.autoCheckMySeatAssignment,
                      ),
                    ],
                  ),
                  if (summaryLabel != null) ...[
                    const SizedBox(height: 8),
                    summaryLabel,
                  ],
                ],
              )
            : Wrap(
                spacing: 12,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  selector,
                  if (widget.showMySeatAssignment)
                    MySeatAssignmentCard(
                      autoCheckEnabled: widget.autoCheckMySeatAssignment,
                    ),
                  ?summaryLabel,
                ],
              );
        final content = Column(
          key: const ValueKey('seat-detail-content'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            headerRow,
            const SizedBox(height: 8),
            AppContentFade(
              changeKey: hasRooms,
              child: !hasRooms
                  ? KeyedSubtree(
                      key: const ValueKey('seat-compact-state'),
                      child: _buildCompactStatus(
                        context,
                        ref,
                        state,
                        controller,
                      ),
                    )
                  : SeatHistoryResults(
                      key: const ValueKey('seat-results'),
                      location: state.selectedLocation,
                      rooms: status.rooms,
                      updatedAt: status.updatedAt,
                      roomWidth: roomWidth,
                      retryNotifier: _historyRetry,
                    ),
            ),
          ],
        );
        return widget.naturalHeight
            ? content
            : SingleChildScrollView(
                key: const PageStorageKey('seat-detail-scroll'),
                child: content,
              );
      },
    );
  }

  Widget _buildCompactStatus(
    BuildContext context,
    WidgetRef ref,
    SeatState state,
    SeatController controller,
  ) {
    final isLoading = state.isSelectedLocationLoading && state.status == null;
    final isError = state.error != null && !isLoading;
    final title = isLoading
        ? '좌석 확인 중'
        : isError
        ? '열람실 현황을 불러오지 못했어요'
        : '표시할 좌석 정보가 없어요';
    final message = isError ? state.error! : null;

    return CompactContentStateMessage(
      icon: isError ? Icons.wifi_off_rounded : Icons.event_seat_outlined,
      title: title,
      message: message,
      tone: isError ? ContentStateTone.error : ContentStateTone.neutral,
      actionLabel: isLoading
          ? null
          : isError
          ? '다시 시도'
          : '새로고침',
      onAction: () => AppHaptics.instance.runAction(
        controller.refresh,
        isCurrent: () =>
            context.mounted &&
            ref.read(seatControllerProvider).selectedLocation ==
                state.selectedLocation,
        hasError: () =>
            ref.read(seatControllerProvider).errors[state.selectedLocation] !=
            null,
      ),
    );
  }
}
