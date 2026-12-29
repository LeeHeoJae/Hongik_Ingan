import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:hongik_ingan/core/network/app_api_client.dart';
import 'package:hongik_ingan/features/seat/domain/seat.dart';
import 'package:hongik_ingan/features/seat/domain/seat_history.dart';

class SeatHistoryService {
  SeatHistoryService({Dio? dio}) : _dio = dio ?? createAppApiClient();

  final Dio _dio;

  /// 열람실 이름별 기록을 가져온다.
  Future<Map<String, SeatHistory>> fetch(SeatLocation location) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/seat-history',
      queryParameters: {'location': location.name},
    );
    return parseSeatHistory(response.data!['rooms'] as Map<String, dynamic>);
  }

  void dispose() => _dio.close(force: true);
}

/// 응답 형태는 `server/seat_history_handler.js`의 `summarize`가 정한다.
@visibleForTesting
Map<String, SeatHistory> parseSeatHistory(Map<String, dynamic> rooms) =>
    rooms.map((name, room) => MapEntry(name, _history(room as Map)));

SeatHistory _history(Map room) {
  final forecast = room['forecast'] as Map?;
  return SeatHistory(
    observedAt: DateTime.parse(room['observedAt'] as String),
    usual: SeatUsualLevel.values.asNameMap()[room['usual']],
    forecast: forecast == null ? null : _forecast(forecast),
    today: _points(room['today']),
    average: _points(room['average']),
  );
}

SeatForecast _forecast(Map forecast) => SeatForecast(
  seats30: forecast['seats30'] as int,
  seats60: forecast['seats60'] as int,
  full: forecast['full'] as bool,
  fullAt: _time(forecast['fullAt']),
  relieveAt: _time(forecast['relieveAt']),
  points: _points(forecast['points']),
);

DateTime? _time(Object? value) =>
    value == null ? null : DateTime.parse(value as String);

List<(int, int)> _points(Object? raw) => [
  for (final point in raw as List? ?? const [])
    ((point as List)[0] as int, point[1] as int),
];
