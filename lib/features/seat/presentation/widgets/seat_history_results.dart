import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hongik_ingan/features/seat/application/seat_history_controller.dart';
import 'package:hongik_ingan/features/seat/domain/seat.dart';
import 'package:hongik_ingan/features/seat/domain/seat_history.dart';
import 'package:hongik_ingan/features/seat/presentation/widgets/seat_history_detail.dart';
import 'package:hongik_ingan/features/seat/presentation/widgets/seat_status_cards.dart';

class SeatHistoryResults extends ConsumerWidget {
  const SeatHistoryResults({
    super.key,
    required this.location,
    required this.rooms,
    required this.roomWidth,
  });

  final SeatLocation location;
  final List<Seat> rooms;
  final double roomWidth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(seatHistoryProvider(location));
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final room in rooms)
          SizedBox(width: roomWidth, child: _card(context, room, state)),
      ],
    );
  }

  Widget _card(BuildContext context, Seat room, SeatHistoryState state) {
    final history = state.rooms?[room.name];
    final stale = history == null || history.isStaleAt(DateTime.now());
    final forecast = stale ? null : history.forecast;
    final usual = stale ? null : history.usual;
    return SeatCard(
      seat: room,
      noteLoading: state.rooms == null && !state.failed,
      alert: forecast != null && forecast.crowded,
      note: forecast != null
          ? _cardForecastLabel(room, forecast)
          : usual?.label,
      onDetail: history == null
          ? null
          : () => showSeatHistory(context, location, room, history),
    );
  }
}

// `여유` 배지가 붙은 카드는 같은 말 대신 상세로 가는 이름을 보여준다.
String _cardForecastLabel(Seat room, SeatForecast forecast) =>
    seatStatusLabel(room) == '여유' && !forecast.crowded
    ? '시간대별 추이'
    : seatForecastLabel(forecast);
