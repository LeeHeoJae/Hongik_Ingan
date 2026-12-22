import 'package:material_ui/material_ui.dart';
import 'package:hongik_ingan/core/haptics/app_haptics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_notice_transition.dart';
import 'package:hongik_ingan/core/presentation/widgets/content_state_message.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/features/seat/application/seat_controller.dart';
import 'package:hongik_ingan/features/seat/domain/seat.dart';
import 'package:hongik_ingan/features/seat/presentation/widgets/my_seat_assignment_card.dart';
import 'package:hongik_ingan/features/seat/presentation/widgets/seat_location_selector.dart';
import 'package:hongik_ingan/features/seat/presentation/widgets/seat_status_cards.dart';

class SeatStatusContent extends ConsumerWidget {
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
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(seatControllerProvider);
    final controller = ref.read(seatControllerProvider.notifier);
    final status = state.status;
    final summary = status?.summary;
    final hasRooms = summary != null && status!.rooms.isNotEmpty;
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final columns = constraints.maxWidth >= 560 * scale ? 2 : 1;
        final roomWidth = (constraints.maxWidth - (columns - 1) * 10) / columns;
        final selector = ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 240),
          child: SeatLocationSelector(
            selectedLocation: state.selectedLocation,
            onSelected: controller.selectLocation,
          ),
        );
        final keepButtonInline =
            showMySeatAssignment && constraints.maxWidth >= 300 * scale;
        final headerRow = keepButtonInline
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: SelectionContainer.disabled(child: selector),
                      ),
                      const SizedBox(width: 8),
                      SelectionContainer.disabled(
                        child: MySeatAssignmentCard(
                          autoCheckEnabled: autoCheckMySeatAssignment,
                        ),
                      ),
                    ],
                  ),
                  if (hasRooms) ...[
                    const SizedBox(height: 8),
                    Text(
                      '건물 전체 ${summary.availableSeats}석 남음',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color:
                            (Theme.of(context).extension<HongikPalette>() ??
                                    HongikPalette.light)
                                .textSecondary,
                      ),
                    ),
                  ],
                ],
              )
            : Wrap(
                spacing: 12,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SelectionContainer.disabled(child: selector),
                  if (showMySeatAssignment)
                    SelectionContainer.disabled(
                      child: MySeatAssignmentCard(
                        autoCheckEnabled: autoCheckMySeatAssignment,
                      ),
                    ),
                  if (hasRooms)
                    Text(
                      '건물 전체 ${summary.availableSeats}석 남음',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color:
                            (Theme.of(context).extension<HongikPalette>() ??
                                    HongikPalette.light)
                                .textSecondary,
                      ),
                    ),
                ],
              );
        final content = Column(
          key: const ValueKey('seat-detail-content'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            headerRow,
            const SizedBox(height: 8),
            if (!hasRooms)
              SelectionContainer.disabled(
                key: const ValueKey('seat-compact-state'),
                child: _buildCompactStatus(context, ref, state, controller),
              )
            else ...[
              AppNoticeTransition(
                child: state.error == null
                    ? null
                    : Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: SelectionContainer.disabled(
                          child: _SeatRefreshWarning(message: state.error!),
                        ),
                      ),
              ),
              Wrap(
                key: const ValueKey('seat-results'),
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final room in status.rooms)
                    SizedBox(
                      width: roomWidth,
                      child: SeatCard(seat: room),
                    ),
                ],
              ),
            ],
          ],
        );
        return naturalHeight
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
    final message = isLoading
        ? '${state.selectedLocation.label} 좌석을 확인하고 있어요.'
        : isError
        ? state.error!
        : '열람실 서버에 좌석 정보가 등록되어 있지 않아요.';

    return CompactContentStateMessage(
      icon: isError ? Icons.wifi_off_rounded : Icons.event_seat_outlined,
      title: title,
      message: message,
      isLoading: isLoading,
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

class _SeatRefreshWarning extends StatelessWidget {
  const _SeatRefreshWarning({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final palette =
        Theme.of(context).extension<HongikPalette>() ?? HongikPalette.light;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.warning_amber_rounded, color: palette.warning, size: 16),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '새 좌석 정보를 불러오지 못해 이전 정보를 보여드려요. $message',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}
