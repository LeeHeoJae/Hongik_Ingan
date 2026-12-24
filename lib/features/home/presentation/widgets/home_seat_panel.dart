import 'dart:async';

import 'package:hongik_ingan/core/haptics/app_haptics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hongik_ingan/features/seat/application/seat_controller.dart';
import 'package:hongik_ingan/features/seat/domain/seat.dart';
import 'package:hongik_ingan/features/seat/presentation/seat_auto_refresh.dart';
import 'package:hongik_ingan/features/seat/presentation/seat_status_content.dart';

import '../layouts/home_service_workspace.dart';
import 'home_attendance_density.dart';
import 'home_held_height.dart';
import 'home_panel_heading.dart';

class HomeSeatPanel extends ConsumerStatefulWidget {
  const HomeSeatPanel({super.key, required this.isPrimary});
  final bool isPrimary;
  @override
  ConsumerState<HomeSeatPanel> createState() => _HomeSeatPanelState();
}

class _HomeSeatPanelState extends ConsumerState<HomeSeatPanel> {
  final Set<SeatLocation> _manualSeatRefreshLocations = {};
  Future<void> _refreshSeatsManually() async {
    final location = ref.read(seatControllerProvider).selectedLocation;
    if (_manualSeatRefreshLocations.contains(location)) return;
    setState(() => _manualSeatRefreshLocations.add(location));
    try {
      await AppHaptics.instance.runAction(
        ref.read(seatControllerProvider.notifier).refresh,
        isCurrent: () =>
            mounted &&
            ref.read(seatControllerProvider).selectedLocation == location,
        hasError: () =>
            ref.read(seatControllerProvider).errors[location] != null,
      );
    } finally {
      if (mounted) {
        setState(() => _manualSeatRefreshLocations.remove(location));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(
      seatControllerProvider.select(
        (state) => (
          selectedLocation: state.selectedLocation,
          updatedAt: state.status?.updatedAt,
          isSelectedLocationLoading: state.isSelectedLocationLoading,
          hasStatus: state.status != null,
        ),
      ),
    );
    final controller = ref.read(seatControllerProvider.notifier);
    final updatedAt = state.updatedAt;
    final showProgress =
        state.isSelectedLocationLoading &&
        (!state.hasStatus ||
            _manualSeatRefreshLocations.contains(state.selectedLocation));
    // Without a status, the content below already explains the first load.
    final seatSubtitle = showProgress && state.hasStatus
        ? '${state.selectedLocation.label} 좌석을 확인하고 있어요.'
        : updatedAt == null
        ? state.selectedLocation.label
        : '${state.selectedLocation.label} · ${updatedAt.hour.toString().padLeft(2, '0')}:${updatedAt.minute.toString().padLeft(2, '0')} 기준';
    return Padding(
      padding: homePanelPadding(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HomePanelHeading(
            service: HomeService.seat,
            title: '열람실 좌석 현황',
            subtitle: seatSubtitle,
            onRefresh: showProgress
                ? null
                : () => unawaited(_refreshSeatsManually()),
            isRefreshing: showProgress,
          ),
          const SizedBox(height: 8),
          SeatAutoRefresh(
            enabled: widget.isPrimary,
            onRefresh: controller.fetchSelectedStatus,
            child: HomeHeldHeight(
              hold: state.isSelectedLocationLoading && !state.hasStatus,
              child: SeatStatusContent(
                naturalHeight: true,
                showMySeatAssignment: true,
                autoCheckMySeatAssignment: widget.isPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
