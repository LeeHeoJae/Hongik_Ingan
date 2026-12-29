import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/features/seat/application/seat_controller.dart';
import 'package:hongik_ingan/features/seat/application/seat_history_controller.dart';
import 'package:hongik_ingan/features/seat/data/seat_history_service.dart';
import 'package:hongik_ingan/features/seat/domain/seat.dart';
import 'package:hongik_ingan/features/seat/domain/seat_history.dart';

void main() {
  test('건물의 추이를 요청해 열람실별 기록으로 해석한다', () async {
    late RequestOptions request;
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            request = options;
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: jsonDecode('''
                  {"rooms": {
                    "제1열람실": {
                      "observedAt": "2026-12-22T04:45:00.000Z",
                      "usual": "busy",
                      "forecast": {
                        "seats30": 26, "seats60": 21, "full": false,
                        "fullAt": "2026-12-22T05:30:00.000Z",
                        "relieveAt": "2026-12-22T08:00:00.000Z",
                        "points": [[27, 67], [28, 72]]
                      },
                      "today": [[26, 60], [27, 67]],
                      "average": [[26, 49]]
                    }
                  }}
                '''),
              ),
            );
          },
        ),
      );

    final rooms = await SeatHistoryService(dio: dio)
        .fetch(SeatLocation.rBuilding);

    expect(request.path, '/api/seat-history');
    expect(request.queryParameters, {'location': 'rBuilding'});
    expect(rooms.keys, ['제1열람실']);
    final history = rooms['제1열람실']!;
    expect(history.observedAt, DateTime.utc(2026, 12, 22, 4, 45));
    expect(history.usual, SeatUsualLevel.busy);
    expect(history.today, [(26, 60), (27, 67)]);
    expect(history.average, [(26, 49)]);
    final forecast = history.forecast!;
    expect((forecast.seats30, forecast.seats60), (26, 21));
    expect((forecast.full, forecast.crowded), (false, true));
    expect(forecast.fullAt, DateTime.utc(2026, 12, 22, 5, 30));
    expect(forecast.relieveAt, DateTime.utc(2026, 12, 22, 8));
    expect(forecast.points, [(27, 67), (28, 72)]);
  });

  test('비교와 예측이 없는 기록도 해석하고 형식이 다르면 실패로 알린다', () {
    const observedAt = '2026-12-22T04:45:00.000Z';
    final rooms = parseSeatHistory({
      '기록 부족': {
        'observedAt': observedAt,
        'usual': null,
        'forecast': null,
        'today': <Object>[],
        'average': <Object>[],
      },
      '모르는 값': {'observedAt': observedAt, 'usual': 'packed'},
    });

    for (final history in rooms.values) {
      expect(history.usual, isNull);
      expect(history.forecast, isNull);
      expect(history.today, isEmpty);
      expect(history.average, isEmpty);
    }
    expect(
      () => parseSeatHistory({
        '제1열람실': {'usual': 'busy'},
      }),
      throwsA(anything),
    );
  });

  test('수집한 지 20분이 넘어야 이전 정보로 본다', () {
    final observedAt = DateTime.utc(2026, 12, 22, 4, 45);
    final history = _history(observedAt);
    final limit = observedAt.add(const Duration(minutes: 20));

    expect(history.isStaleAt(limit), isFalse);
    expect(history.isStaleAt(limit.add(const Duration(seconds: 1))), isTrue);
  });

  test('5분 안의 결과는 다시 쓰고, 지났으면 이전 결과를 보이며 갱신한다', () async {
    final now = DateTime.now();
    final old = {'제1열람실': _history(now)};
    final fixture = _HistoryFixture();
    final container = _container(fixture, {
      SeatLocation.tBuilding: (
        rooms: old,
        at: now.subtract(const Duration(minutes: 4)),
      ),
      SeatLocation.rBuilding: (
        rooms: old,
        at: now.subtract(const Duration(minutes: 5)),
      ),
    });

    expect(_watch(container, SeatLocation.tBuilding).read().rooms, same(old));
    expect(fixture.requests, isEmpty);

    final expired = _watch(container, SeatLocation.rBuilding);
    expect(expired.read().rooms, same(old));
    expect(fixture.requests.keys, [SeatLocation.rBuilding]);

    // 응답을 기다리는 동안 좌석 현황이 갱신되어도 다시 요청하지 않는다.
    _updateSeats(container, now);
    await pumpEventQueue();
    final updated = {'제1열람실': _history(now)};
    fixture.requests[SeatLocation.rBuilding]!.single.complete(updated);
    await pumpEventQueue();
    expect(expired.read().rooms, same(updated));
    expect(
      container.read(seatHistoryCacheProvider)[SeatLocation.rBuilding]!.rooms,
      same(updated),
    );
  });

  test('갱신에 실패해도 이전 결과를 유지하고 늦게 온 이전 응답은 무시한다', () async {
    final now = DateTime.now();
    final old = {'제1열람실': _history(now)};
    final fixture = _HistoryFixture();
    final container = _container(fixture, {
      SeatLocation.tBuilding: (
        rooms: old,
        at: now.subtract(const Duration(hours: 1)),
      ),
    });
    final subscription = _watch(container, SeatLocation.tBuilding);
    final controller = container.read(
      seatHistoryProvider(SeatLocation.tBuilding).notifier,
    );
    final requests = fixture.requests[SeatLocation.tBuilding]!;

    requests.single.completeError(Exception());
    await pumpEventQueue();
    _updateSeats(container, now);
    await pumpEventQueue();
    expect(subscription.read().failed, isTrue);
    expect(subscription.read().rooms, same(old));
    expect(requests, hasLength(1));

    controller.retry();
    controller.retry();
    expect(subscription.read().failed, isFalse);
    expect(subscription.read().rooms, same(old));

    final updated = {'제1열람실': _history(now)};
    requests[2].complete(updated);
    await pumpEventQueue();
    requests[1].completeError(Exception());
    await pumpEventQueue();
    expect(subscription.read().failed, isFalse);
    expect(subscription.read().rooms, same(updated));
  });

  test('건물을 옮긴 뒤 도착한 결과를 돌아왔을 때 쓰고 실패 표시는 남기지 않는다', () async {
    final fixture = _HistoryFixture();
    final container = _container(fixture, {});
    final requests = fixture.requests;

    final first = _watch(container, SeatLocation.tBuilding);
    expect(first.read().rooms, isNull);
    first.close();
    await pumpEventQueue();
    final rooms = {'제1열람실': _history(DateTime.now())};
    requests[SeatLocation.tBuilding]!.single.complete(rooms);
    await pumpEventQueue();
    expect(_watch(container, SeatLocation.tBuilding).read().rooms, same(rooms));
    expect(requests[SeatLocation.tBuilding], hasLength(1));

    final failing = _watch(container, SeatLocation.rBuilding);
    requests[SeatLocation.rBuilding]!.single.completeError(Exception());
    await pumpEventQueue();
    expect(failing.read().failed, isTrue);
    failing.close();
    await pumpEventQueue();
    expect(_watch(container, SeatLocation.rBuilding).read().failed, isFalse);
    expect(requests[SeatLocation.rBuilding], hasLength(2));
  });

  test('좌석 현황이 갱신될 때 5분이 지났으면 추이도 갱신하고, 숨은 화면은 다시 보일 때 갱신한다', () async {
    const untilExpired = Duration(milliseconds: 500);
    final now = DateTime.now();
    final cached = (
      rooms: {'제1열람실': _history(now)},
      at: now.subtract(const Duration(minutes: 5) - untilExpired),
    );
    final fixture = _HistoryFixture();
    final container = _container(fixture, {
      SeatLocation.tBuilding: cached,
      SeatLocation.rBuilding: cached,
    });
    _watch(container, SeatLocation.tBuilding);
    final hidden = _watch(container, SeatLocation.rBuilding)..pause();

    _updateSeats(container, now);
    await pumpEventQueue();
    expect(fixture.requests, isEmpty);

    await Future<void>.delayed(untilExpired);
    expect(fixture.requests, isEmpty);
    _updateSeats(container, now.add(const Duration(minutes: 1)));
    await pumpEventQueue();
    expect(fixture.requests.keys, [SeatLocation.tBuilding]);

    hidden.resume();
    await pumpEventQueue();
    expect(fixture.requests.keys, [
      SeatLocation.tBuilding,
      SeatLocation.rBuilding,
    ]);
    expect(hidden.read().rooms, same(cached.rooms));
  });
}

SeatHistory _history(DateTime observedAt) => SeatHistory(
  observedAt: observedAt,
  usual: null,
  forecast: null,
  today: const [],
  average: const [],
);

ProviderContainer _container(
  _HistoryFixture history,
  Map<SeatLocation, ({Map<String, SeatHistory> rooms, DateTime at})> cache,
) => ProviderContainer.test(
  overrides: [
    seatHistoryServiceProvider.overrideWithValue(history),
    seatHistoryCacheProvider.overrideWithValue(cache),
    seatControllerProvider.overrideWith(_SeatFixture.new),
  ],
);

ProviderSubscription<SeatHistoryState> _watch(
  ProviderContainer container,
  SeatLocation location,
) => container.listen(seatHistoryProvider(location), (_, _) {});

class _HistoryFixture implements SeatHistoryService {
  final requests = <SeatLocation, List<Completer<Map<String, SeatHistory>>>>{};

  @override
  Future<Map<String, SeatHistory>> fetch(SeatLocation location) {
    final completer = Completer<Map<String, SeatHistory>>();
    requests.putIfAbsent(location, () => []).add(completer);
    return completer.future;
  }

  @override
  void dispose() {}
}

void _updateSeats(ProviderContainer container, DateTime updatedAt) =>
    (container.read(seatControllerProvider.notifier) as _SeatFixture).update(
      updatedAt,
    );

class _SeatFixture extends SeatController {
  @override
  SeatState build() => SeatState();

  void update(DateTime updatedAt) => state = SeatState(
    statuses: {
      for (final location in SeatLocation.values)
        location: SeatStatus(
          location: location,
          seats: const [],
          updatedAt: updatedAt,
        ),
    },
  );
}
