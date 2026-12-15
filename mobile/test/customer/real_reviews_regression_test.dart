import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/location/user_location_provider.dart';
import 'package:mobile/features/customer/booking/domain/entities/booking_provider_candidate_entity.dart';
import 'package:mobile/features/customer/catalog/domain/entities/nearby_technician_entity.dart';
import 'package:mobile/features/customer/catalog/domain/entities/service_item_entity.dart';
import 'package:mobile/features/customer/catalog/presentation/providers/service_detail_provider.dart';
import 'package:mobile/features/customer/catalog/presentation/screens/service_detail_screen.dart';
import 'package:mobile/features/customer/catalog/presentation/widgets/category_service_card.dart';
import 'package:mobile/features/customer/discovery/data/provider_discovery_repository.dart';
import 'package:mobile/features/customer/discovery/domain/provider_search_request.dart';
import 'package:mobile/features/provider/reviews/data/provider_reviews_repository.dart';
import 'package:mobile/features/provider/reviews/domain/provider_review.dart';
import 'package:mobile/features/shared/profile/data/datasources/partner_profile_remote_datasource.dart';
import 'package:mobile/features/shared/profile/domain/entities/partner_public_profile_entity.dart';
import 'package:mobile/features/shared/profile/presentation/widgets/public_profile/public_profile_reviews_tab.dart';

class _FixedLocation extends UserLocationNotifier {
  _FixedLocation(UserLocationModel initial) {
    state = initial;
  }
}

class _FakeDiscoveryRepo implements ProviderDiscoveryRepository {
  final List<BookingProviderCandidateEntity> candidates;
  _FakeDiscoveryRepo(this.candidates);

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

class _FakeReviewsRepo extends ProviderReviewsRepository {
  _FakeReviewsRepo() : super(Dio());

  @override
  Future<ProviderReviewPage> list(
    String providerId, {
    String? cursor,
    CancelToken? cancelToken,
  }) async {
    return ProviderReviewPage(
      count: 6,
      averageRating: 4.8,
      reviews: [
        ProviderReview(
          id: 'rev-6',
          rating: 4,
          comment: 'Làm kỹ, đúng hẹn',
          createdAt: DateTime(2026, 11, 1),
          assignedMemberName: 'Nguyễn Minh',
        ),
      ],
      nextCursor: null,
    );
  }
}

class _SetupDio extends Fake implements Dio {
  @override
  Future<Response<T>> get<T>(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onReceiveProgress,
  }) async {
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      statusCode: 200,
      data: {
        'success': true,
        'data': {
          'id': 'prov-1',
          'displayName': 'Spa Hoa Mai',
          'avatarUrl': 'https://example.com/avatar.jpg',
          'biography': 'Chăm sóc tận tâm',
          'status': 'ACTIVE',
          'serviceAreaName': 'Quận 1',
          'serviceRadiusKm': 8,
          'providerType': 'INDIVIDUAL',
          'services': const [],
          'workingHours': const [],
          'stats': {
            'rating': 4.75,
            'reviewCount': 12,
            'completedOrdersCount': 40,
          },
        },
      } as T,
    );
  }
}

void main() {
  test('NearbyTechnicianEntity parses real reviewSummary without fake rating math', () {
    final unrated = NearbyTechnicianEntity.fromJson({
      'id': 'tech-1',
      'displayName': 'Thợ A',
      'experienceYears': 5,
      'distanceKm': 1.5,
      'reviewSummary': {'count': 0, 'averageRating': null},
    });
    expect(unrated.rating, isNull);
    expect(unrated.reviewCount, 0);

    final rated = NearbyTechnicianEntity.fromJson({
      'id': 'tech-2',
      'displayName': 'Thợ B',
      'experienceYears': 2,
      'distanceKm': 2.0,
      'reviewSummary': {'count': 9, 'averageRating': 4.6},
    });
    expect(rated.rating, 4.6);
    expect(rated.reviewCount, 9);
  });

  testWidgets(
    'CategoryServiceCard shows real rating or honest unrated label instead of 4.9 (320)',
    (tester) async {
      const unratedService = ServiceItemEntity(
        id: 'srv-1',
        code: 'C1',
        name: 'Cắt tóc nữ',
        slug: 'cat-toc-nu',
        minPriceAmount: 100000,
        maxPriceAmount: 200000,
        category: ServiceCategorySummaryEntity(
          id: 'c1',
          code: 'HAIR',
          name: 'Tóc',
          slug: 'toc',
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CategoryServiceCard(
              service: unratedService,
              onBookNow: () {},
            ),
          ),
        ),
      );

      expect(find.text('4.9'), findsNothing);
      expect(find.text('(320)'), findsNothing);
      expect(find.text('Chưa có đánh giá'), findsOneWidget);

      final ratedService = ServiceItemEntity.fromJson({
        ...unratedService.toJson(),
        'category': {'id': 'c1', 'code': 'HAIR', 'name': 'Tóc', 'slug': 'toc'},
        'reviewSummary': {'count': 15, 'averageRating': 4.7},
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CategoryServiceCard(
              service: ratedService,
              onBookNow: () {},
            ),
          ),
        ),
      );

      expect(find.text('4.7'), findsOneWidget);
      expect(find.text('(15)'), findsOneWidget);
    },
  );

  testWidgets(
    'ServiceDetailScreen renders real service review summary, review list, and specialist ratings',
    (tester) async {
      final service = ServiceItemEntity.fromJson({
        'id': 'srv-1',
        'code': 'NAIL',
        'name': 'Sơn Gel Hàn Quốc',
        'slug': 'son-gel-han-quoc',
        'minPriceAmount': 120000,
        'maxPriceAmount': 220000,
        'defaultDurationMinutes': 45,
        'category': {'id': 'c1', 'code': 'NAIL', 'name': 'Nail', 'slug': 'nail'},
        'reviewSummary': {'count': 8, 'averageRating': 4.75},
        'reviews': [
          {
            'id': 'r-1',
            'rating': 5,
            'comment': 'Sơn rất bền màu và đẹp!',
            'createdAt': '2026-11-25T10:00:00.000Z',
            'customerName': 'Lan Anh',
          },
        ],
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            serviceDetailBySlugProvider('son-gel-han-quoc')
                .overrideWith((ref) async => service),
            userLocationProvider.overrideWith(
              (ref) => _FixedLocation(
                const UserLocationModel(
                  isLoaded: true,
                  hasPermission: true,
                  serviceEnabled: true,
                  latitude: 10.7731,
                  longitude: 106.703,
                ),
              ),
            ),
            providerDiscoveryRepositoryProvider.overrideWithValue(
              _FakeDiscoveryRepo(const [
                BookingProviderCandidateEntity(
                  id: 'prov-1',
                  providerServiceId: 'ps-1',
                  displayName: 'Hoàng Yến',
                  distanceKm: 1.5,
                  priceAmount: 150000,
                  rating: 4.9,
                  reviewCount: 11,
                  available: true,
                ),
              ]),
            ),
          ],
          child: const MaterialApp(
            home: ServiceDetailScreen(serviceSlug: 'son-gel-han-quoc'),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('4.8 (8 đánh giá)'), findsOneWidget);
      expect(find.text('Đánh giá từ khách hàng'), findsOneWidget);
      expect(find.text('Lan Anh'), findsOneWidget);
      expect(find.text('Sơn rất bền màu và đẹp!'), findsOneWidget);
      expect(find.text('4.9'), findsOneWidget);
      expect(find.text('(11)'), findsOneWidget);
    },
  );

  testWidgets(
    'PublicProfileReviewsTab loads additional reviews when reviewCount > initial 5',
    (tester) async {
      final profile = PartnerPublicProfileEntity(
        id: 'prov-1',
        displayName: 'Spa Hoa Mai',
        biography: 'Tận tâm',
        experienceYears: 4,
        serviceAreaName: 'Quận 1',
        serviceRadiusKm: 5,
        rating: 4.8,
        reviewCount: 6,
        reviews: List.generate(
          5,
          (i) => PublicReviewItemEntity(
            id: 'rev-$i',
            rating: 5,
            comment: 'Đánh giá số $i',
            createdAt: DateTime(2026, 11, 20 - i),
            customerName: 'Khách $i',
          ),
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            providerReviewsRepositoryProvider.overrideWithValue(
              _FakeReviewsRepo(),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: PublicProfileReviewsTab(profile: profile),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Xem thêm đánh giá'), findsOneWidget);
      await tester.ensureVisible(find.text('Xem thêm đánh giá'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xem thêm đánh giá'));
      await tester.pumpAndSettle();

      expect(find.text('Làm kỹ, đúng hẹn'), findsOneWidget);
      expect(find.text('Chuyên viên thực hiện: Nguyễn Minh'), findsOneWidget);
    },
  );

  test('PartnerProfileRemoteDataSource parses real rating, reviewCount, and completedOrdersCount', () async {
    final ds = DioPartnerProfileRemoteDataSource(_SetupDio());
    final profile = await ds.getProfile();

    expect(profile, isNotNull);
    expect(profile!.avatarUrl, 'https://example.com/avatar.jpg');
    expect(profile.biography, 'Chăm sóc tận tâm');
    expect(profile.isVerified, isTrue);
    expect(profile.rating, 4.75);
    expect(profile.reviewCount, 12);
    expect(profile.completedBookings, 40);
  });
}
