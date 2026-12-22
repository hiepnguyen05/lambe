import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/core/location/user_location_provider.dart';
import 'package:mobile/features/customer/booking/domain/entities/booking_provider_candidate_entity.dart';
import 'package:mobile/features/customer/booking/domain/entities/provider_booking_entry.dart';
import 'package:mobile/features/customer/catalog/domain/entities/service_filter_params.dart';
import 'package:mobile/features/customer/catalog/domain/entities/service_item_entity.dart';
import 'package:mobile/features/customer/catalog/domain/repositories/catalog_repository.dart';
import 'package:mobile/features/customer/catalog/presentation/providers/catalog_providers.dart';
import 'package:mobile/features/customer/catalog/presentation/providers/selected_services_provider.dart';
import 'package:mobile/features/customer/catalog/presentation/providers/service_detail_provider.dart';
import 'package:mobile/features/customer/catalog/presentation/screens/service_detail_screen.dart';
import 'package:mobile/features/customer/catalog/presentation/widgets/detail/service_detail_bottom_bar.dart';
import 'package:mobile/features/customer/discovery/data/provider_discovery_repository.dart';
import 'package:mobile/features/customer/discovery/domain/provider_search_request.dart';
import 'package:mobile/features/shared/profile/domain/entities/partner_public_profile_entity.dart';

class _FakeCatalogRepo extends Fake implements CatalogRepository {
  final ServiceReviewsPage page;
  _FakeCatalogRepo(this.page);

  @override
  Future<List<ServiceItemEntity>> getServices(
    ServiceFilterParams params,
  ) async => const [];

  @override
  Future<ServiceReviewsPage> getServiceReviews(
    String slug, {
    String? cursor,
    int limit = 20,
  }) async => page;
}

class _FixedLocation extends UserLocationNotifier {
  _FixedLocation(UserLocationModel initial) {
    state = initial;
  }
}

class _FakeDiscoveryRepo implements ProviderDiscoveryRepository {
  final List<BookingProviderCandidateEntity> candidates;
  _FakeDiscoveryRepo([this.candidates = const []]);

  @override
  Future<List<BookingProviderCandidateEntity>> search(
    ProviderSearchRequest request, {
    CancelToken? cancelToken,
  }) async => candidates;

  @override
  Future<List<BookingProviderCandidateEntity>> searchNearbyHome(
    NearbyHomeRequest request, {
    CancelToken? cancelToken,
  }) async => candidates;
}

void main() {
  const testService = ServiceItemEntity(
    id: 'srv_nail_korean',
    code: 'NAIL_KOREAN',
    slug: 'son-gel-han-quoc-cat-da',
    name: 'Sơn Gel Hàn Quốc & Cắt Da',
    description: 'Chăm sóc cắt da sạch sẽ, định hình móng chuẩn phom và sơn gel bền đẹp công nghệ Hàn Quốc giữ màu 3–4 tuần ngay tại không gian thoải mái của bạn.',
    coverImageUrl: 'https://example.com/nail.jpg',
    defaultDurationMinutes: 45,
    minPriceAmount: 120000,
    maxPriceAmount: 200000,
    requiresCertificate: true,
    category: ServiceCategorySummaryEntity(
      id: 'cat_nail',
      code: 'nail',
      name: 'Nail',
      slug: 'nail',
    ),
  );

  const testCandidate = BookingProviderCandidateEntity(
    id: 'provider-1',
    providerServiceId: 'ps-1',
    displayName: 'Lê Hoàng Yến',
    distanceKm: 2.5,
    priceAmount: 120000,
    durationMinutes: 45,
    rating: 4.8,
    reviewCount: 24,
    available: true,
  );

  const testLocation = UserLocationModel(
    isLoaded: true,
    hasPermission: true,
    serviceEnabled: true,
    latitude: 10.7731,
    longitude: 106.703,
  );

  testWidgets(
    'ServiceDetailScreen renders catalog detail and nearby specialist cards',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            serviceDetailBySlugProvider('son-gel-han-quoc-cat-da')
                .overrideWith((ref) async => testService),
            userLocationProvider.overrideWith((ref) => _FixedLocation(testLocation)),
            providerDiscoveryRepositoryProvider.overrideWithValue(
              _FakeDiscoveryRepo([testCandidate]),
            ),
          ],
          child: const MaterialApp(
            home: ServiceDetailScreen(
              serviceSlug: 'son-gel-han-quoc-cat-da',
              initialService: testService,
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Verify Title & Hero duration
      expect(find.text('Chi tiết dịch vụ'), findsOneWidget);
      expect(find.text('Sơn Gel Hàn Quốc & Cắt Da'), findsOneWidget);
      expect(find.text('45 phút'), findsOneWidget);
      expect(find.text('Phổ biến nhất'), findsOneWidget);

      // Verify Meta and Price in Overview Card
      expect(find.text('Tiệt trùng chuẩn Y tế'), findsNothing);
      expect(find.text('Đến tận nhà trong 30p'), findsNothing);
      expect(find.textContaining('120.000₫'), findsOneWidget);
      final descriptionWidget = tester.widget<Text>(
        find.text(testService.description!),
      );
      expect(descriptionWidget.textAlign, TextAlign.justify);

      // Verify 4-step procedure
      expect(find.text('Quy trình thực hiện chuẩn'), findsOneWidget);
      expect(find.text('4 bước an tâm'), findsOneWidget);

      // Verify real specialists section
      expect(find.text('Chuyên viên đang hoạt động gần bạn'), findsOneWidget);
      expect(find.text('Lê Hoàng Yến'), findsOneWidget);

      // Verify bottom booking bar
      expect(find.text('Đặt lịch ngay'), findsOneWidget);
    },
  );

  testWidgets(
    'ServiceDetailScreen displays empty state when no nearby technicians exist',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            serviceDetailBySlugProvider('son-gel-han-quoc-cat-da')
                .overrideWith((ref) async => testService),
            userLocationProvider.overrideWith((ref) => _FixedLocation(testLocation)),
            providerDiscoveryRepositoryProvider.overrideWithValue(
              _FakeDiscoveryRepo([]),
            ),
          ],
          child: const MaterialApp(
            home: ServiceDetailScreen(
              serviceSlug: 'son-gel-han-quoc-cat-da',
              initialService: testService,
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // When technicians list is empty, empty message is shown
      expect(find.text('Chuyên viên đang hoạt động gần bạn'), findsOneWidget);
      expect(find.text('Hoàng Vũ Beauty'), findsNothing);
      expect(find.text('Lê Hoàng Yến'), findsNothing);
      expect(
        find.textContaining('Chưa có chuyên viên phù hợp đang hoạt động'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'ServiceDetailScreen places specialists above reviews, caps each at 5 inline, and opens Xem tất cả sheets',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2600);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final sevenCandidates = List.generate(
        7,
        (i) => BookingProviderCandidateEntity(
          id: 'provider-${i + 1}',
          providerServiceId: 'ps-${i + 1}',
          displayName: 'Chuyên viên ${i + 1}',
          distanceKm: 1.0 + i * 0.5,
          priceAmount: 120000 + i * 10000,
          durationMinutes: 45,
          rating: 4.9,
          reviewCount: 5 + i,
          available: true,
        ),
      );

      final sevenReviews = List.generate(
        7,
        (i) => PublicReviewItemEntity(
          id: 'rev-${i + 1}',
          rating: 5,
          comment: 'Nhận xét số ${i + 1}',
          createdAt: DateTime(2026, 11, 20 - i),
          customerName: 'Khách hàng ${i + 1}',
        ),
      );

      final richService = ServiceItemEntity(
        id: 'srv_nail_korean',
        code: 'NAIL_KOREAN',
        slug: 'son-gel-han-quoc-cat-da',
        name: 'Sơn Gel Hàn Quốc & Cắt Da',
        defaultDurationMinutes: 45,
        minPriceAmount: 120000,
        maxPriceAmount: 200000,
        rating: 4.9,
        reviewCount: 7,
        reviews: sevenReviews.take(5).toList(),
        category: const ServiceCategorySummaryEntity(
          id: 'cat_nail',
          code: 'nail',
          name: 'Nail',
          slug: 'nail',
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            serviceDetailBySlugProvider(
              'son-gel-han-quoc-cat-da',
            ).overrideWith((ref) async => richService),
            catalogRepositoryProvider.overrideWithValue(
              _FakeCatalogRepo(
                ServiceReviewsPage(
                  count: 7,
                  averageRating: 4.9,
                  reviews: sevenReviews,
                ),
              ),
            ),
            userLocationProvider.overrideWith(
              (ref) => _FixedLocation(testLocation),
            ),
            providerDiscoveryRepositoryProvider.overrideWithValue(
              _FakeDiscoveryRepo(sevenCandidates),
            ),
          ],
          child: const MaterialApp(
            home: ServiceDetailScreen(
              serviceSlug: 'son-gel-han-quoc-cat-da',
              initialService: testService,
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // 1. Chuyên viên gần bạn nằm phía trên Đánh giá từ khách hàng
      final specialistsTitle = find.text('Chuyên viên đang hoạt động gần bạn');
      final reviewsTitle = find.text('Đánh giá từ khách hàng');
      expect(specialistsTitle, findsOneWidget);
      expect(reviewsTitle, findsOneWidget);
      expect(
        tester.getTopLeft(specialistsTitle).dy <
            tester.getTopLeft(reviewsTitle).dy,
        isTrue,
      );

      // 2. Hiển thị tối đa 5 chuyên viên và 5 đánh giá trên màn chi tiết
      expect(find.text('Chuyên viên 1'), findsOneWidget);
      expect(find.text('Chuyên viên 5'), findsOneWidget);
      expect(find.text('Chuyên viên 6'), findsNothing);
      expect(find.text('Chuyên viên 7'), findsNothing);

      expect(find.text('Khách hàng 1'), findsOneWidget);
      expect(find.text('Khách hàng 5'), findsOneWidget);
      expect(find.text('Khách hàng 6'), findsNothing);
      expect(find.text('Khách hàng 7'), findsNothing);

      Future<void> pumpFrames() async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
      }

      // 3. Có nút Xem tất cả cho mỗi phần -> bấm mở đầy đủ 7 chuyên viên
      final viewAllButtons = find.text('Xem tất cả');
      expect(viewAllButtons, findsNWidgets(2));
      await tester.ensureVisible(viewAllButtons.first);
      await tester.tap(viewAllButtons.first);
      await pumpFrames();
      expect(find.text('Chuyên viên gần bạn (7)'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Chuyên viên 7'),
        300,
        scrollable: find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.text('Chuyên viên 7'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close_rounded));
      await pumpFrames();

      // 4. Bấm Xem tất cả phần đánh giá -> tải và hiển thị đủ 7 đánh giá
      await tester.ensureVisible(viewAllButtons.last);
      await tester.tap(viewAllButtons.last);
      await pumpFrames();
      expect(find.textContaining('Đánh giá từ khách hàng (7'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Khách hàng 7'),
        300,
        scrollable: find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.text('Khách hàng 7'), findsOneWidget);
    },
  );

  testWidgets(
    'ServiceDetailScreen two-pill bottom bar toggles service, hides cart icon & from-price, and opens live sheet',
    (tester) async {
      tester.view.physicalSize = const Size(720, 1560);
      tester.view.devicePixelRatio = 2.0; // 360x780 compact phone width
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const otherNailService = ServiceItemEntity(
        id: 'srv_nail_care',
        code: 'NAIL_CARE',
        slug: 'cat-da-duong-mong',
        name: 'Cắt Da Dưỡng Móng',
        defaultDurationMinutes: 30,
        minPriceAmount: 80000,
        maxPriceAmount: 120000,
        category: ServiceCategorySummaryEntity(
          id: 'cat_nail',
          code: 'nail',
          name: 'Nail',
          slug: 'nail',
        ),
      );

      BookingConfigEntry? receivedEntry;
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, __) => const ServiceDetailScreen(
              serviceSlug: 'son-gel-han-quoc-cat-da',
              initialService: testService,
            ),
          ),
          GoRoute(
            path: '/booking/config',
            builder: (_, state) {
              receivedEntry = state.extra as BookingConfigEntry;
              return const Scaffold(body: Text('Booking Config'));
            },
          ),
        ],
      );
      addTearDown(router.dispose);

      final selectedNotifier = SelectedServicesNotifier();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            serviceDetailBySlugProvider('son-gel-han-quoc-cat-da')
                .overrideWith((ref) async => testService),
            userLocationProvider.overrideWith(
              (ref) => _FixedLocation(testLocation),
            ),
            providerDiscoveryRepositoryProvider.overrideWithValue(
              _FakeDiscoveryRepo([]),
            ),
            selectedServicesProvider.overrideWith((ref) => selectedNotifier),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      final bottomBarFinder = find.byType(ServiceDetailBottomBar);

      // Clean 2-pill bar without shopping bag icon or summary strip when empty
      expect(find.text('Thêm dịch vụ'), findsOneWidget);
      expect(find.text('Đặt lịch ngay'), findsOneWidget);
      expect(find.byIcon(Icons.shopping_bag_outlined), findsNothing);
      expect(find.byIcon(Icons.shopping_bag_rounded), findsNothing);
      expect(
        find.descendant(of: bottomBarFinder, matching: find.text('Xem')),
        findsNothing,
      );

      // Tap "Thêm dịch vụ" -> switches to "Đã thêm" and reveals summary strip without price
      await tester.tap(find.text('Thêm dịch vụ'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Đã thêm'), findsOneWidget);
      expect(find.text('Xem'), findsOneWidget);
      expect(
        find.descendant(
          of: bottomBarFinder,
          matching: find.textContaining('1 dịch vụ đã chọn'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: bottomBarFinder,
          matching: find.textContaining('từ '),
        ),
        findsNothing,
      );

      // Tap "Xem" -> opens live sheet without "từ ...đ" price or shopping bag icon
      await tester.tap(find.text('Xem'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Dịch vụ đã chọn (1/10)'), findsOneWidget);
      expect(find.text('Đang xem'), findsOneWidget);
      expect(find.textContaining('từ 120.000đ'), findsNothing);
      expect(find.text('Tổng tạm tính'), findsNothing);

      // Remove item live inside sheet -> returns to clean empty state with spa icon
      await tester.tap(find.byTooltip('Xóa dịch vụ'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Chưa có dịch vụ nào được chọn'), findsOneWidget);
      expect(find.byIcon(Icons.spa_outlined), findsOneWidget);

      // Close sheet
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Pre-add another same-category service -> summary strip shows 1, CTA shows (2)
      selectedNotifier.toggle(otherNailService);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(
        find.descendant(
          of: bottomBarFinder,
          matching: find.textContaining('1 dịch vụ đã chọn'),
        ),
        findsOneWidget,
      );
      expect(find.text('Đặt lịch (2)'), findsOneWidget);

      // Tap "Thêm dịch vụ" -> updates summary to 2 services & ~75 phút
      await tester.tap(find.text('Thêm dịch vụ'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Đã thêm'), findsOneWidget);
      expect(
        find.descendant(
          of: bottomBarFinder,
          matching: find.textContaining('2 dịch vụ đã chọn'),
        ),
        findsOneWidget,
      );

      // Open sheet and proceed to booking config with both services
      await tester.tap(find.text('Xem'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Dịch vụ đã chọn (2/10)'), findsOneWidget);
      expect(find.text('Cắt Da Dưỡng Móng'), findsOneWidget);
      expect(find.textContaining('200.000đ'), findsNothing);

      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Đặt lịch (2)'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Booking Config'), findsOneWidget);
      expect(receivedEntry?.services.map((s) => s.id).toList(), [
        'srv_nail_care',
        'srv_nail_korean',
      ]);
    },
  );
}
