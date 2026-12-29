import 'package:flutter/foundation.dart';

enum SeatUsualLevel {
  busy('평소보다 붐빔'),
  quiet('평소보다 여유'),
  similar('평소와 비슷');

  const SeatUsualLevel(this.label);

  final String label;
}

/// 열람실 한 곳의 사용률 기록과 예측.
@immutable
class SeatHistory {
  const SeatHistory({
    required this.observedAt,
    required this.usual,
    required this.forecast,
    required this.today,
    required this.average,
  });

  // 15분 수집 주기에 수집 지연 여유 5분을 더한 값
  static const _maxGap = Duration(minutes: 20);

  final DateTime observedAt;

  /// 평소와 비교할 수 없으면 null.
  final SeatUsualLevel? usual;

  /// 예측할 수 없으면 null.
  final SeatForecast? forecast;

  /// 30분 단위 슬롯과 사용률(%).
  final List<(int slot, int rate)> today;
  final List<(int slot, int rate)> average;

  bool isStaleAt(DateTime now) => now.difference(observedAt) > _maxGap;
}

@immutable
class SeatForecast {
  const SeatForecast({
    required this.seats30,
    required this.seats60,
    required this.full,
    required this.fullAt,
    required this.relieveAt,
    required this.points,
  });

  /// 30분 뒤와 1시간 뒤에 남을 좌석 수.
  final int seats30;
  final int seats60;

  /// 이미 붐비는지 여부.
  final bool full;

  /// 붐비기 시작할 시각. 이미 붐비거나 예측 범위에서 붐비지 않으면 null.
  final DateTime? fullAt;

  /// 붐빔이 풀릴 시각. 붐비지 않거나 예측 범위에서 풀리지 않으면 null.
  final DateTime? relieveAt;

  /// 지금부터의 30분 단위 슬롯과 사용률(%).
  final List<(int slot, int rate)> points;

  /// 이미 붐비거나 붐빌 것으로 예상하는지 여부.
  bool get crowded => full || fullAt != null;
}
