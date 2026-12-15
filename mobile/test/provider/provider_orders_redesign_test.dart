import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/provider/workspace/data/datasources/provider_orders_remote_datasource.dart';
import 'package:mobile/features/provider/workspace/di/provider_workspace_providers.dart';
import 'package:mobile/features/shared/orders/presentation/screens/shared_orders_history_screen.dart';
import 'package:mobile/features/provider/workspace/presentation/widgets/execution/provider_order_detail_view.dart';

class _FakeProviderOrdersDataSource extends DioProviderOrdersRemoteDataSource {
  _FakeProviderOrdersDataSource() : super(Dio());

  @override
  Future<String?> getEvidenceSignedUrl(String orderId, String evidenceId) async {
    return null;
  }
}

void main() {
  testWidgets(
    'provider orders list renders all 6 tabs and compact cards without 320px overflow',
    (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final orders = <Map<String, dynamic>>[
        {
          'id': '11111111-1111-1111-1111-111111111111',
          'status': 'PENDING_PROVIDER',
          'bookingType': 'ASAP',
          'serviceName': 'Gội đầu dưỡng sinh thảo dược chuyên sâu cực dài',
          'totalAmount': 250000,
          'addressLabel': 'Quận 1, TP.HCM',
        },
        {
          'id': '22222222-2222-2222-2222-222222222222',
          'status': 'IN_PROGRESS',
          'bookingType': 'SCHEDULED',
          'scheduledAt': '2026-11-27T10:00:00Z',
          'serviceName': 'Chăm sóc da mặt',
          'totalAmount': 420000,
          'addressLine': '12 Nguyễn Huệ, Bến Nghé, Quận 1, TP.HCM',
        },
        {
          'id': '33333333-3333-3333-3333-333333333333',
          'status': 'COMPLETED',
          'bookingType': 'ASAP',
          'serviceName': 'Làm nail sơn gel',
          'totalAmount': 180000,
          'addressLine': '45 Lê Lợi, Quận 1',
        },
        {
          'id': '44444444-4444-4444-4444-444444444444',
          'status': 'CANCELLED',
          'bookingType': 'ASAP',
          'serviceName': 'Massage cổ vai gáy',
          'totalAmount': 300000,
          'addressLabel': 'Quận 3',
        },
        {
          'id': '55555555-5555-5555-5555-555555555555',
          'status': 'PAYMENT_DISPUTE',
          'bookingType': 'ASAP',
          'serviceName': 'Chăm sóc móng tay',
          'totalAmount': 150000,
          'addressLine': '88 Hai Bà Trưng, Quận 1',
        },
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            providerOrdersListProvider.overrideWith((ref) async => orders),
          ],
          child: const MaterialApp(
            home: SharedOrdersHistoryScreen(role: OrdersHistoryRole.provider),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final tabBar = find.byType(TabBar);
      expect(
        find.descendant(of: tabBar, matching: find.text('Tất cả')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: tabBar, matching: find.text('Yêu cầu mới')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: tabBar, matching: find.text('Đang làm')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: tabBar, matching: find.text('Hoàn tất')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: tabBar, matching: find.text('Đã hủy')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: tabBar, matching: find.text('Cần hỗ trợ')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      // Verify Hoàn tất tab only shows COMPLETED (not CANCELLED)
      final hoanTatTab = find.descendant(
        of: tabBar,
        matching: find.text('Hoàn tất'),
      );
      await tester.ensureVisible(hoanTatTab);
      await tester.pumpAndSettle();
      await tester.tap(hoanTatTab);
      await tester.pumpAndSettle();
      expect(find.text('Làm nail sơn gel'), findsOneWidget);
      expect(find.text('Massage cổ vai gáy'), findsNothing);
      expect(tester.takeException(), isNull);

      // Verify Đã hủy tab shows CANCELLED
      final daHuyTab = find.descendant(
        of: tabBar,
        matching: find.text('Đã hủy'),
      );
      await tester.ensureVisible(daHuyTab);
      await tester.pumpAndSettle();
      await tester.tap(daHuyTab);
      await tester.pumpAndSettle();
      expect(find.text('Massage cổ vai gáy'), findsOneWidget);
      expect(find.text('Làm nail sơn gel'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'provider order detail view renders full customer-aligned sections without overflow on 320px',
    (tester) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final order = <String, dynamic>{
        'id': 'order-detail-1234',
        'status': 'COMPLETED',
        'bookingType': 'SCHEDULED',
        'scheduledAt': '2026-11-27T08:00:00Z',
        'durationMinutes': 90,
        'serviceName': 'Chăm sóc da mặt chuyên sâu',
        'servicePriceAmount': 500000,
        'travelFeeAmount': 30000,
        'travelDistanceKm': 4.2,
        'subtotalAmount': 530000,
        'discountAmount': 50000,
        'voucherCode': 'LAMBE50',
        'voucherIssuer': 'PLATFORM',
        'platformFundedAmount': 50000,
        'totalAmount': 480000,
        'commissionAmount': 79500,
        'commissionRateBps': 1500,
        'addressLine': '123 Nguyễn Thị Minh Khai, Quận 1, TP.HCM',
        'addressNote': 'Hẻm xe hơi bên cạnh quán cà phê',
        'contactName': 'Chị Minh Anh',
        'contactPhone': '0901234567',
        'customerNote': 'Khách da nhạy cảm',
        'customer': {
          'id': 'cust-1',
          'fullName': 'Chị Minh Anh',
          'phone': '0901234567',
        },
        'addOns': [
          {
            'id': 'addon-1',
            'status': 'ACCEPTED',
            'serviceName': 'Đắp mặt nạ vàng',
            'priceAmount': 100000,
          },
        ],
        'evidence': [
          {'id': 'ev-1', 'type': 'BEFORE_WORK'},
          {'id': 'ev-2', 'type': 'AFTER_WORK'},
        ],
        'review': {
          'id': 'rev-1',
          'rating': 5,
          'comment': 'Chuyên viên làm rất nhẹ nhàng và đúng giờ.',
        },
        'statusHistory': [
          {
            'id': 'h-1',
            'fromStatus': null,
            'toStatus': 'PENDING_PROVIDER',
            'createdAt': '2026-11-27T07:00:00Z',
          },
          {
            'id': 'h-2',
            'fromStatus': 'IN_PROGRESS',
            'toStatus': 'COMPLETED',
            'createdAt': '2026-11-27T09:30:00Z',
          },
        ],
      };

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            providerOrdersRemoteDataSourceProvider.overrideWithValue(
              _FakeProviderOrdersDataSource(),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: ProviderOrderDetailView(
                order: order,
                onCall: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Trạng thái hiện tại'), findsOneWidget);
      expect(find.text('Chăm sóc da mặt chuyên sâu'), findsWidgets);
      expect(find.text('Địa chỉ & Người nhận'), findsOneWidget);
      expect(find.text('Hình ảnh thực hiện'), findsOneWidget);
      expect(tester.takeException(), isNull);

      final scrollable = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.text('Lịch sử tiến trình đơn'),
        250,
        scrollable: scrollable,
      );
      await tester.pumpAndSettle();

      expect(find.text('Chi tiết thanh toán'), findsOneWidget);
      expect(find.text('Đánh giá từ khách hàng'), findsOneWidget);
      expect(find.text('Lịch sử tiến trình đơn'), findsOneWidget);
      expect(find.text('Thực nhận'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
