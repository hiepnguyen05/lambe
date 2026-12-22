import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/constants/api_endpoints.dart';
import 'package:mobile/core/error/app_failure.dart';
import 'package:mobile/core/location/user_location_provider.dart';
import 'package:mobile/core/storage/secure_storage_service.dart';
import 'package:mobile/features/shared/address/di/address_providers.dart';
import 'package:mobile/features/shared/address/domain/entities/address_entity.dart';
import 'package:mobile/features/shared/address/domain/repositories/address_repository.dart';
import 'package:mobile/features/shared/auth/di/auth_providers.dart';
import 'package:mobile/features/shared/auth/domain/entities/user_entity.dart';
import 'package:mobile/features/shared/auth/domain/repositories/auth_repository.dart';
import 'package:mobile/features/shared/splash/domain/entities/splash_target_route.dart';
import 'package:mobile/features/shared/splash/presentation/providers/splash_notifier.dart';

class _NetworkErrorAuthRepo implements AuthRepository {
  @override
  Future<UserEntity?> getCurrentUser() =>
      throw const NetworkFailure('Mất kết nối');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UnauthenticatedAuthRepo implements AuthRepository {
  @override
  Future<UserEntity?> getCurrentUser() async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CustomerAuthRepo implements AuthRepository {
  @override
  Future<UserEntity?> getCurrentUser() async =>
      const UserEntity(id: 'user-1', roles: ['CUSTOMER']);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ReadyLocation extends UserLocationNotifier {
  int calls = 0;

  @override
  Future<UserLocationModel> fetchLocation({
    Duration timeout = const Duration(seconds: 8),
    bool enableStream = false,
  }) async {
    calls++;
    return const UserLocationModel(isLoaded: true);
  }
}

class _CountingAddressRepo implements AddressRepository {
  int fetches = 0;

  @override
  Future<List<AddressEntity>> getAddresses() async {
    fetches++;
    return [];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _InMemoryStorage implements SecureStorageService {
  String? accessToken;
  String? userId = 'user-1';
  List<String> roles = const [];
  final Map<String, String> appModes = {};

  @override
  Future<String?> getAccessToken() async => accessToken;

  @override
  Future<String?> getUserId() async => userId;

  @override
  Future<List<String>> getUserRoles() async => roles;

  @override
  Future<String?> getAppMode(String userId) async => appModes[userId];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('ApiEndpoints enforces HTTPS only in release mode', () {
    expect(
      ApiEndpoints.isValidBaseUrl('http://10.0.2.2:5000/api', isRelease: false),
      isTrue,
    );
    expect(
      ApiEndpoints.isValidBaseUrl('http://10.0.2.2:5000/api', isRelease: true),
      isFalse,
    );
    expect(
      ApiEndpoints.isValidBaseUrl('https://api.lambe.vn/api', isRelease: true),
      isTrue,
    );
  });

  test(
    'SplashNotifier routes offline provider with stored token to providerHome',
    () async {
      final storage = _InMemoryStorage()
        ..accessToken = 'jwt-token'
        ..roles = const ['CUSTOMER', 'PROVIDER'];
      final location = _ReadyLocation();
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(_NetworkErrorAuthRepo()),
          secureStorageProvider.overrideWithValue(storage),
          userLocationProvider.overrideWith((ref) => location),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(splashNotifierProvider.notifier)
          .bootstrap(minSplashDuration: Duration.zero);

      expect(
        container.read(splashNotifierProvider).targetRoute,
        SplashTargetRoute.providerHome,
      );
      expect(location.calls, 1);
    },
  );

  test(
    'SplashNotifier routes unauthenticated user without token to auth',
    () async {
      final storage = _InMemoryStorage();
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(_UnauthenticatedAuthRepo()),
          secureStorageProvider.overrideWithValue(storage),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(splashNotifierProvider.notifier)
          .bootstrap(minSplashDuration: Duration.zero);

      expect(
        container.read(splashNotifierProvider).targetRoute,
        SplashTargetRoute.auth,
      );
    },
  );

  test('SplashNotifier prefetches customer addresses only once', () async {
    final addresses = _CountingAddressRepo();
    final location = _ReadyLocation();
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(_CustomerAuthRepo()),
        secureStorageProvider.overrideWithValue(_InMemoryStorage()),
        userLocationProvider.overrideWith((ref) => location),
        addressRepositoryProvider.overrideWithValue(addresses),
      ],
    );
    addTearDown(container.dispose);

    await container
        .read(splashNotifierProvider.notifier)
        .bootstrap(minSplashDuration: Duration.zero);

    expect(addresses.fetches, 1);
    expect(location.calls, 0);
  });
}
