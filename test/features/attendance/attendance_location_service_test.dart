import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hongik_ingan/features/attendance/application/attendance_location_service.dart';

void main() {
  const web = AttendanceLocationService(isWeb: true);
  late _Geolocator geolocator;
  late GeolocatorPlatform previous;

  setUp(() {
    previous = GeolocatorPlatform.instance;
    GeolocatorPlatform.instance = geolocator = _Geolocator();
  });
  tearDown(() => GeolocatorPlatform.instance = previous);

  Matcher failsWith(String message) => throwsA(
    isA<Exception>().having((e) => '$e', 'message', contains(message)),
  );

  test('web asks for permission with the position request itself', () async {
    await web.getUsersLocation();
    expect(geolocator.permissionRequests, 0);
    expect(geolocator.positionRequests, 1);
  });

  test('web does not report an unavailable position as denied', () async {
    geolocator.error = const PositionUpdateException('unavailable');
    await expectLater(web.getUsersLocation(), failsWith('Wi-Fi 연결'));
  });

  test('web reports a refused prompt as a permission problem', () async {
    geolocator.error = const PermissionDeniedException('denied');
    await expectLater(web.getUsersLocation(), failsWith('위치 권한이 필요해요'));
  });

  testWidgets('web leaves time to answer the permission prompt', (
    tester,
  ) async {
    geolocator.pending = Completer<Position>();
    Object? failure;
    unawaited(
      web.getUsersLocation().then<void>(
        (_) {},
        onError: (Object error) => failure = error,
      ),
    );
    await tester.pump(AttendanceLocationService.locationPermissionTimeout);
    expect(failure, isNull);
    await tester.pump(AttendanceLocationService.locationTimeout);
    expect('$failure', contains('위치 권한 확인 시간이 초과됐어요'));
  });

  test('the app still requests permission first', () async {
    await const AttendanceLocationService(isWeb: false).getUsersLocation();
    expect(geolocator.permissionRequests, 1);
  });

  test(
    'app asks confirmation before requesting undecided permission',
    () async {
      var confirmed = 0;
      await expectLater(
        const AttendanceLocationService(isWeb: false).getUsersLocation(
          confirmPermission: () async {
            confirmed++;
            return false;
          },
        ),
        failsWith('출석 확인을 위해 위치 권한이 필요해요'),
      );
      expect(confirmed, 1);
      expect(geolocator.permissionRequests, 0);
      expect(geolocator.positionRequests, 0);

      await const AttendanceLocationService(isWeb: false).getUsersLocation(
        confirmPermission: () async {
          confirmed++;
          return true;
        },
      );
      expect(confirmed, 2);
      expect(geolocator.permissionRequests, 1);
      expect(geolocator.positionRequests, 1);
    },
  );

  test('web asks confirmation before browser permission prompt', () async {
    var confirmed = 0;
    await expectLater(
      web.getUsersLocation(
        confirmPermission: () async {
          confirmed++;
          return false;
        },
      ),
      failsWith('출석 확인을 위해 위치 권한이 필요해요'),
    );
    expect(confirmed, 1);
    expect(geolocator.positionRequests, 0);
  });

  test('skips confirmation when permission is already granted', () async {
    geolocator.permission = LocationPermission.whileInUse;
    var confirmed = 0;
    await const AttendanceLocationService(isWeb: false).getUsersLocation(
      confirmPermission: () async {
        confirmed++;
        return false;
      },
    );
    expect(confirmed, 0);
    expect(geolocator.permissionRequests, 0);
    expect(geolocator.positionRequests, 1);
  });
}

class _Geolocator extends GeolocatorPlatform {
  var permissionRequests = 0;
  var positionRequests = 0;
  var permission = LocationPermission.denied;
  Exception? error;
  Completer<Position>? pending;

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  /// 아직 허용 여부를 묻지 않은 상태.
  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async {
    permissionRequests++;
    return LocationPermission.whileInUse;
  }

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async {
    positionRequests++;
    if (error != null) throw error!;
    if (pending != null) return pending!.future;
    return Position(
      latitude: 37.55,
      longitude: 126.92,
      timestamp: DateTime(2026),
      accuracy: 79,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );
  }
}
