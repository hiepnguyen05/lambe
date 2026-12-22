import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/features/customer/booking/domain/entities/provider_booking_entry.dart';
import 'package:mobile/features/customer/catalog/domain/entities/service_filter_params.dart';
import 'package:mobile/features/customer/catalog/domain/entities/service_item_entity.dart';
import 'package:mobile/features/customer/catalog/domain/repositories/catalog_repository.dart';
import 'package:mobile/features/customer/catalog/presentation/providers/catalog_providers.dart';
import 'package:mobile/features/shared/profile/application/favorite_providers_notifier.dart';
import 'package:mobile/features/shared/profile/di/partner_profile_providers.dart';
import 'package:mobile/features/shared/profile/domain/entities/partner_public_profile_entity.dart';
import 'package:mobile/features/shared/profile/presentation/screens/partner_public_profile_screen.dart';

void main() {
  testWidgets(
    'booking multiple mixed-category services from a public profile preserves all offerings and provider pricing',
    (tester) async {
      const profile = PartnerPublicProfileEntity(
        id: 'provider',
        displayName: 'Thợ tóc',
        biography: 'Tóc nam',
        experienceYears: 3,
        serviceAreaName: 'Hà Nội',
        serviceRadiusKm: 10,
        isOnline: true,
        services: [
          PublicServiceItemEntity(
            id: 'offering-1',
            serviceId: 'hair-1',
            name: 'Cắt tóc nam',
            slug: 'cat-toc-nam',
            categoryName: 'Tóc',
            categorySlug: 'toc',
            priceAmount: 150000,
            durationMinutes: 45,
          ),
          PublicServiceItemEntity(
            id: 'offering-2',
            serviceId: 'nail-2',
            name: 'Sơn móng tay',
            slug: 'son-mong-tay',
            categoryName: 'Móng',
            categorySlug: 'nail',
            priceAmount: 90000,
            durationMinutes: 30,
          ),
        ],
      );
      ProviderBookingEntry? received;
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, __) =>
                const PartnerPublicProfileScreen(providerId: 'provider'),
          ),
          GoRoute(
            path: '/booking/config',
            builder: (_, state) {
              received = state.extra as ProviderBookingEntry;
              return const Scaffold(body: Text('Cấu hình đặt lịch'));
            },
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            publicPartnerProfileProvider('provider')
                .overrideWith((ref) async => profile),
            favoriteProvidersProvider.overrideWith(
              (ref) => FavoriteProvidersNotifier(),
            ),
            catalogRepositoryProvider.overrideWithValue(_Catalog()),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      // Select across categories by tapping each explicitly visible service card.
      for (final name in ['Cắt tóc nam', 'Sơn móng tay']) {
        await tester.scrollUntilVisible(
          find.text(name),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text(name));
        await tester.pumpAndSettle();
      }

      expect(find.text('2 dịch vụ'), findsOneWidget);
      expect(find.text('240.000đ'), findsOneWidget);

      await tester.tap(find.text('Đặt lịch'));
      await tester.pumpAndSettle();

      expect(find.text('Cấu hình đặt lịch'), findsOneWidget);
      expect(received?.providerId, 'provider');
      expect(received?.isOnline, isTrue);
      expect(received?.providerServiceId, 'offering-1');
      expect(received?.providerServiceIds, ['offering-1', 'offering-2']);
      expect(received?.service.id, 'hair-1');
      expect(received?.additionalServices.map((s) => s.id).toList(), [
        'nail-2',
      ]);
      expect(received?.priceAmount, 240000);
      expect(received?.offeringPricesByService['hair-1'], 150000);
      expect(received?.offeringPricesByService['nail-2'], 90000);
      expect(received?.availableServices.map((s) => s.category.slug), [
        'toc',
        'nail',
      ]);
    },
  );
}

class _Catalog implements CatalogRepository {
  @override
  Future<ServiceItemEntity> getServiceBySlug(String slug) async {
    if (slug == 'son-mong-tay') {
      return const ServiceItemEntity(
        id: 'nail-2',
        code: 'NAIL_POLISH',
        name: 'Sơn móng tay',
        slug: 'son-mong-tay',
        minPriceAmount: 80000,
        maxPriceAmount: 150000,
        defaultDurationMinutes: 30,
        category: ServiceCategorySummaryEntity(
          id: 'category-nail',
          code: 'NAIL',
          name: 'Móng',
          slug: 'nail',
        ),
      );
    }
    return ServiceItemEntity(
      id: 'hair-1',
      code: 'HAIR',
      name: 'Cắt tóc nam',
      slug: slug,
      minPriceAmount: 100000,
      maxPriceAmount: 200000,
      defaultDurationMinutes: 45,
      category: const ServiceCategorySummaryEntity(
        id: 'category',
        code: 'HAIR',
        name: 'Tóc',
        slug: 'toc',
      ),
    );
  }

  @override
  Future<List<ServiceItemEntity>> getServices(
    ServiceFilterParams params,
  ) async => [];

  @override
  Future<ServiceReviewsPage> getServiceReviews(
    String slug, {
    String? cursor,
    int limit = 20,
  }) async => const ServiceReviewsPage(count: 0, reviews: []);
}
