import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:mobile/features/customer/orders/domain/entities/customer_order_entity.dart';
import 'package:mobile/features/customer/orders/presentation/providers/customer_orders_providers.dart';
import 'package:mobile/features/shared/orders/presentation/screens/shared_orders_history_screen.dart';
import 'package:mobile/features/shared/orders/presentation/widgets/shared_order_card.dart';

void main() {
  final formatter = NumberFormat.currency(
    locale: 'vi_VN',
    symbol: 'đ',
    decimalDigits: 0,
  );

  testWidgets(
    'shared order card renders compact teal review action, service icon fallback, and zero 320px overflow',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var reviewTapped = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: SharedOrderCard(
                currencyFormatter: formatter,
                item: SharedOrderCardItem(
                  id: 'order-12345678',
                  serviceName: 'Gội đầu dưỡng sinh & massage cổ vai gáy chuyên sâu',
                  serviceIconUrl: null,
                  status: 'COMPLETED',
                  totalAmount: 250000,
                  bookingType: 'SCHEDULED',
                  scheduledAt: DateTime(2026, 11, 27, 14, 30),
                  locationText: '123 Đường Nguyễn Trãi, Thanh Xuân, Hà Nội',
                  canReview: true,
                  onTap: () {},
                  onOpenReview: () => reviewTapped = true,
                ),
              ),
            ),
          ),
        ),
      );

      expect(
        find.text('Gội đầu dưỡng sinh & massage cổ vai gáy chuyên sâu'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.spa_rounded), findsOneWidget);
      expect(find.text('Hoàn thành'), findsOneWidget);
      expect(find.textContaining('250.000'), findsOneWidget);
      expect(
        find.text('123 Đường Nguyễn Trãi, Thanh Xuân, Hà Nội'),
        findsOneWidget,
      );
      expect(find.text('Đánh giá'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Đánh giá'));
      await tester.pump();
      expect(reviewTapped, isTrue);
    },
  );

  testWidgets(
    'shared order card falls back to Icon when image URL fails and shows compact review badge',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: SharedOrderCard(
                currencyFormatter: formatter,
                item: SharedOrderCardItem(
                  id: 'order-87654321',
                  serviceName: 'Cắt tóc nam',
                  serviceIconUrl: 'https://invalid.local/broken-icon.png',
                  status: 'COMPLETED',
                  totalAmount: 100000,
                  bookingType: 'ASAP',
                  locationText: '12 Lê Lợi, Quận 1',
                  reviewRating: 5,
                  onTap: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byIcon(Icons.spa_rounded), findsOneWidget);
      expect(find.text('5★'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'shared orders history screen works in customer role without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final orders = [
        CustomerOrderEntity(
          id: 'cust-order-1',
          bookingType: 'ASAP',
          status: 'COMPLETED',
          serviceName: 'Chăm sóc móng tay',
          serviceIconUrl: 'brush',
          servicePriceAmount: 150000,
          totalAmount: 150000,
          addressLine: '88 Hai Bà Trưng, Quận 1',
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            customerOrdersListProvider.overrideWith((ref) async => orders),
          ],
          child: const MaterialApp(
            home: SharedOrdersHistoryScreen(role: OrdersHistoryRole.customer),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Lịch sử đơn hàng'), findsOneWidget);
      expect(find.text('Tất cả'), findsOneWidget);
      expect(find.text('Đang diễn ra'), findsOneWidget);
      expect(find.byIcon(Icons.brush_rounded), findsOneWidget);
      expect(find.text('Đánh giá'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
