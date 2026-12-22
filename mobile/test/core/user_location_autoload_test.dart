import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/app.dart';
import 'package:mobile/core/routing/app_router.dart';
import 'package:mobile/features/shared/auth/di/auth_providers.dart';
import 'package:mobile/features/shared/auth/domain/entities/user_entity.dart';
import 'package:mobile/features/shared/auth/domain/repositories/auth_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mobile/core/location/user_location_provider.dart';

Position _point({DateTime? timestamp}) => Position(
  latitude: 21.18,
  longitude: 106.07,
  timestamp: timestamp ?? DateTime.now(),
  accuracy: 10,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

class _LocationDevice extends GeolocatorPlatform {
  int calls = 0;
  bool failFirst = false;
  bool failAll = false;
  Position? cached;
  Completer<Position>? pending;

  @override
  Future<bool> isLocationServiceEnabled() async => true;
  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;
  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async => cached;
  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async {
    calls++;
    if (failAll || (failFirst && calls == 1)) {
      throw TimeoutException('GPS cold start');
    }
    return pending == null ? _point() : await pending!.future;
  }
}

class _SessionRepository implements AuthRepository {
  final restored = Completer<UserEntity?>();
  @override
  Future<UserEntity?> getCurrentUser() => restored.future;
  @override
  Future<UserEntity> loginWithGoogle() async =>
      const UserEntity(id: 'user-2', roles: ['PROVIDER']);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CountingLocation extends UserLocationNotifier {
  int attempts = 0;
  @override
  Future<UserLocationModel> fetchLocation({
    Duration timeout = const Duration(seconds: 8),
    bool enableStream = false,
  }) async {
    attempts++;
    return const UserLocationModel(
      isLoaded: true,
      hasPermission: true,
      serviceEnabled: true,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final original = GeolocatorPlatform.instance;
  late _LocationDevice device;
  late UserLocationNotifier notifier;
  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    device = _LocationDevice();
    GeolocatorPlatform.instance = device;
    notifier = UserLocationNotifier();
  });
  tearDown(() {
    notifier.dispose();
    GeolocatorPlatform.instance = original;
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets(
    'restored session and later provider login both acquire GPS without a tap',
    (tester) async {
      final auth = _SessionRepository();
      final location = _CountingLocation();
      final router = GoRouter(
        initialLocation: '/splash',
        routes: [
          GoRoute(path: '/splash', builder: (_, _) => const SizedBox.shrink()),
        ],
      );
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          userLocationProvider.overrideWith((_) => location),
          goRouterProvider.overrideWithValue(router),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(router.dispose);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const LambeApp(),
        ),
      );
      await tester.pump();
      expect(location.attempts, 0);
      auth.restored.complete(
        const UserEntity(id: 'user-1', roles: ['CUSTOMER']),
      );
      await tester.pump();
      await tester.pump();
      expect(location.attempts, 1);
      final notifier = container.read(authNotifierProvider.notifier);
      notifier.expireSession();
      await notifier.loginWithGoogle();
      await tester.pump();
      await tester.pump();
      expect(location.attempts, 2);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  test('startup and home share one in-flight GPS acquisition', () async {
    device.pending = Completer<Position>();
    final first = notifier.fetchLocation();
    final second = notifier.fetchLocation();
    await Future<void>.delayed(Duration.zero);
    expect(device.calls, 1);
    device.pending!.complete(_point());
    final results = await Future.wait([first, second]);
    for (final result in results) {
      expect(result.latitude, 21.18);
      expect(result.longitude, 106.07);
      expect(result.error, isNull);
    }
    expect(device.calls, 1);
  });

  test(
    'cold GPS timeout retries automatically rather than awaiting a tap',
    () async {
      device.failFirst = true;
      final result = await notifier.fetchLocation();
      expect(device.calls, 2);
      expect(result.error, isNull);
      expect(result.latitude, 21.18);
    },
  );

  test(
    'stale cached coordinates are not marked as the current position',
    () async {
      device.failAll = true;
      device.cached = _point(
        timestamp: DateTime.now().subtract(const Duration(hours: 1)),
      );
      final result = await notifier.fetchLocation();
      expect(device.calls, 2);
      expect(result.error, isNotNull);
      expect(result.latitude, isNot(21.18));
    },
  );
}
