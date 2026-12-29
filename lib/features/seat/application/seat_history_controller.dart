import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hongik_ingan/features/seat/application/seat_controller.dart';
import 'package:hongik_ingan/features/seat/data/seat_history_service.dart';
import 'package:hongik_ingan/features/seat/domain/seat.dart';
import 'package:hongik_ingan/features/seat/domain/seat_history.dart';

final seatHistoryServiceProvider = Provider<SeatHistoryService>((ref) {
  final service = SeatHistoryService();
  ref.onDispose(service.dispose);
  return service;
});

/// 건물별 마지막 결과와 요청한 시각.
/// 컨트롤러는 화면에서 벗어나면 사라지므로 따로 보관한다.
@visibleForTesting
final seatHistoryCacheProvider = Provider(
  (ref) => <SeatLocation, ({Map<String, SeatHistory> rooms, DateTime at})>{},
);

class SeatHistoryState {
  const SeatHistoryState({this.rooms, this.failed = false});

  /// 열람실 이름별 기록. 아직 받지 못했으면 null.
  /// 갱신하는 동안에는 이전 결과를 유지해 카드 높이가 바뀌지 않게 한다.
  final Map<String, SeatHistory>? rooms;
  final bool failed;
}

final seatHistoryProvider = NotifierProvider.autoDispose
    .family<SeatHistoryController, SeatHistoryState, SeatLocation>(
      SeatHistoryController.new,
    );

class SeatHistoryController extends Notifier<SeatHistoryState> {
  SeatHistoryController(this.location);

  static const _freshness = Duration(minutes: 5);

  final SeatLocation location;
  int _request = 0;
  DateTime? _requestedAt;

  @override
  SeatHistoryState build() {
    // 좌석 현황이 갱신될 때마다 다시 실행된다. listen과 달리 화면이 숨은 동안에는
    // 미뤄지므로 보이지 않는 추이를 요청하지 않는다.
    ref.watch(
      seatControllerProvider.select(
        (state) => state.statuses[location]?.updatedAt,
      ),
    );
    final cached = ref.read(seatHistoryCacheProvider)[location];
    final requestedAt = _requestedAt ??= cached?.at;
    if (requestedAt == null ||
        DateTime.now().difference(requestedAt) >= _freshness) {
      unawaited(_load());
    }
    return stateOrNull ?? SeatHistoryState(rooms: cached?.rooms);
  }

  void retry() {
    state = SeatHistoryState(rooms: state.rooms);
    unawaited(_load());
  }

  Future<void> _load() async {
    final cache = ref.read(seatHistoryCacheProvider);
    final request = ++_request;
    final requestedAt = _requestedAt = DateTime.now();
    try {
      final rooms = await ref.read(seatHistoryServiceProvider).fetch(location);
      // 건물을 옮긴 뒤에 도착한 결과도 다시 돌아왔을 때 쓰도록 남긴다.
      cache[location] = (rooms: rooms, at: requestedAt);
      if (!ref.mounted || request != _request) return;
      state = SeatHistoryState(rooms: rooms);
    } catch (_) {
      if (!ref.mounted || request != _request) return;
      state = SeatHistoryState(rooms: state.rooms, failed: true);
    }
  }
}
