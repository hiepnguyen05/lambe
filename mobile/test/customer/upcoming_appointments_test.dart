import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:mobile/core/utils/currency_utils.dart';
import 'package:mobile/features/provider/workspace/application/provider_upcoming_appointments_provider.dart';
import 'package:mobile/features/provider/workspace/data/datasources/provider_orders_remote_datasource.dart';
import 'package:mobile/features/provider/workspace/di/provider_workspace_providers.dart';
import 'package:mobile/features/provider/workspace/domain/entities/provider_dashboard_entity.dart';
import 'package:mobile/features/provider/workspace/presentation/widgets/upcoming_appointments_section.dart';
import 'package:mobile/features/shared/auth/di/auth_providers.dart';
import 'package:mobile/features/shared/auth/domain/entities/user_entity.dart';
import 'package:mobile/features/shared/auth/domain/repositories/auth_repository.dart';
import 'package:mobile/features/shared/chat/domain/entities/chat_peer_entity.dart';
import 'package:mobile/features/shared/order_notifications/domain/order_notification.dart';
import 'package:mobile/features/shared/order_notifications/presentation/order_notifications_provider.dart';

Map<String, dynamic> appointmentJson(DateTime time) => {
  'id': 'order-1',
  'status': 'ACCEPTED',
  'bookingType': 'SCHEDULED',
  'expectedStartAt': time.toUtc().toIso8601String(),
  'serviceName': 'Chăm sóc da mặt',
  'addressLine': '12 Nguyễn Huệ, Quận 1',
  'contactName': 'Khách hẹn trước',
  'contactPhone': '0901234567',
  'totalAmount': 200000,
  'travelDistanceKm': 2.45,
  'customer': {'id': 'customer-1', 'fullName': 'Tên tài khoản'},
};

class _Auth extends Fake implements AuthRepository {
  @override
  Future<UserEntity?> getCurrentUser() async =>
      const UserEntity(id: 'provider-a', roles: ['PROVIDER']);
}

class _Orders extends DioProviderOrdersRemoteDataSource {
  int reads = 0;
  _Orders() : super(Dio());
  @override
  Future<List<Map<String, dynamic>>> getUpcomingOrders({
    CancelToken? cancelToken,
  }) async {
    reads++;
    return [appointmentJson(DateTime.now().add(const Duration(days: 1)))];
  }
}

void main() {
  testWidgets('overdue accepted appointment is marked on the home card', (
    tester,
  ) async {
    final time = DateTime.now().subtract(const Duration(hours: 1));
    final row = appointmentJson(time)
      ..['scheduleOverdueAt'] = time
          .add(const Duration(minutes: 15))
          .toUtc()
          .toIso8601String();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          providerUpcomingAppointmentsProvider.overrideWith(
            (ref) async => [ProviderAppointmentEntity.fromJson(row)],
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: UpcomingAppointmentsSection()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Lịch hẹn đã quá giờ'), findsOneWidget);
    expect(find.text('Nhắn tin'), findsOneWidget);
    expect(find.text('Xem chi tiết'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
  test('upcoming appointments load independently of availability and refresh on order events', () async {
    final source = _Orders();
    final events = StreamController<OrderNotification>();
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(_Auth()),
        providerOrdersRemoteDataSourceProvider.overrideWithValue(source),
        orderNotificationEventsProvider.overrideWith((ref) => events.stream),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(events.close);
    await container.read(authNotifierProvider.notifier).refreshSession();
    final subscription = container.listen(
      providerUpcomingAppointmentsProvider,
      (_, _) {},
    );
    addTearDown(subscription.close);
    final first = await container.read(
      providerUpcomingAppointmentsProvider.future,
    );
    expect(first.single.customerName, 'Khách hẹn trước');
    expect(first.single.customerRating, isNull);
    expect(first.single.travelDistanceKm, 2.45);
    expect(source.reads, 1);
    events.add(
      OrderNotification(
        id: 'notice',
        orderId: 'order-1',
        event: 'ORDER_CANCELLED',
        recipientRole: 'PROVIDER',
        createdAt: DateTime.now(),
      ),
    );
    await Future<void>.delayed(Duration.zero);
    await container.read(providerUpcomingAppointmentsProvider.future);
    expect(source.reads, 2);
  });

  testWidgets(
    'home cards stack contact actions to the right and keep chat and detail navigation',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final now = DateTime.now();
      final time = DateTime(now.year + 1, now.month, now.day, 14, 30);
      ChatPeerEntity? openedPeer;
      final row = appointmentJson(time)
        ..['addressLine'] =
            '36Q4+7R7, Đại Lai, Bắc Ninh, Việt Nam, Đại Lai, Bắc Ninh';
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Scaffold(
              body: SingleChildScrollView(
                padding: EdgeInsets.all(16),
                child: UpcomingAppointmentsSection(),
              ),
            ),
          ),
          GoRoute(
            path: '/chat/room',
            builder: (_, state) {
              final extra = state.extra as Map<String, dynamic>?;
              openedPeer = extra?['peer'] as ChatPeerEntity?;
              return const Scaffold(body: Text('Phòng chat khách hàng'));
            },
          ),
          GoRoute(
            path: '/provider/orders/order-1',
            builder: (_, _) => const Scaffold(body: Text('Chi tiết đơn hẹn')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            providerUpcomingAppointmentsProvider.overrideWith(
              (ref) async => [ProviderAppointmentEntity.fromJson(row)],
            ),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Chăm sóc da mặt'), findsOneWidget);
      expect(find.text(CurrencyUtils.formatVnd(200000)), findsOneWidget);
      expect(find.text('Di chuyển 2,5 km'), findsOneWidget);
      expect(
        find.text('36Q4+7R7, Đại Lai, Bắc Ninh, Việt Nam'),
        findsOneWidget,
      );
      expect(find.text('Khách hẹn trước'), findsNothing);
      expect(find.text('Xem chi tiết'), findsNothing);
      final timeFinder = find.textContaining(
        DateFormat('dd/MM/yyyy').format(time),
      );
      expect(timeFinder, findsOneWidget);
      // Time precedes the service; contact actions form a separate right column.
      expect(
        tester.getTopLeft(timeFinder).dy <
            tester.getTopLeft(find.text('Chăm sóc da mặt')).dy,
        isTrue,
      );
      final callRect = tester.getRect(find.text('Liên hệ'));
      final chatRect = tester.getRect(find.text('Nhắn tin'));
      expect(callRect.bottom, lessThan(chatRect.top));
      expect(callRect.center.dx, closeTo(chatRect.center.dx, 1));
      expect(
        callRect.left,
        greaterThan(tester.getRect(find.text('Chăm sóc da mặt')).right),
      );
      expect(chatRect.right > 200, isTrue);
      expect(find.textContaining('hôm nay'), findsNothing);
      expect(find.text('Không có đơn đặt sắp tới'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.text('Nhắn tin'));
      await tester.tap(find.text('Nhắn tin'));
      await tester.pumpAndSettle();
      expect(find.text('Phòng chat khách hàng'), findsOneWidget);
      expect(openedPeer?.id, 'customer-1');
      expect(openedPeer?.displayName, 'Khách hẹn trước');

      router.pop();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Chăm sóc da mặt'));
      await tester.pumpAndSettle();
      expect(find.text('Chi tiết đơn hẹn'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('missing distance is not displayed as zero', (tester) async {
    final row = appointmentJson(DateTime.now())..remove('travelDistanceKm');
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: AppointmentCard(
              appointment: ProviderAppointmentEntity.fromJson(row),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Chưa có quãng đường'), findsOneWidget);
    expect(find.textContaining('0 km'), findsNothing);
  });

  testWidgets('failed loading is not shown as an empty appointment list', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          providerUpcomingAppointmentsProvider.overrideWith(
            (ref) async => throw StateError('offline'),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(body: UpcomingAppointmentsSection()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Chưa tải được đơn đặt sắp tới'), findsOneWidget);
    expect(find.text('Không có đơn đặt sắp tới'), findsNothing);
  });
}
