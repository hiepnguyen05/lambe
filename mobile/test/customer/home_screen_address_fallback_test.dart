import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/location/user_location_provider.dart';
import 'package:mobile/features/customer/booking/domain/entities/booking_provider_candidate_entity.dart';
import 'package:mobile/features/customer/discovery/data/provider_discovery_repository.dart';
import 'package:mobile/features/customer/discovery/domain/provider_search_request.dart';
import 'package:mobile/features/customer/home/presentation/providers/home_categories_provider.dart';
import 'package:mobile/features/customer/home/presentation/screens/home_screen.dart';
import 'package:mobile/features/shared/address/di/address_providers.dart';
import 'package:mobile/features/shared/address/domain/entities/address_entity.dart';
import 'package:mobile/features/shared/address/domain/repositories/address_repository.dart';
import 'package:mobile/features/shared/auth/di/auth_providers.dart';
import 'package:mobile/features/shared/auth/domain/entities/user_entity.dart';
import 'package:mobile/features/shared/auth/domain/repositories/auth_repository.dart';
import 'package:mobile/features/shared/guidance/application/guidance_controller.dart';
import 'package:mobile/features/shared/guidance/domain/guidance_progress.dart';
import 'package:mobile/features/shared/notifications/domain/repositories/notifications_repository.dart';
import 'package:mobile/features/shared/notifications/presentation/providers/notifications_providers.dart';

class _FakeAuthRepo extends Fake implements AuthRepository {
  @override
  Future<UserEntity?> getCurrentUser() async =>
      const UserEntity(id: 'cust-1', fullName: 'Minh', roles: ['CUSTOMER']);
}

class _FakeAddressRepo extends Fake implements AddressRepository {
  List<AddressEntity> items = const [
    AddressEntity(
      id: 'addr-1',
      label: 'Nhà riêng',
      addressLine: '12 Nguyễn Huệ, Quận 1',
      isDefault: false,
    ),
  ];

  @override
  Future<List<AddressEntity>> getAddresses() async => items;

  @override
  Future<void> deleteAddress(String id) async {
    items = items.where((item) => item.id != id).toList();
  }
}

class _LoadedLocationNotifier extends UserLocationNotifier {
  _LoadedLocationNotifier() {
    state = const UserLocationModel(
      latitude: 10.77,
      longitude: 106.70,
      addressLine: 'Quận 1, TP.HCM',
      isLoaded: true,
      hasPermission: true,
      serviceEnabled: true,
    );
  }

  @override
  Future<UserLocationModel> fetchLocation({
    Duration timeout = const Duration(seconds: 8),
    bool enableStream = false,
  }) async => state;
}

class _FakeDiscoveryRepo extends Fake implements ProviderDiscoveryRepository {
  @override
  Future<List<BookingProviderCandidateEntity>> searchNearbyHome(
    NearbyHomeRequest request, {
    dynamic cancelToken,
  }) async => const [];
}

class _FakeNotificationsRepo extends Fake implements NotificationsRepository {}

class _IdleGuidanceController extends GuidanceController {
  @override
  Future<Map<String, GuidanceProgress>> build() async => const {};
}

void main() {
  testWidgets(
    'falls back to GPS instead of throwing StateError when explicit address is removed',
    (tester) async {
      final addressRepo = _FakeAddressRepo();
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(_FakeAuthRepo()),
          addressRepositoryProvider.overrideWithValue(addressRepo),
          userLocationProvider.overrideWith((_) => _LoadedLocationNotifier()),
          homeCategoriesProvider.overrideWith(
            (_) => Future.value(const <HomeCategoryItem>[]),
          ),
          providerDiscoveryRepositoryProvider.overrideWithValue(
            _FakeDiscoveryRepo(),
          ),
          notificationsRepositoryProvider.overrideWithValue(
            _FakeNotificationsRepo(),
          ),
          guidanceProgressProvider.overrideWith(_IdleGuidanceController.new),
          guidanceBusyProvider.overrideWith((_) => true),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: HomeScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Open location sheet and select saved address 'addr-1'
      await tester.tap(find.text('Quận 1, TP.HCM'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Nhà riêng'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Nhà riêng'), findsOneWidget);

      // Delete the selected address while HomeScreen still holds explicit mode 'addr-1'
      await container.read(addressNotifierProvider.notifier).deleteAddress('addr-1');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(tester.takeException(), isNull);
      expect(find.text('Vị trí hiện tại'), findsOneWidget);
    },
  );
}
