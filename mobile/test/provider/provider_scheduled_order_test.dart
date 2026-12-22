import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/provider/workspace/data/datasources/provider_orders_remote_datasource.dart';
import 'package:mobile/features/provider/workspace/di/provider_workspace_providers.dart';
import 'package:mobile/features/provider/workspace/presentation/screens/provider_order_execution_screen.dart';
import 'package:mobile/features/provider/workspace/presentation/widgets/execution/provider_order_detail_view.dart';
import 'package:mobile/core/widgets/map/app_mini_map.dart';
import 'package:mobile/features/provider/workspace/presentation/widgets/execution/provider_order_bottom_bar.dart';
import 'package:mobile/features/provider/workspace/presentation/widgets/incoming_order/incoming_order_modal.dart';

class _ScheduledOrders extends DioProviderOrdersRemoteDataSource {
  String status = 'ACCEPTED';
  String? cancelReason;
  _ScheduledOrders() : super(Dio());
  @override
  Future<Map<String, dynamic>> getProviderOrderDetail(String orderId) async => {
    'id': orderId,
    'status': status,
    'bookingType': 'SCHEDULED',
    'scheduledAt': DateTime.now()
        .add(const Duration(days: 1))
        .toUtc()
        .toIso8601String(),
    'departureAvailableAt': DateTime.now()
        .add(const Duration(hours: 23))
        .toUtc()
        .toIso8601String(),
    'serviceName': 'Chăm sóc da mặt',
    'durationMinutes': 60,
    'totalAmount': 200000,
    'addressLine': '12 Nguyễn Huệ',
    'addressLatitude': 10.77,
    'addressLongitude': 106.7,
    'contactPhone': '0901234567',
    'customer': {'fullName': 'Khách hẹn trước', 'phone': '0987654321'},
    'evidence': <dynamic>[],
    'statusHistory': <dynamic>[],
  };

  @override
  Future<Map<String, dynamic>> cancelOrder(
    String orderId, {
    required String reason,
  }) async {
    cancelReason = reason;
    status = 'CANCELLED';
    return getProviderOrderDetail(orderId);
  }
}

void main() {
  testWidgets(
    'scheduled order exposes cancellation before departure and submits its reason',
    (tester) async {
      final source = _ScheduledOrders();
      final container = ProviderContainer(
        overrides: [
          providerOrdersRemoteDataSourceProvider.overrideWithValue(source),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: ProviderOrderExecutionScreen(orderId: 'scheduled-1'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.more_vert_rounded), findsNothing);
      expect(find.text('SOS'), findsNothing);
      expect(find.text('Hủy lịch hẹn'), findsOneWidget);
      await tester.tap(find.text('Hủy lịch hẹn'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField),
        'Không thể sắp xếp thời gian',
      );
      await tester.tap(find.text('Xác nhận hủy'));
      await tester.pumpAndSettle();
      expect(source.cancelReason, 'Không thể sắp xếp thời gian');
      expect(
        container
            .read(providerOrderExecutionNotifierProvider('scheduled-1'))
            .status,
        'CANCELLED',
      );
      expect(find.text('Hủy lịch hẹn'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'provider details hide both raw contact and account phone numbers',
    (tester) async {
      final order = await _ScheduledOrders().getProviderOrderDetail(
        'scheduled-1',
      );
      String? called;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ProviderOrderDetailView(
              order: order,
              onCall: (phone) => called = phone,
            ),
          ),
        ),
      );
      await tester.scrollUntilVisible(find.text('Địa chỉ & Người nhận'), 180);
      await tester.pumpAndSettle();
      expect(find.textContaining('0901234567'), findsNothing);
      expect(find.textContaining('0987654321'), findsNothing);
      await tester.scrollUntilVisible(find.byIcon(Icons.call_rounded), -180);
      await tester.tap(find.byIcon(Icons.call_rounded));
      expect(called, '0901234567');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'accepted scheduled screen shows appointment details instead of the travel map',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            providerOrdersRemoteDataSourceProvider.overrideWithValue(
              _ScheduledOrders(),
            ),
          ],
          child: const MaterialApp(
            home: ProviderOrderExecutionScreen(orderId: 'scheduled-1'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ProviderOrderDetailView), findsOneWidget);
      expect(find.byType(AppMiniMap), findsNothing);
      expect(find.text('Đã xác nhận lịch hẹn'), findsOneWidget);
      expect(find.text('Chưa đến giờ khởi hành'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'scheduled departure is enabled only inside the appointment window',
    (tester) async {
      var departed = false;
      Widget build(DateTime availableAt, {DateTime? scheduledAt}) =>
          MaterialApp(
            home: Scaffold(
              bottomNavigationBar: ProviderOrderBottomBar(
                status: 'ACCEPTED',
                bookingType: 'SCHEDULED',
                departureAvailableAt: availableAt,
                scheduledAt:
                    scheduledAt ?? DateTime.now().add(const Duration(hours: 3)),
                hasBefore: false,
                cancellationStatus: null,
                isActionLoading: false,
                onReject: () {},
                onAccept: () {},
                onStartTravel: () => departed = true,
                onMarkArrived: () {},
                onStartOrder: () {},
              ),
            ),
          );
      await tester.pumpWidget(
        build(DateTime.now().add(const Duration(hours: 2))),
      );
      expect(find.text('Chưa đến giờ khởi hành'), findsOneWidget);
      expect(
        tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
        isNull,
      );
      expect(departed, isFalse);
      await tester.pumpWidget(
        build(DateTime.now().subtract(const Duration(seconds: 1))),
      );
      await tester.pump();
      await tester.tap(find.text('Bắt đầu di chuyển'));
      expect(departed, isTrue);
      departed = false;
      await tester.pumpWidget(
        build(
          DateTime.now().subtract(const Duration(hours: 1)),
          scheduledAt: DateTime.now().subtract(const Duration(minutes: 1)),
        ),
      );
      await tester.pump();
      expect(find.text('Lịch hẹn đã quá giờ'), findsOneWidget);
      expect(
        tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
        isNull,
      );
      expect(
        find.text('Thống nhất giờ hẹn mới với khách trước khi khởi hành.'),
        findsOneWidget,
      );
      expect(departed, isFalse);
      await tester.pumpWidget(
        build(DateTime.now().subtract(const Duration(minutes: 1))),
      );
      await tester.pump();
      expect(
        tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
        isNotNull,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'departure disables when the appointment passes while the screen stays open',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: ProviderOrderBottomBar(
              status: 'ACCEPTED',
              bookingType: 'SCHEDULED',
              departureAvailableAt: DateTime.now().subtract(
                const Duration(minutes: 59),
              ),
              scheduledAt: DateTime.now().add(const Duration(seconds: 1)),
              hasBefore: false,
              cancellationStatus: null,
              isActionLoading: false,
              onReject: () {},
              onAccept: () {},
              onStartTravel: () {},
              onMarkArrived: () {},
              onStartOrder: () {},
            ),
          ),
        ),
      );
      expect(
        tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
        isNotNull,
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1200)),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Lịch hẹn đã quá giờ'), findsOneWidget);
      expect(
        tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
        isNull,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('ASAP keeps the immediate departure action', (tester) async {
    var departed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: ProviderOrderBottomBar(
            status: 'ACCEPTED',
            hasBefore: false,
            cancellationStatus: null,
            isActionLoading: false,
            onReject: () {},
            onAccept: () {},
            onStartTravel: () => departed = true,
            onMarkArrived: () {},
            onStartOrder: () {},
          ),
        ),
      ),
    );
    await tester.tap(find.text('Bắt đầu di chuyển'));
    expect(departed, isTrue);
  });

  testWidgets(
    'PENDING_PROVIDER route renders IncomingOrderModal directly instead of acceptance detail page',
    (tester) async {
      final source = _ScheduledOrders()..status = 'PENDING_PROVIDER';
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            providerOrdersRemoteDataSourceProvider.overrideWithValue(source),
          ],
          child: const MaterialApp(
            home: ProviderOrderExecutionScreen(orderId: 'pending-1'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(IncomingOrderModal), findsOneWidget);
      expect(find.byType(ProviderOrderDetailView), findsNothing);
      expect(find.byType(ProviderOrderBottomBar), findsNothing);
      expect(find.text('Nhận đơn ngay'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
