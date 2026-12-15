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
    'Android debug provider capture and updates use mock GPS source',
    () async {
      final fake = _FakeGeolocator();
      GeolocatorPlatform.instance = fake;

      await captureProviderPosition(true);
      await watchProviderPositions(false).drain<void>();

      expect(fake.captureSettings, isA<AndroidSettings>());
      expect(fake.lastKnownForceLocationManager, isTrue);
      expect(
        (fake.captureSettings! as AndroidSettings).forceLocationManager,
        isTrue,
      );
      expect(fake.captureSettings!.accuracy, LocationAccuracy.high);
      expect(fake.streamSettings, isA<AndroidSettings>());
      expect(
        (fake.streamSettings! as AndroidSettings).forceLocationManager,
        isTrue,
      );
      expect(fake.streamSettings!.distanceFilter, 0);
      expect(
        (fake.streamSettings! as AndroidSettings).intervalDuration,
        const Duration(seconds: 45),
      );
    },
  );
}
