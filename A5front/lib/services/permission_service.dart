import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

class PermissionService {
  const PermissionService._();

  static PermissionStatus webLocation(LocationPermission p) =>
      p == LocationPermission.always || p == LocationPermission.whileInUse
      ? PermissionStatus.granted
      : p == LocationPermission.deniedForever
      ? PermissionStatus.permanentlyDenied
      : PermissionStatus.denied;
  static Future<PermissionStatus> getLocationStatus() async {
    if (kIsWeb) {
      try {
        return webLocation(await Geolocator.checkPermission());
      } catch (_) {
        return PermissionStatus.denied;
      }
    }
    return Permission.locationWhenInUse.status;
  }

  static Future<PermissionStatus> getNotificationStatus() {
    return Permission.notification.status;
  }

  static Future<PermissionStatus> requestLocationPermission() async {
    if (kIsWeb) {
      try {
        return webLocation(await Geolocator.requestPermission());
      } catch (_) {
        return PermissionStatus.denied;
      }
    }
    return Permission.locationWhenInUse.request();
  }

  static Future<PermissionStatus> requestNotificationPermission() {
    return Permission.notification.request();
  }

  static Future<bool> isLocationGranted() async {
    final status = await getLocationStatus();
    return status == PermissionStatus.granted;
  }

  static Future<bool> isNotificationGranted() async {
    final status = await getNotificationStatus();
    return status == PermissionStatus.granted;
  }

  /// 배터리 "제한 없음" 확인은 안드로이드에서만 의미가 있다 (날씨 알림 예약이 절전 때문에 밀리지 않게)
  static bool get batterySupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<bool> isBatteryUnrestricted() async {
    if (!batterySupported) return true;
    try {
      return await Permission.ignoreBatteryOptimizations.isGranted;
    } catch (_) {
      return true;
    }
  }

  /// 시스템 창으로 "백그라운드에서 항상 실행 허용"을 묻는다
  static Future<bool> requestBatteryUnrestricted() async {
    if (!batterySupported) return true;
    try {
      return (await Permission.ignoreBatteryOptimizations.request()).isGranted;
    } catch (_) {
      return false;
    }
  }

  static Future<void> openAppPermissionSettings() {
    return openAppSettings();
  }
}
