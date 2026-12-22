import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hongik_ingan/features/attendance/application/attendance_controller.dart';
import 'package:hongik_ingan/features/attendance/application/attendance_data_source.dart';
import 'package:hongik_ingan/features/attendance/presentation/location_permission_dialog.dart';
import 'package:hongik_ingan/features/home/application/home_controller.dart';
import 'package:material_ui/material_ui.dart';

/// 서울캠퍼스(와우산로 94) 중심. OpenStreetMap의 캠퍼스 영역 기준.
const _campusLatitude = 37.55036;
const _campusLongitude = 126.92543;

/// 오차가 이보다 크면 확인됨 대신 부정확하다고 알린다.
const _inaccurateAccuracyMeters = 500;

final locationPermissionProvider =
    Provider<Future<LocationPermission> Function()>(
      (ref) => Geolocator.checkPermission,
    );

typedef LocationReading = ({bool loading, bool failed, Position? position});

const LocationReading _noReading = (
  loading: false,
  failed: false,
  position: null,
);

/// [LocationTracker]가 마지막으로 확인한 위치.
final locationReadingProvider =
    NotifierProvider<LocationReadingNotifier, LocationReading>(
      LocationReadingNotifier.new,
    );

class LocationReadingNotifier extends Notifier<LocationReading> {
  @override
  LocationReading build() => _noReading;

  void set(LocationReading reading) => state = reading;
}

/// 값이 바뀌면 [LocationTracker]가 위치를 다시 확인한다.
final locationRefreshRequestProvider =
    NotifierProvider<LocationRefreshRequestNotifier, int>(
      LocationRefreshRequestNotifier.new,
    );

class LocationRefreshRequestNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void request() => state++;
}

/// 화면에 그리지 않고 현재 위치를 확인한다.
///
/// 출결 카드가 없는 로그인 전에도 확인해야 하므로 홈 푸터에 둔다.
/// 여기서 받은 위치는 표시에만 쓰고 출결 요청에는 보내지 않는다.
class LocationTracker extends ConsumerStatefulWidget {
  const LocationTracker({super.key});

  @override
  ConsumerState<LocationTracker> createState() => _LocationTrackerState();
}

class _LocationTrackerState extends ConsumerState<LocationTracker> {
  bool _askingPermission = false;
  int _generation = 0;
  late final AppLifecycleListener _lifecycle;

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // 이동한 뒤의 이전 위치가 남지 않도록 화면에 돌아오면 다시 확인한다.
    _lifecycle = AppLifecycleListener(
      onShow: () => unawaited(_refreshIfPermitted()),
    );
    // 앱을 열면 바로 확인해 두고, 로그인하면 그 결과를 이어서 보여준다.
    // 로그아웃하거나 계정이 바뀌면 이전 위치를 버린다.
    ref.listenManual(
      homeControllerProvider.select((home) => (home.isLoggedIn, home.userId)),
      (previous, next) {
        final isLoggedIn = next.$1;
        if (previous?.$1 ?? false) {
          _generation++;
          ref.read(locationReadingProvider.notifier).set(_noReading);
          if (isLoggedIn) unawaited(_refreshIfPermitted(mayAsk: true));
        } else if (isLoggedIn) {
          final reading = ref.read(locationReadingProvider);
          if (reading.position == null && !reading.loading) {
            unawaited(_refreshIfPermitted(mayAsk: true));
          }
        } else if (previous == null) {
          unawaited(_refreshIfPermitted());
        }
      },
      fireImmediately: true,
    );
    // 출석할 수업이 확인되면 한 번 더 확인한다.
    ref.listenManual(
      attendanceProvider.select(
        (attendance) =>
            attendance.isLectureStale || attendance.currentLecture == null
            ? null
            : (
                attendance.currentLecture!.name,
                attendance.currentLecture!.time,
              ),
      ),
      (_, lecture) {
        if (lecture != null) unawaited(_refreshIfPermitted());
      },
    );
    ref.listenManual(
      locationRefreshRequestProvider,
      (_, _) => unawaited(_handleManualRefresh()),
    );
  }

  /// 허용한 경우에 자동으로 확인한다.
  ///
  /// 아직 정하지 않은 권한은 [mayAsk]인 로그인 직후에만 이유를 안내한 뒤 묻고,
  /// 거부한 권한은 묻지 않는다.
  Future<void> _refreshIfPermitted({bool mayAsk = false}) async {
    final generation = _generation;
    // initState에서 부르므로 provider 값은 빌드가 끝난 뒤에 바꾼다.
    await null;
    if (!mounted) return;
    if (ref.read(attendanceDataSourceOverrideProvider) == null) {
      final LocationPermission permission;
      try {
        permission = await ref.read(locationPermissionProvider)();
      } catch (_) {
        // 권한 상태를 알 수 없으면 사용자가 직접 확인한다.
        return;
      }
      if (permission == LocationPermission.deniedForever) return;
      if (needsLocationPermissionRationale(permission)) {
        if (!mayAsk) return;
        if (!await _confirmLocationPermission(generation)) return;
      }
    }
    if (mounted && generation == _generation) await _refresh();
  }

  Future<void> _handleManualRefresh() async {
    if (ref.read(locationReadingProvider).loading || _askingPermission) return;
    final generation = _generation;
    if (ref.read(attendanceDataSourceOverrideProvider) == null) {
      try {
        final permission = await ref.read(locationPermissionProvider)();
        if (needsLocationPermissionRationale(permission)) {
          if (!await _confirmLocationPermission(generation)) return;
        }
      } catch (_) {
        // 권한 상태를 알 수 없으면 바로 위치 확인을 시도한다.
      }
    }
    if (mounted && generation == _generation) await _refresh();
  }

  Future<bool> _confirmLocationPermission(int generation) async {
    if (_askingPermission) return false;
    _askingPermission = true;
    try {
      if (SchedulerBinding.instance.schedulerPhase != SchedulerPhase.idle) {
        await SchedulerBinding.instance.endOfFrame;
      }
      if (!mounted || generation != _generation) return false;
      final allowed = await showLocationPermissionDialog(context);
      return allowed && mounted && generation == _generation;
    } finally {
      _askingPermission = false;
    }
  }

  Future<void> _refresh() async {
    final reading = ref.read(locationReadingProvider.notifier);
    final previous = ref.read(locationReadingProvider);
    if (previous.loading) return;
    final generation = _generation;
    reading.set((loading: true, failed: false, position: previous.position));
    Position? position;
    try {
      position = await ref.read(attendanceProvider.notifier).currentPosition();
    } catch (_) {
      // 원인은 위치 서비스가 기록한다.
    }
    if (!mounted || generation != _generation) return;
    reading.set((loading: false, failed: position == null, position: position));
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// 출결 카드의 수업 정보 아래에 확인한 위치와 학교까지의 거리를 보여준다.
class LocationStatusLine extends ConsumerWidget {
  const LocationStatusLine({super.key});

  String _describe(Position position) {
    final meters = Geolocator.distanceBetween(
      position.latitude,
      position.longitude,
      _campusLatitude,
      _campusLongitude,
    );
    final title = position.accuracy > _inaccurateAccuracyMeters
        ? '위치가 부정확해요'
        : '위치 확인됨';
    return '$title · 홍익대에서 약 ${_formatDistance(meters)} '
        '(오차 ${_formatDistance(position.accuracy)})';
  }

  String _formatDistance(double meters) => meters < 1000
      ? '${meters.round()}m'
      : '${(meters / 1000).toStringAsFixed(1)}km';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (:loading, :failed, :position) = ref.watch(locationReadingProvider);
    final status = loading
        ? '위치 확인 중'
        : failed
        ? '위치를 확인하지 못했어요 · 다시 확인'
        : position == null
        ? '위치 확인'
        : _describe(position);
    final theme = Theme.of(context);
    final inaccurate =
        !loading &&
        position != null &&
        position.accuracy > _inaccurateAccuracyMeters;
    final statusColor = inaccurate
        ? theme.colorScheme.error
        : theme.colorScheme.onSurfaceVariant;
    return TextButton(
      key: const ValueKey('attendance-location-status'),
      onPressed: loading
          ? null
          : () => ref.read(locationRefreshRequestProvider.notifier).request(),
      style: TextButton.styleFrom(
        minimumSize: const Size(32, 32),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.standard,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        alignment: Alignment.centerLeft,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              status,
              style: theme.textTheme.bodySmall?.copyWith(
                color: statusColor,
                fontSize: 13,
              ),
            ),
          ),
          // 누르면 다시 확인할 수 있음을 알린다.
          if (!loading) ...[
            const SizedBox(width: 4),
            Icon(Icons.refresh_rounded, size: 14, color: statusColor),
          ],
        ],
      ),
    );
  }
}
