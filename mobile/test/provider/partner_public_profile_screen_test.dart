import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/features/shared/profile/application/favorite_providers_notifier.dart';
import 'package:mobile/features/shared/profile/di/partner_profile_providers.dart';
import 'package:mobile/features/shared/profile/domain/entities/partner_public_profile_entity.dart';
import 'package:mobile/features/shared/profile/presentation/screens/partner_public_profile_screen.dart';

void main() {
  testWidgets(
    'PartnerPublicProfileScreen renders streamlined UI without redundant details and toggles favorite',
    (tester) async {
      final testProfile = PartnerPublicProfileEntity(
        id: 'prov-001',
        displayName: 'Lê Hoàng Yến',
        biography:
            'Hơn 5 năm kinh nghiệm phục vụ tại các spa cao cấp tại Thảo Điền.',
        experienceYears: 5,
        serviceAreaName: 'Thảo Điền, TP. Thủ Đức',
        serviceRadiusKm: 5,
        isOnline: true,
        completedOrdersCount: 356,
        rating: 4.95,
        reviewCount: 142,
        acceptanceRate: 98.5,
        onTimeRate: 99.0,
        services: const [
          PublicServiceItemEntity(
            id: 'ps-1',
            serviceId: 's-1',
            name: 'Sơn Gel Hàn Quốc cao cấp & Cắt da',
            slug: 'son-gel-han-quoc',
            iconUrl: 'brush',
            categoryName: 'Làm móng',
            categorySlug: 'nail',
            priceAmount: 180000,
            durationMinutes: 40,
            description: 'Sơn gel chuẩn Hàn bền bóng 4 tuần.',
          ),
        ],
        reviews: [
          PublicReviewItemEntity(
            id: 'r-1',
            rating: 5,
            comment: 'Chị Yến đến rất đúng giờ, kỹ thuật sơn móng cực kỳ khéo.',
            createdAt: DateTime(2026, 10, 22),
            customerName: 'Trần Mai Anh',
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            publicPartnerProfileProvider('prov-001')
                .overrideWith((ref) async => testProfile),
            favoriteProvidersProvider.overrideWith(
              (ref) => FavoriteProvidersNotifier(),
            ),
          ],
          child: const MaterialApp(
            home: PartnerPublicProfileScreen(providerId: 'prov-001'),
          ),
        ),
      );

      // Initial loading
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      // Pump to settle async data
      await tester.pumpAndSettle();

      // Verify header and names
      expect(find.text('Hồ sơ chuyên gia'), findsOneWidget);
      final appBar = tester.widget<AppBar>(find.byType(AppBar));
      expect(appBar.centerTitle, isTrue);
      expect(appBar.actions ?? const [], isEmpty);

      expect(find.text('Lê Hoàng Yến'), findsOneWidget);

      // Verify removed redundant/fabricated details
      expect(find.text('Đã xác thực CCCD & Bằng cấp'), findsNothing);
      expect(find.text('Tiệt trùng chuẩn UV 100%'), findsNothing);
      expect(find.textContaining('Đối tác Vàng'), findsNothing);
      expect(find.text('Chứng chỉ Chuyên Môn'), findsNothing);
      expect(find.text('Đánh giá thực tế nổi bật'), findsNothing);
      expect(find.text('Về chuyên viên Lê Hoàng Yến'), findsNothing);

      // Verify stats
      expect(find.text('356+'), findsOneWidget);
      expect(find.text('5.0'), findsWidgets);

      // Verify 3 action buttons side-by-side: Nhắn tin | Yêu thích | Chia sẻ
      expect(find.text('Nhắn tin'), findsOneWidget);
      expect(find.text('Yêu thích'), findsOneWidget);
      expect(find.text('Chia sẻ'), findsOneWidget);

      final chatX = tester.getCenter(find.text('Nhắn tin')).dx;
      final favoriteX = tester.getCenter(find.text('Yêu thích')).dx;
      final shareX = tester.getCenter(find.text('Chia sẻ')).dx;
      expect(chatX, lessThan(favoriteX));
      expect(favoriteX, lessThan(shareX));

      // Toggle favorite on -> off
      await tester.tap(find.text('Yêu thích'));
      await tester.pumpAndSettle();
      expect(find.text('Đã thích'), findsOneWidget);

      await tester.tap(find.text('Đã thích'));
      await tester.pumpAndSettle();
      expect(find.text('Yêu thích'), findsOneWidget);

      // Verify tabs
      expect(find.text('Giới thiệu'), findsNWidgets(2)); // Tab + About card header
      expect(find.text('Đánh giá'), findsOneWidget);

      // Verify service item in Tab 0 uses '+' toggle and reveals BookingSelectionBottomBar
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byIcon(Icons.add_rounded),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Sơn Gel Hàn Quốc cao cấp & Cắt da'), findsOneWidget);
      expect(find.text('180.000đ'), findsOneWidget);
      expect(find.byIcon(Icons.add_rounded), findsOneWidget);

      await tester.tap(find.byIcon(Icons.add_rounded));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      expect(find.text('1 dịch vụ'), findsOneWidget);
      expect(find.text('Đặt lịch'), findsOneWidget);

      // Switch to Reviews tab
      await tester.scrollUntilVisible(
        find.text('Đánh giá'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Đánh giá'));
      await tester.pumpAndSettle();

      expect(find.text('Trần Mai Anh'), findsOneWidget);
      expect(find.textContaining('Chị Yến đến rất đúng giờ'), findsOneWidget);
    },
  );

  testWidgets(
    'PartnerPublicProfileScreen shows dashes when metrics are null and wires chat action',
    (tester) async {
      String? routedChatProviderId;

      const unratedProfile = PartnerPublicProfileEntity(
        id: 'prov-new',
        displayName: 'Thợ Mới',
        biography: 'Xin chào',
        experienceYears: 1,
        serviceAreaName: 'Quận 3',
        serviceRadiusKm: 5,
      );

      final router = GoRouter(
        initialLocation: '/profile',
        routes: [
          GoRoute(
            path: '/profile',
            builder: (_, __) =>
                const PartnerPublicProfileScreen(providerId: 'prov-new'),
          ),
          GoRoute(
            path: '/chat/room',
            builder: (_, state) {
              final extra = state.extra as Map<String, dynamic>?;
              routedChatProviderId = extra?['providerId'] as String?;
              return const Scaffold(body: Text('Chat Room'));
            },
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            publicPartnerProfileProvider('prov-new')
                .overrideWith((ref) async => unratedProfile),
            favoriteProvidersProvider.overrideWith(
              (ref) => FavoriteProvidersNotifier(),
            ),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      // Null metrics show '--' instead of fabricated values
      expect(find.text('--'), findsNWidgets(3));
      expect(find.text('0'), findsOneWidget);
      expect(find.text('Đối tác mới'), findsNothing);
      expect(find.text('98.5%'), findsNothing);
      expect(find.text('99%'), findsNothing);

      // Chat pushes /chat/room with providerId
      await tester.tap(find.byTooltip('Nhắn tin tư vấn'));
      await tester.pumpAndSettle();
      expect(routedChatProviderId, 'prov-new');
      expect(find.text('Chat Room'), findsOneWidget);
    },
  );
}
