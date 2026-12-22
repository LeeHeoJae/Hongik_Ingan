import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hongik_ingan/core/logging/logger.dart';

/// 기기 설정을 바꿔야 해결되는 위치 오류. 앱에서만 사용.
class LocationSettingsException implements Exception {
  const LocationSettingsException(this.message, this.openSettings);

  final String message;
  final Future<bool> Function() openSettings;

  @override
  String toString() => message;
}

class AttendanceLocationService {
  const AttendanceLocationService({this.isWeb = kIsWeb, this._now});

  /// 테스트에서 웹 동작을 확인할 수 있게 주입한다.
  final bool isWeb;
  final DateTime Function()? _now;

  static const locationTimeout = Duration(seconds: 10);
  static const locationPermissionTimeout = Duration(seconds: 30);
  static const lastKnownMaxAge = Duration(seconds: 30);

  /// 권한 팝업 없이 바로 위치를 조회할 수 있는지 확인한다.
  Future<bool> hasGrantedPermission() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled()
          .timeout(locationTimeout);
      if (!serviceEnabled) return false;
      final permission = await Geolocator.checkPermission().timeout(
        locationTimeout,
      );
      return permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always;
    } catch (_) {
      return false;
    }
  }

  /// 사용자의 현재 위치 좌표를 불러옴.
  ///
  /// 권한 요청 창을 띄워야 할 때 [confirmPermission]이 있으면 먼저 확인한다.
  Future<Position> getUsersLocation({
    Future<bool> Function()? confirmPermission,
  }) async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled().timeout(
      locationTimeout,
      onTimeout: _throwLocationTimeout,
    );
    if (!serviceEnabled) {
      if (!isWeb) {
        throw const LocationSettingsException(
          '위치 서비스가 꺼져 있어요.',
          Geolocator.openLocationSettings,
        );
      }
      throw Exception('위치 서비스가 꺼져 있어요.');
    }

    var permission = await Geolocator.checkPermission().timeout(
      locationTimeout,
      onTimeout: _throwLocationTimeout,
    );
    // 웹 플러그인의 requestPermission은 위치를 못 받은 경우도 영구 거부로 알려준다.
    // 그래서 웹은 위치 요청에서 바로 권한을 묻고 오류 종류로 구분한다.
    final asksInBrowser =
        isWeb &&
        (permission == LocationPermission.denied ||
            permission == LocationPermission.unableToDetermine);
    final asksInApp = !isWeb && permission == LocationPermission.denied;
    if ((asksInBrowser || asksInApp) && confirmPermission != null) {
      if (!await confirmPermission()) {
        throw Exception('출석 확인을 위해 위치 권한이 필요해요.');
      }
    }
    if (asksInApp) {
      permission = await Geolocator.requestPermission().timeout(
        locationPermissionTimeout,
        onTimeout: () =>
            throw Exception('위치 권한 확인 시간이 초과됐어요. 위치 권한을 허용한 뒤 다시 시도해 주세요.'),
      );
      if (permission == LocationPermission.denied) {
        throw Exception('출석 확인을 위해 위치 권한이 필요해요.');
      }
    }
    if (permission == LocationPermission.deniedForever) {
      if (!isWeb) {
        throw const LocationSettingsException(
          '위치 권한이 거부돼 있어요. 설정에서 위치 권한을 허용해 주세요.',
          Geolocator.openAppSettings,
        );
      }
      throw Exception('위치 권한이 영구적으로 거부됐어요. 브라우저 또는 기기 설정에서 권한을 허용해 주세요.');
    }

    if (!isWeb) {
      final lastKnown = await _freshLastKnownPosition();
      if (lastKnown != null) return lastKnown;
    }

    final effectiveTimeout = asksInBrowser
        ? locationPermissionTimeout + locationTimeout
        : locationTimeout;
    try {
      final position =
          await Geolocator.getCurrentPosition(
            // 웹 고정밀 요청은 PC에서 느려서 끄고, 최근 위치를 재사용.
            locationSettings: isWeb
                ? WebSettings(
                    accuracy: LocationAccuracy.medium,
                    maximumAge: const Duration(minutes: 1),
                    timeLimit: effectiveTimeout,
                  )
                : const LocationSettings(
                    accuracy: LocationAccuracy.high,
                    timeLimit: locationTimeout,
                  ),
          ).timeout(
            // 브라우저 권한 창에 답할 시간을 더한다.
            effectiveTimeout,
          );
      return position;
    } on TimeoutException {
      if (asksInBrowser &&
          await Geolocator.checkPermission().timeout(
                locationTimeout,
                onTimeout: _throwLocationTimeout,
              ) ==
              LocationPermission.denied) {
        throw Exception(
          '위치 권한 확인 시간이 초과됐어요. 브라우저 또는 기기에서 위치 권한을 허용한 뒤 다시 시도해 주세요.',
        );
      }
      _throwLocationTimeout();
    } on PermissionDeniedException {
      throw Exception(
        isWeb
            ? '위치 권한이 필요해요. 브라우저 또는 기기 설정에서 위치 권한을 허용해 주세요.'
            : '출석 확인을 위해 위치 권한이 필요해요.',
      );
    } catch (e, stack) {
      logMsg(
        '위치 가져오기 실패: $e',
        level: LogLevel.warning,
        error: e,
        stackTrace: stack,
      );
      throw Exception(
        isWeb
            ? '위치를 가져오지 못했어요. Wi-Fi 연결과 기기의 위치 서비스를 확인해 주세요.'
            : '위치를 가져오지 못했어요. 기기의 GPS가 켜져 있는지 확인해 주세요.',
      );
    }
  }

  Future<Position?> _freshLastKnownPosition() async {
    try {
      final position = await Geolocator.getLastKnownPosition().timeout(
        locationTimeout,
      );
      if (position == null) return null;
      final age = (_now ?? DateTime.now)().difference(position.timestamp);
      final validCoordinates =
          position.latitude.isFinite &&
          position.longitude.isFinite &&
          position.latitude >= -90 &&
          position.latitude <= 90 &&
          position.longitude >= -180 &&
          position.longitude <= 180;
      if (!validCoordinates || age.isNegative || age > lastKnownMaxAge) {
        return null;
      }
      return position;
    } catch (_) {
      return null;
    }
  }

  Never _throwLocationTimeout() {
    throw Exception('위치 확인 시간이 초과됐어요. 위치 서비스를 확인한 뒤 다시 시도해 주세요.');
  }
}
