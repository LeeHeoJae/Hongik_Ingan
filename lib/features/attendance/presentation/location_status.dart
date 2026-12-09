import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hongik_ingan/features/attendance/application/attendance_controller.dart';
import 'package:hongik_ingan/features/attendance/application/attendance_data_source.dart';
import 'package:hongik_ingan/features/attendance/presentation/location_permission_dialog.dart';
import 'package:hongik_ingan/features/home/application/home_controller.dart';
import 'package:hongik_ingan/features/home/presentation/layouts/home_service_workspace.dart';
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

/// 로그인한 동안 현재 위치와 학교까지의 거리를 보여준다.
///
/// 여기서 받은 위치는 표시에만 쓰고 출결 요청에는 보내지 않는다.
class LocationStatus extends ConsumerStatefulWidget {
  const LocationStatus({super.key});

  @override
  ConsumerState<LocationStatus> createState() => _LocationStatusState();
}

class _LocationStatusState extends ConsumerState<LocationStatus> {
  Position? _position;
  bool _loading = false;
  bool _failed = false;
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
          if (mounted) {
            setState(() {
              _position = null;
              _loading = false;
              _failed = false;
            });
          } else {
            _position = null;
            _loading = false;
            _failed = false;
          }
          if (isLoggedIn) unawaited(_refreshIfPermitted(mayAsk: true));
        } else if (isLoggedIn) {
          if (_position == null && !_loading) {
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
  }

  /// 허용한 경우에 자동으로 확인한다.
  ///
  /// 아직 정하지 않은 권한은 [mayAsk]인 로그인 직후에만 이유를 안내한 뒤 묻고,
  /// 거부한 권한은 묻지 않는다.
  Future<void> _refreshIfPermitted({bool mayAsk = false}) async {
    final generation = _generation;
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
    if (_loading || _askingPermission) return;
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
    if (_loading) return;
    final generation = _generation;
    setState(() {
      _loading = true;
      _failed = false;
    });
    Position? position;
    try {
      position = await ref.read(attendanceProvider.notifier).currentPosition();
    } catch (_) {
      // 원인은 위치 서비스가 기록한다.
    }
    if (!mounted || generation != _generation) return;
    setState(() {
      _loading = false;
      _failed = position == null;
      _position = position;
    });
  }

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

  /// 이 표시 때문에 페이지 스크롤이 생기지 않는 화면 높이. 배치별로 재서 정했다.
  double _minimumScreenHeight(BuildContext context, double width) {
    if (width < 600) return 600;
    // HomePageLayout이 헤더를 옆에 두는 조건. 56은 좌우 여백이다.
    final sideHeader =
        HomeServiceWorkspace.usesWideLayout(width - 56) &&
        MediaQuery.textScalerOf(context).scale(14) <= 19;
    return sideHeader ? 540 : 660;
  }

  @override
  Widget build(BuildContext context) {
    final isLoggedIn = ref.watch(
      homeControllerProvider.select((home) => home.isLoggedIn),
    );
    // 낮은 화면은 출결 카드에 공간을 우선한다. 위치 확인은 계속한다.
    final screen = MediaQuery.sizeOf(context);
    if (screen.height < _minimumScreenHeight(context, screen.width)) {
      return const SizedBox.shrink();
    }
    final position = _position;
    final status = _loading
        ? '위치 확인 중'
        : _failed
        ? '위치를 확인하지 못했어요 · 다시 확인'
        : position == null
        ? null
        : _describe(position);
    final theme = Theme.of(context);
    final inaccurate =
        !_loading &&
        position != null &&
        position.accuracy > _inaccurateAccuracyMeters;
    final statusColor = inaccurate
        ? theme.colorScheme.error
        : theme.colorScheme.onSurfaceVariant;
    // 로그인할 때 화면이 밀리지 않도록 로그아웃 상태에서도 자리를 유지한다.
    return Visibility(
      visible: isLoggedIn,
      maintainSize: true,
      maintainAnimation: true,
      maintainState: true,
      child: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Center(
          child: TextButton(
            key: const ValueKey('home-location-status'),
            onPressed: _loading
                ? null
                : () => unawaited(_handleManualRefresh()),
            // 큰 글자나 좁은 폭에서 두 줄이 돼도 푸터 높이가 흔들리지 않게 한다.
            style: TextButton.styleFrom(minimumSize: const Size(44, 48)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    status ?? '위치 확인',
                    textAlign: TextAlign.center,
                    style: status == null
                        ? null
                        : theme.textTheme.bodySmall?.copyWith(
                            color: statusColor,
                          ),
                  ),
                ),
                // 누르면 다시 확인할 수 있음을 알린다.
                if (status != null && !_loading) ...[
                  const SizedBox(width: 4),
                  Icon(Icons.refresh_rounded, size: 16, color: statusColor),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
