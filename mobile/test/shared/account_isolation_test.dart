import 'package:mobile/features/provider/income/domain/entities/wallet_incident_entity.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mobile/core/storage/secure_storage_service.dart';
import 'package:mobile/features/customer/booking/presentation/providers/booking_draft_provider.dart';
import 'package:mobile/features/customer/catalog/domain/entities/service_item_entity.dart';
import 'package:mobile/features/customer/onboarding/di/onboarding_providers.dart';
import 'package:mobile/features/customer/onboarding/domain/entities/onboarding_options_entity.dart';
import 'package:mobile/features/customer/onboarding/domain/entities/onboarding_preferences.dart';
import 'package:mobile/features/customer/onboarding/domain/repositories/onboarding_repository.dart';
import 'package:mobile/features/provider/income/di/provider_income_providers.dart';
import 'package:mobile/features/provider/income/domain/entities/topup_response_entity.dart';
import 'package:mobile/features/provider/income/domain/entities/wallet_entity.dart';
import 'package:mobile/features/provider/income/domain/entities/wallet_transaction_entity.dart';
import 'package:mobile/features/provider/income/domain/repositories/provider_wallet_repository.dart';
import 'package:mobile/features/provider/location/application/provider_location_coordinator.dart';
import 'package:mobile/features/provider/location/di/provider_location_providers.dart';
import 'package:mobile/features/provider/registration/data/repositories/secure_partner_draft_repository.dart';
import 'package:mobile/features/provider/registration/di/partner_providers.dart';
import 'package:mobile/features/provider/registration/domain/entities/provider_application_entity.dart';
import 'package:mobile/features/provider/registration/domain/entities/provider_application_update.dart';
import 'package:mobile/features/provider/registration/domain/repositories/partner_repository.dart';
import 'package:mobile/features/provider/schedule/di/provider_schedule_providers.dart';
import 'package:mobile/features/provider/schedule/domain/entities/provider_calendar_block_entity.dart';
import 'package:mobile/features/provider/schedule/domain/entities/provider_setup_entity.dart';
import 'package:mobile/features/provider/schedule/domain/entities/provider_working_hour_entity.dart';
import 'package:mobile/features/provider/schedule/domain/repositories/provider_schedule_repository.dart';
import 'package:mobile/features/provider/workspace/di/provider_workspace_providers.dart';
import 'package:mobile/features/provider/workspace/domain/entities/provider_dashboard_entity.dart';
import 'package:mobile/features/provider/workspace/domain/repositories/provider_dashboard_repository.dart';
import 'package:mobile/features/shared/address/di/address_providers.dart';
import 'package:mobile/features/shared/address/domain/entities/address_entity.dart';
import 'package:mobile/features/shared/address/domain/repositories/address_repository.dart';
import 'package:mobile/features/shared/auth/di/auth_providers.dart';
import 'package:mobile/features/shared/auth/domain/entities/user_entity.dart';
import 'package:mobile/features/shared/auth/domain/repositories/auth_repository.dart';
import 'package:mobile/features/shared/profile/di/partner_profile_providers.dart';
import 'package:mobile/features/shared/profile/domain/entities/partner_profile_entity.dart';
import 'package:mobile/features/shared/profile/domain/entities/partner_public_profile_entity.dart';
import 'package:mobile/features/shared/profile/domain/repositories/partner_profile_repository.dart';

class _SwitchingAuthRepo implements AuthRepository {
  UserEntity? user = const UserEntity(id: 'user-a', roles: ['PROVIDER']);

  @override
  Future<UserEntity?> getCurrentUser() async => user;

  @override
  Future<void> logout() async {
    user = null;
  }

  @override
  Future<UserEntity> loginWithFirebase(String idToken) async {
    user = UserEntity(id: idToken, roles: const ['PROVIDER']);
    return user!;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _WalletRepo implements ProviderWalletRepository {
  @override
  Future<List<TopUpResponseEntity>> getTopUps({int limit = 50}) async =>
      const [];
  @override
  Future<TopUpResponseEntity> requestReconcile(String id) => getTopUpDetail(id);
  @override
  Future<WalletIncidentEntity> reportIncident(String id, {String? note}) =>
      throw UnimplementedError();
  @override
  Future<List<WalletIncidentEntity>> getIncidents({int page = 1}) async =>
      const [];

  final _SwitchingAuthRepo auth;
  _WalletRepo(this.auth);
  @override
  Future<WalletEntity> getWalletBalance() async => WalletEntity(
    balanceAmount: auth.user?.id == 'user-a' ? 500000 : 120000,
    heldAmount: 0,
    availableAmount: auth.user?.id == 'user-a' ? 500000 : 120000,
    currencyCode: 'VND',
  );
  @override
  Future<List<WalletTransactionEntity>> getTransactions({
    int limit = 50,
    int offset = 0,
  }) async => const [];
  @override
  Future<TopUpResponseEntity> createSepayTopUp(
    double amount, {
    String? idempotencyKey,
  }) => throw UnimplementedError();
  @override
  Future<TopUpResponseEntity> getTopUpDetail(String id) =>
      throw UnimplementedError();
  @override
  Future<TopUpResponseEntity> cancelTopUp(String id) =>
      throw UnimplementedError();
}

class _DashboardRepo implements ProviderDashboardRepository {
  final _SwitchingAuthRepo auth;
  _DashboardRepo(this.auth);
  @override
  Future<bool> getAvailability({CancelToken? cancelToken}) async => false;
  @override
  Future<int> getSetupRadius({CancelToken? cancelToken}) async =>
      auth.user?.id == 'user-a' ? 15 : 6;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ProfileRepo implements PartnerProfileRepository {
  final _SwitchingAuthRepo auth;
  _ProfileRepo(this.auth);
  @override
  Future<PartnerProfileEntity?> getProfile() async => PartnerProfileEntity(
    id: auth.user?.id ?? '',
    displayName: auth.user?.id == 'user-a' ? 'Chuyên viên A' : 'Chuyên viên B',
  );
  @override
  Future<PartnerPublicProfileEntity> getPublicProfile(String providerId) =>
      throw UnimplementedError();
}

class _AddressRepo implements AddressRepository {
  final _SwitchingAuthRepo auth;
  _AddressRepo(this.auth);
  @override
  Future<List<AddressEntity>> getAddresses() async => [
    AddressEntity(
      id: 'addr-${auth.user?.id}',
      addressLine: auth.user?.id == 'user-a'
          ? 'Nhà tài khoản A'
          : 'Nhà tài khoản B',
    ),
  ];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PartnerRepo implements PartnerRepository {
  final _SwitchingAuthRepo auth;
  _PartnerRepo(this.auth);
  @override
  Future<ProviderApplicationEntity?> getLatestApplication() async =>
      ProviderApplicationEntity(
        id: 'app-${auth.user?.id}',
        providerType: 'INDIVIDUAL',
        email: '${auth.user?.id}@lambe.vn',
      );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ScheduleRepo implements ProviderScheduleRepository {
  final _SwitchingAuthRepo auth;
  _ScheduleRepo(this.auth);
  @override
  Future<ProviderSetupEntity> getSetup() async =>
      ProviderSetupEntity(serviceRadiusKm: auth.user?.id == 'user-a' ? 22 : 8);
  @override
  Future<List<ProviderCalendarBlockEntity>> getCalendar({
    required DateTime from,
    required DateTime to,
  }) async => const [];
  @override
  Future<void> updateWorkingHours(
    List<ProviderWorkingHourEntity> workingHours,
  ) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _OnboardingRepo implements OnboardingRepository {
  final _SwitchingAuthRepo auth;
  _OnboardingRepo(this.auth);
  @override
  Future<OnboardingOptionsEntity> getOptions() async =>
      OnboardingOptionsEntity(categories: const []);
  @override
  Future<OnboardingPreferences> getCurrentPreferences() async =>
      OnboardingPreferences(
        gender: auth.user?.id == 'user-a' ? 'FEMALE' : 'MALE',
      );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'account-scoped providers isolate state on logout and account switch',
    () async {
      final authRepo = _SwitchingAuthRepo();
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(authRepo),
          providerWalletRepositoryProvider.overrideWithValue(
            _WalletRepo(authRepo),
          ),
          providerDashboardRepositoryProvider.overrideWithValue(
            _DashboardRepo(authRepo),
          ),
          providerLocationCoordinatorProvider.overrideWith(
            (ref) => ProviderLocationCoordinator(
              locate: (_) async => Position(
                latitude: 10.77,
                longitude: 106.7,
                timestamp: DateTime.now(),
                accuracy: 5,
                altitude: 0,
                altitudeAccuracy: 0,
                heading: 0,
                headingAccuracy: 0,
                speed: 0,
                speedAccuracy: 0,
              ),
              positions: (_) => const Stream.empty(),
              availability: (_) async => false,
              heartbeat: (_, _) async {},
              send: (_, _, _) async => null,
              getOrder: (_, _) async => const {},
            ),
          ),
          partnerProfileRepositoryProvider.overrideWithValue(
            _ProfileRepo(authRepo),
          ),
          addressRepositoryProvider.overrideWithValue(_AddressRepo(authRepo)),
          partnerRepositoryProvider.overrideWithValue(_PartnerRepo(authRepo)),
          providerScheduleRepositoryProvider.overrideWithValue(
            _ScheduleRepo(authRepo),
          ),
          onboardingRepositoryProvider.overrideWithValue(
            _OnboardingRepo(authRepo),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(authNotifierProvider.notifier).refreshSession();

      const service = ServiceItemEntity(
        id: 'svc-1',
        code: 'NAIL',
        name: 'Làm móng',
        slug: 'lam-mong',
        minPriceAmount: 100000,
        maxPriceAmount: 200000,
        currencyCode: 'VND',
        defaultDurationMinutes: 60,
        category: ServiceCategorySummaryEntity(
          id: 'cat-1',
          code: 'NAIL',
          name: 'Móng',
          slug: 'mong',
        ),
      );

      // Load User A data across all 9 providers
      final walletSub = container.listen(
        providerWalletNotifierProvider,
        (_, _) {},
      );
      addTearDown(walletSub.close);
      final dashA = await container.read(providerDashboardProvider.future);
      final profA = await container.read(partnerProfileNotifierProvider.future);
      final addrSub = container.listen(addressNotifierProvider, (_, _) {});
      addTearDown(addrSub.close);
      container
          .read(bookingDraftProvider.notifier)
          .initialize(service: service);
      await container
          .read(partnerNotifierProvider.notifier)
          .loadLatestApplication();
      final schedSub = container.listen(
        providerScheduleNotifierProvider,
        (_, _) {},
      );
      addTearDown(schedSub.close);
      final onbSub = container.listen(onboardingNotifierProvider, (_, _) {});
      addTearDown(onbSub.close);

      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(
        container.read(providerWalletNotifierProvider).wallet?.balanceAmount,
        500000,
      );
      expect(dashA.serviceRadius, 15);
      expect(profA.displayName, 'Chuyên viên A');
      expect(
        container.read(addressNotifierProvider).valueOrNull?.first.addressLine,
        'Nhà tài khoản A',
      );
      expect(container.read(bookingDraftProvider), isNotNull);
      expect(
        container.read(partnerNotifierProvider).valueOrNull?.id,
        'app-user-a',
      );
      expect(
        container
            .read(providerScheduleNotifierProvider)
            .setup
            .valueOrNull
            ?.serviceRadiusKm,
        22,
      );
      expect(container.read(onboardingNotifierProvider).gender, 'FEMALE');

      // Logout: all user state must reset cleanly
      await container.read(authNotifierProvider.notifier).logout();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(container.read(providerWalletNotifierProvider).wallet, isNull);
      expect(container.read(addressNotifierProvider).valueOrNull, isEmpty);
      expect(container.read(bookingDraftProvider), isNull);
      expect(container.read(partnerNotifierProvider).valueOrNull, isNull);
      expect(
        container.read(providerScheduleNotifierProvider).setup.valueOrNull,
        isNull,
      );
      expect(container.read(onboardingNotifierProvider).gender, isNull);
      expect(
        (await container.read(providerDashboardProvider.future)).serviceRadius,
        const ProviderDashboardEntity().serviceRadius,
      );
      expect(
        (await container.read(partnerProfileNotifierProvider.future)).id,
        isEmpty,
      );

      // Login as User B: loads only User B state
      await container
          .read(authNotifierProvider.notifier)
          .loginWithFirebase('user-b');
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(
        container.read(providerWalletNotifierProvider).wallet?.balanceAmount,
        120000,
      );
      expect(
        (await container.read(providerDashboardProvider.future)).serviceRadius,
        6,
      );
      expect(
        (await container.read(partnerProfileNotifierProvider.future))
            .displayName,
        'Chuyên viên B',
      );
      expect(
        container.read(addressNotifierProvider).valueOrNull?.first.addressLine,
        'Nhà tài khoản B',
      );
      expect(
        container
            .read(providerScheduleNotifierProvider)
            .setup
            .valueOrNull
            ?.serviceRadiusKm,
        8,
      );
      expect(container.read(onboardingNotifierProvider).gender, 'MALE');
    },
  );

  test('SecureStorageService.clearAll wipes KYC drafts saved via shared flutterSecureStorageProvider', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final sharedStorage = container.read(flutterSecureStorageProvider);
    final storageService = container.read(secureStorageProvider);
    final draftRepo = SecurePartnerDraftRepository(sharedStorage);

    await draftRepo.save(
      'app-1',
      const ProviderApplicationUpdate(
        email: 'kyc@lambe.vn',
        biography: 'Bio',
        nationalIdNumber: '079095001234',
        taxCode: '8123456789',
      ),
    );
    expect((await draftRepo.load('app-1'))?.nationalIdNumber, '079095001234');

    await storageService.clearAll();
    expect(await draftRepo.load('app-1'), isNull);
  });
}
