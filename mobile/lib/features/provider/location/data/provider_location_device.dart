import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

Future<Position> captureProviderPosition(bool requestPermission) async {
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw StateError('Hãy bật định vị trước khi nhận đơn.');
  }
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied && requestPermission) {
    permission = await Geolocator.requestPermission();
  }
  if (permission != LocationPermission.always &&
      permission != LocationPermission.whileInUse) {
    throw StateError('Hãy cấp quyền vị trí để nhận đơn.');
  }
  final lastKnown = await Geolocator.getLastKnownPosition(
    forceAndroidLocationManager: const bool.fromEnvironment(
      'LAMBE_FORCE_ANDROID_LOCATION_MANAGER',
    ),
  );
  if (lastKnown != null &&
      lastKnown.accuracy <= 100 &&
      DateTime.now().difference(lastKnown.timestamp).inSeconds <= 25) {
    return lastKnown;
  }
  try {
    return await Geolocator.getCurrentPosition(
      locationSettings: defaultTargetPlatform == TargetPlatform.android
          ? AndroidSettings(
              accuracy: LocationAccuracy.high,
              forceLocationManager: const bool.fromEnvironment(
                'LAMBE_FORCE_ANDROID_LOCATION_MANAGER',
              ),
              timeLimit: const Duration(seconds: 12),
            )
          : const LocationSettings(
              accuracy: LocationAccuracy.high,
              timeLimit: Duration(seconds: 12),
            ),
    );
  } on TimeoutException {
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 4),
        ),
      );
    } on TimeoutException {
      final fallback = await Geolocator.getLastKnownPosition(
        forceAndroidLocationManager: const bool.fromEnvironment(
          'LAMBE_FORCE_ANDROID_LOCATION_MANAGER',
        ),
      );
      if (fallback != null &&
          fallback.accuracy <= 100 &&
          DateTime.now().difference(fallback.timestamp).inSeconds <= 55) {
        return fallback;
      }
      throw StateError(
        'Không có tọa độ GPS mới. Nếu dùng máy ảo, hãy gửi vị trí trong Location của Emulator rồi thử lại.',
      );
    }
  }
}

Stream<Position> watchProviderPositions(bool high) =>
    Geolocator.getPositionStream(
      locationSettings: defaultTargetPlatform == TargetPlatform.android
          ? AndroidSettings(
              accuracy: LocationAccuracy.high,
              forceLocationManager: const bool.fromEnvironment(
                'LAMBE_FORCE_ANDROID_LOCATION_MANAGER',
              ),
              distanceFilter: 0,
              intervalDuration: Duration(seconds: high ? 3 : 20),
              foregroundNotificationConfig: const ForegroundNotificationConfig(
                notificationTitle: 'Lambe đang bật nhận đơn',
                notificationText:
                    'Vị trí đang được dùng để nhận đơn và theo dõi hành trình.',
                notificationChannelName: 'Vị trí đối tác Lambe',
                setOngoing: true,
                enableWakeLock: true,
              ),
            )
          : defaultTargetPlatform == TargetPlatform.iOS
          ? AppleSettings(
              accuracy: LocationAccuracy.high,
              distanceFilter: 0,
              pauseLocationUpdatesAutomatically: false,
              allowBackgroundLocationUpdates: true,
              showBackgroundLocationIndicator: true,
            )
          : LocationSettings(
              accuracy: high ? LocationAccuracy.high : LocationAccuracy.medium,
              distanceFilter: high ? 10 : 0,
            ),
    );

/// Keep the Dart engine hosting the existing location service alive after an
/// Android task is removed, without persisting credentials or starting a second GPS sensor.
const _providerDevice = MethodChannel('com.lambe.mobile/provider_location');

bool get _isAndroid =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

Future<bool> prepareProviderLocationEngine() async {
  if (!_isAndroid) return false;
  try {
    return await _providerDevice.invokeMethod<bool>('prepareEngine') ?? false;
  } on PlatformException catch (error) {
    debugPrint('Unable to prepare provider location service: $error');
    return false;
  } on MissingPluginException {
    return false;
  }
}

Future<void> retainProviderLocationEngine(bool retain) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
  try {
    await _providerDevice.invokeMethod<void>('retainEngine', retain);
  } on PlatformException catch (error) {
    debugPrint('Unable to update provider engine retention: $error');
  } on MissingPluginException {
    // Widget tests and unsupported hosts do not have a native Activity.
  }
}

Future<String?> providerOrderAlertIssue() async {
  if (!_isAndroid) return null;
  try {
    return await _providerDevice.invokeMethod<String>('orderAlertIssue');
  } on PlatformException catch (error) {
    debugPrint('Unable to check provider order alerts: $error');
  } on MissingPluginException {
    // Unsupported host or test.
  }
  return null;
}

Future<void> openProviderOrderAlertSettings(String issue) async {
  if (!_isAndroid) return;
  try {
    await _providerDevice.invokeMethod<void>('openOrderAlertSettings', issue);
  } on PlatformException catch (error) {
    debugPrint('Unable to open provider order alert settings: $error');
  } on MissingPluginException {
    // Unsupported host or test.
  }
}
