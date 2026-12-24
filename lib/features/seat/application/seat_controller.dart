import 'dart:async';

import 'package:hongik_ingan/core/network/school_request_options.dart';
import 'package:hongik_ingan/core/network/school_transport_provider.dart';
import 'package:hongik_ingan/features/seat/data/seat_service.dart';
import 'package:hongik_ingan/features/seat/domain/seat.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'seat_controller.g.dart';

/// 세 건물의 좌석 상태.
class SeatState {
  SeatState({
    this.selectedLocation = SeatLocation.tBuilding,
    Map<SeatLocation, SeatStatus> statuses = const {},
    Map<SeatLocation, String> errors = const {},
    Set<SeatLocation> loadingLocations = const {},
    Map<SeatLocation, DateTime> fetchedAt = const {},
  }) : statuses = Map.unmodifiable(statuses),
       errors = Map.unmodifiable(errors),
       loadingLocations = Set.unmodifiable(loadingLocations),
       fetchedAt = Map.unmodifiable(fetchedAt);

  final SeatLocation selectedLocation;
  final Map<SeatLocation, SeatStatus> statuses;
  final Map<SeatLocation, String> errors;
  final Set<SeatLocation> loadingLocations;
  final Map<SeatLocation, DateTime> fetchedAt;

  bool get isLoading => loadingLocations.isNotEmpty;

  bool get isSelectedLocationLoading =>
      loadingLocations.contains(selectedLocation);

  SeatStatus? get status => statuses[selectedLocation];

  String? get error => errors[selectedLocation];

  SeatState copyWith({
    SeatLocation? selectedLocation,
    Map<SeatLocation, SeatStatus>? statuses,
    Map<SeatLocation, String>? errors,
    Set<SeatLocation>? loadingLocations,
    Map<SeatLocation, DateTime>? fetchedAt,
  }) {
    return SeatState(
      selectedLocation: selectedLocation ?? this.selectedLocation,
      statuses: statuses ?? this.statuses,
      errors: errors ?? this.errors,
      loadingLocations: loadingLocations ?? this.loadingLocations,
      fetchedAt: fetchedAt ?? this.fetchedAt,
    );
  }
}

@Riverpod(keepAlive: true)
class SeatController extends _$SeatController {
  static const _freshness = Duration(seconds: 5);

  late SeatService _service;
  final Map<SeatLocation, ({Future<void> future, NetworkCacheMode cacheMode})>
  _inFlight = {};
  int _requestGeneration = 0;

  @override
  SeatState build() {
    _requestGeneration++;
    _inFlight.clear();
    _service = SeatService(ref.watch(schoolTransportProvider));
    ref.onDispose(() => _requestGeneration++);
    return SeatState();
  }

  bool _isCurrentRequest(int generation) =>
      ref.mounted && generation == _requestGeneration;

  /// 현재 선택 건물만 조회.
  Future<void> fetchSelectedStatus({bool forceRefresh = false}) {
    return fetchStatusForLocation(
      state.selectedLocation,
      forceRefresh: forceRefresh,
    );
  }

  Future<void> fetchStatusForLocation(
    SeatLocation location, {
    bool forceRefresh = false,
  }) async {
    final fetchedAt = state.fetchedAt[location];
    if (!forceRefresh &&
        state.statuses.containsKey(location) &&
        fetchedAt != null &&
        DateTime.now().difference(fetchedAt) < _freshness) {
      return;
    }

    final cacheMode = forceRefresh
        ? NetworkCacheMode.revalidate
        : NetworkCacheMode.preferCache;
    await _fetchLocation(location, cacheMode);
  }

  Future<void> _fetchLocation(
    SeatLocation location,
    NetworkCacheMode cacheMode,
  ) {
    final existing = _inFlight[location];
    if (existing != null) {
      if (cacheMode != NetworkCacheMode.revalidate ||
          existing.cacheMode == NetworkCacheMode.revalidate) {
        return existing.future;
      }
      return existing.future
          .then<void>((_) {}, onError: (Object _) {})
          .then((_) => _fetchLocation(location, cacheMode));
    }

    late final Future<void> operation;
    operation = _performFetch(location, cacheMode).whenComplete(() {
      if (identical(_inFlight[location]?.future, operation)) {
        _inFlight.remove(location);
      }
    });
    _inFlight[location] = (future: operation, cacheMode: cacheMode);
    return operation;
  }

  Future<void> _performFetch(
    SeatLocation location,
    NetworkCacheMode cacheMode,
  ) async {
    final generation = _requestGeneration;
    final service = _service;
    final loadingLocations = Set<SeatLocation>.of(state.loadingLocations)
      ..add(location);
    final errors = Map<SeatLocation, String>.of(state.errors);
    if (!state.statuses.containsKey(location)) {
      errors.remove(location);
    }
    state = state.copyWith(loadingLocations: loadingLocations, errors: errors);

    try {
      final status = await service.fetchStatus(location, cacheMode: cacheMode);
      if (!_isCurrentRequest(generation)) return;
      final latestStatuses = Map<SeatLocation, SeatStatus>.of(state.statuses)
        ..[location] = status;
      final latestErrors = Map<SeatLocation, String>.of(state.errors)
        ..remove(location);
      final latestFetchedAt = Map<SeatLocation, DateTime>.of(state.fetchedAt)
        ..[location] = DateTime.now();
      state = state.copyWith(
        statuses: latestStatuses,
        errors: latestErrors,
        fetchedAt: latestFetchedAt,
      );
    } on SeatServiceException catch (error) {
      if (!_isCurrentRequest(generation)) return;
      final latestErrors = Map<SeatLocation, String>.of(state.errors)
        ..[location] = error is SeatParseException
            ? '잠시 후 다시 시도해 주세요.'
            : error.message;
      state = state.copyWith(errors: latestErrors);
    } finally {
      if (_isCurrentRequest(generation)) {
        final latestLoadingLocations = Set<SeatLocation>.of(
          state.loadingLocations,
        )..remove(location);
        state = state.copyWith(loadingLocations: latestLoadingLocations);
      }
    }
  }

  void selectLocation(SeatLocation location) {
    state = state.copyWith(selectedLocation: location);
    unawaited(fetchSelectedStatus());
  }

  Future<void> refresh() {
    return fetchSelectedStatus(forceRefresh: true);
  }
}
