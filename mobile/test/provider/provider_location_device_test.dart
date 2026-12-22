import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mobile/features/provider/location/data/provider_location_device.dart';

class _FakeGeolocator extends GeolocatorPlatform {
  LocationSettings? captureSettings;
  LocationSettings? streamSettings;
  bool? lastKnownForceLocationManager;

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async {
    lastKnownForceLocationManager = forceLocationManager;
    return null;
  }

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async {
    captureSettings = locationSettings;
    return Position(
      longitude: 106.7,
      latitude: 10.8,
      timestamp: DateTime.now(),
      accuracy: 8,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );
  }

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    streamSettings = locationSettings;
    return const Stream.empty();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final original = GeolocatorPlatform.instance;
  setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.android);
  tearDown(() {
    GeolocatorPlatform.instance = original;
    debugDefaultTargetPlatformOverride = null;
  });

  test(
    'Android navigation requests fresh GPS fixes every three seconds',
    () async {
      final fake = _FakeGeolocator();
      GeolocatorPlatform.instance = fake;
      await watchProviderPositions(true).drain<void>();
      expect(
        (fake.streamSettings! as AndroidSettings).intervalDuration,
        const Duration(seconds: 3),
      );
    },
  );

  test(
    'Android uses fused GPS by default and maintains fresh stationary fixes',
    () async {
      final fake = _FakeGeolocator();
      GeolocatorPlatform.instance = fake;

      await captureProviderPosition(true);
      await watchProviderPositions(false).drain<void>();

      expect(fake.captureSettings, isA<AndroidSettings>());
      expect(fake.lastKnownForceLocationManager, isFalse);
      expect(
        (fake.captureSettings! as AndroidSettings).forceLocationManager,
        isFalse,
      );
      expect(fake.captureSettings!.accuracy, LocationAccuracy.high);
      expect(fake.streamSettings, isA<AndroidSettings>());
      expect(
        (fake.streamSettings! as AndroidSettings).forceLocationManager,
        isFalse,
      );
      expect(fake.streamSettings!.distanceFilter, 0);
      expect(fake.streamSettings!.accuracy, LocationAccuracy.high);
      expect(
        (fake.streamSettings! as AndroidSettings)
            .foregroundNotificationConfig
            ?.enableWakeLock,
        isTrue,
      );
      expect(
        (fake.streamSettings! as AndroidSettings).intervalDuration,
        const Duration(seconds: 20),
      );
    },
  );
}
