import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/customer/orders/domain/entities/customer_order_entity.dart';
import 'package:mobile/features/customer/orders/presentation/widgets/tracking/customer_order_tracking_cards.dart';
import 'package:mobile/features/provider/workspace/presentation/widgets/execution/provider_order_app_bar.dart';
import 'package:mobile/features/provider/workspace/presentation/widgets/execution/provider_order_bottom_bar.dart';
import 'package:mobile/features/shared/order_safety/domain/order_safety.dart';
import 'package:mobile/features/shared/order_safety/presentation/order_safety_button.dart';
import 'package:mobile/features/provider/workspace/presentation/widgets/execution/provider_cancellation_bottom_sheet.dart';
import 'package:mobile/features/provider/workspace/presentation/widgets/execution/provider_order_customer_card.dart';
import 'package:mobile/features/provider/workspace/presentation/widgets/execution/provider_order_destination_card.dart';
import 'package:mobile/features/provider/workspace/presentation/widgets/execution/provider_order_service_timer_view.dart';
import 'package:mobile/features/provider/workspace/presentation/widgets/execution/provider_order_settlement_card.dart';

const _apiOrder = <String, dynamic>{
  'id': '12345678-0000-4000-8000-000000000000',
  'status': 'EN_ROUTE',
  'serviceName': 'Cắt tóc nam',
  'totalAmount': 180000,
  'addressLine': '12 Nguyễn Trãi, Hà Nội',
  'addressStreetLine': 'Tầng 2, số 12 Nguyễn Trãi',
  'addressWardName': 'Thanh Xuân Trung',
  'addressDistrictName': 'Thanh Xuân',
  'addressProvinceName': 'Hà Nội',
  'addressNote': 'Gọi trước khi lên',
  'customerNote': 'Cắt gọn hai bên',
  'contactPhone': '0900000000',
  'customer': <String, dynamic>{
    'id': 'customer-1',
    'fullName': 'Nguyễn An',
    'phone': '0900000000',
  },
};

void main() {
  for (final status in ['ACCEPTED', 'EN_ROUTE', 'ARRIVED', 'IN_PROGRESS']) {
    testWidgets(
      'cancellation remains accessible without an app-bar menu at $status',
      (tester) async {
        var cancelled = false;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              bottomNavigationBar: ProviderOrderBottomBar(
                status: status,
                hasBefore: true,
                cancellationStatus: null,
                isActionLoading: false,
                onReject: () {},
                onAccept: () {},
                onStartTravel: () {},
                onMarkArrived: () {},
                onStartOrder: () {},
                onFinishService: () {},
                onCancelOrder: () => cancelled = true,
              ),
            ),
          ),
        );
        final label = status == 'ACCEPTED' ? 'Hủy đơn' : 'Yêu cầu hủy đơn';
        expect(find.text(label), findsOneWidget);
        await tester.tap(find.text(label));
        expect(cancelled, isTrue);
      },
    );
  }
  testWidgets('execution cards render the flat provider order API contract', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              ProviderOrderCustomerCard(
                order: _apiOrder,
                onCall: (_) {},
                onRecordContactAttempt: () {},
              ),
              const ProviderOrderDestinationCard(order: _apiOrder),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Cắt tóc nam'), findsOneWidget);
    expect(find.text('0900000000'), findsNothing);
    expect(find.text('Tầng 2, số 12 Nguyễn Trãi'), findsOneWidget);
    expect(find.text('Thanh Xuân Trung, Thanh Xuân, Hà Nội'), findsOneWidget);
    expect(find.textContaining('Gọi trước khi lên'), findsOneWidget);
  });

  testWidgets('settlement uses the amounts returned by the API', (
    tester,
  ) async {
    final order = <String, dynamic>{
      ..._apiOrder,
      'servicePriceAmount': 180000,
      'travelFeeAmount': 20000,
      'discountAmount': 40000,
      'totalAmount': 160000,
      'platformFundedAmount': 40000,
      'commissionAmount': 30000,
      'commissionRateBps': 1500,
    };

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProviderOrderSettlementCard(
            order: order,
            cashReceivedChecked: false,
            isActionLoading: false,
            onCashCheckChanged: (_) {},
            onConfirmComplete: () {},
            onBackToWork: () {},
            onReportUnpaid: () {},
          ),
        ),
      ),
    );

    expect(find.text('Sàn hoàn trợ giá voucher'), findsOneWidget);
    expect(find.text('Thu nhập ròng'), findsOneWidget);
    expect(find.textContaining('170.000'), findsOneWidget);
    expect(find.textContaining('Thu nhập thực tế vào ví'), findsNothing);
  });

  testWidgets('active app bar renders safetyAction cleanly', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: ProviderOrderAppBar(
            safetyAction: IconButton(
              tooltip: 'SOS',
              icon: const Icon(Icons.sos_rounded),
              onPressed: () => tapped = true,
            ),
          ),
        ),
      ),
    );

    expect(find.byTooltip('Báo sự cố'), findsNothing);
    await tester.tap(find.byTooltip('SOS'));
    expect(tapped, isTrue);
  });

  testWidgets('cancellation stays open when submission fails', (tester) async {
    var attempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => ProviderCancellationBottomSheet.show(
                context,
                status: 'EN_ROUTE',
                evidenceList: const [
                  <String, dynamic>{'type': 'INCIDENT'},
                ],
                contactAttempts: const [],
                onPickIncident: () async => true,
                onSubmit: (_, _) async {
                  attempts++;
                  return false;
                },
              ),
              child: const Text('Mở báo sự cố'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Mở báo sự cố'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Xe bị hỏng giữa đường');
    await tester.ensureVisible(find.text('Gửi yêu cầu hủy'));
    await tester.tap(find.text('Gửi yêu cầu hủy'));
    await tester.pumpAndSettle();

    expect(attempts, 1);
    expect(find.text('Báo sự cố & Yêu cầu hủy đơn'), findsOneWidget);
    expect(find.text('Xe bị hỏng giữa đường'), findsOneWidget);
  });

  testWidgets('safety button uses shield icon without duplicate SOS icon', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: OrderSafetyButton(
              scope: SafetyScope('order-1', SafetyRole.provider),
            ),
          ),
        ),
      ),
    );

    expect(find.text('SOS'), findsOneWidget);
    expect(find.byIcon(Icons.sos_rounded), findsNothing);
    expect(find.byIcon(Icons.gpp_maybe_rounded), findsOneWidget);
  });

  testWidgets('customer tracking cards render stepper, timer, and summary', (
    tester,
  ) async {
    final startedAt = DateTime.now().subtract(const Duration(minutes: 12));
    final order = CustomerOrderEntity(
      id: '12345678-0000-4000-8000-000000000000',
      bookingType: 'ASAP',
      status: 'IN_PROGRESS',
      serviceName: 'Cắt tóc nam',
      servicePriceAmount: 40000,
      totalAmount: 440000,
      durationMinutes: 45,
      addressLine: '12 Nguyễn Trãi, Hà Nội',
      startedAt: startedAt,
      totalPausedSeconds: 60,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              CustomerOrderTrackingStepper(order: order),
              CustomerOrderStatusHeroCard(
                order: order,
                remainingTime: Duration.zero,
              ),
              CustomerOrderServiceSummaryCard(order: order),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Đang thực hiện dịch vụ'), findsOneWidget);
    expect(find.text('Thông tin dịch vụ & thanh toán'), findsOneWidget);
    expect(find.textContaining('440.000'), findsOneWidget);
  });

  testWidgets(
    'bottom bar disables arrival confirmation until provider is close',
    (tester) async {
      var tapped = false;
      Widget buildBar({required bool canMarkArrived, int? meters}) =>
          MaterialApp(
            home: Scaffold(
              body: ProviderOrderBottomBar(
                status: 'EN_ROUTE',
                hasBefore: false,
                cancellationStatus: null,
                isActionLoading: false,
                canMarkArrived: canMarkArrived,
                distanceMetersToCustomer: meters,
                onReject: () {},
                onAccept: () {},
                onStartTravel: () {},
                onMarkArrived: () => tapped = true,
                onStartOrder: () {},
              ),
            ),
          );

      await tester.pumpWidget(buildBar(canMarkArrived: false, meters: 850));
      expect(find.textContaining('850 m'), findsOneWidget);
      await tester.tap(find.text('Xác nhận đã đến nơi'));
      expect(tapped, isFalse);

      await tester.pumpWidget(buildBar(canMarkArrived: true, meters: 120));
      expect(find.textContaining('cần đến trong 300 m'), findsNothing);
      await tester.tap(find.text('Xác nhận đã đến nơi'));
      expect(tapped, isTrue);
    },
  );

  testWidgets('unified work view renders ARRIVED and IN_PROGRESS seamlessly', (
    tester,
  ) async {
    var capturedBefore = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProviderOrderServiceTimerView(
            order: {
              ..._apiOrder,
              'status': 'ARRIVED',
              'durationMinutes': 45,
              'evidence': const [],
            },
            onCaptureBefore: () => capturedBefore = true,
          ),
        ),
      ),
    );

    expect(find.text('Đã đến nơi · Sẵn sàng làm việc'), findsOneWidget);
    expect(find.text('00 : 00 : 00'), findsOneWidget);
    await tester.tap(find.text('Mở camera chụp ảnh trước'));
    expect(capturedBefore, isTrue);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProviderOrderServiceTimerView(
            order: {
              ..._apiOrder,
              'status': 'IN_PROGRESS',
              'startedAt': DateTime.now()
                  .subtract(const Duration(minutes: 3))
                  .toUtc()
                  .toIso8601String(),
              'evidence': const [
                {'id': 'ev-1', 'type': 'BEFORE_WORK'},
              ],
            },
            onTogglePause: () {},
          ),
        ),
      ),
    );

    expect(find.text('Đang thực hiện dịch vụ'), findsOneWidget);
    expect(find.text('Tạm dừng làm việc'), findsOneWidget);
    expect(find.text('Ảnh trước khi làm (1)'), findsOneWidget);
  });

  testWidgets('bottom bar renders IN_PROGRESS finish action', (tester) async {
    var tapped = false;
    Widget buildInProgressBar({required bool hasAfter}) => MaterialApp(
      home: Scaffold(
        body: ProviderOrderBottomBar(
          status: 'IN_PROGRESS',
          hasBefore: true,
          hasAfter: hasAfter,
          cancellationStatus: null,
          isActionLoading: false,
          onReject: () {},
          onAccept: () {},
          onStartTravel: () {},
          onMarkArrived: () {},
          onStartOrder: () {},
          onFinishService: () => tapped = true,
        ),
      ),
    );

    await tester.pumpWidget(buildInProgressBar(hasAfter: false));
    await tester.tap(find.text('Hoàn tất & Chụp ảnh kết quả'));
    expect(tapped, isTrue);

    tapped = false;
    await tester.pumpWidget(buildInProgressBar(hasAfter: true));
    await tester.tap(find.text('Thanh toán & Hoàn tất'));
    expect(tapped, isTrue);
  });
}
