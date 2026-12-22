import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/features/provider/workspace/presentation/screens/provider_main_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/provider/workspace/application/provider_dashboard_notifier.dart';
import 'package:mobile/features/provider/workspace/data/datasources/provider_orders_remote_datasource.dart';
import 'package:mobile/features/provider/workspace/di/provider_workspace_providers.dart';
import 'package:mobile/features/provider/workspace/domain/entities/incoming_order_entity.dart';
import 'package:mobile/features/provider/workspace/domain/entities/provider_dashboard_entity.dart';
import 'package:mobile/features/provider/workspace/presentation/widgets/incoming_order/incoming_order_modal.dart';
import 'package:mobile/features/shared/order_notifications/domain/order_notification.dart';
import 'package:mobile/features/shared/order_notifications/presentation/order_notifications_provider.dart';
import 'package:mobile/features/shared/auth/di/auth_providers.dart';
import 'package:mobile/features/shared/auth/domain/entities/user_entity.dart';
import 'package:mobile/features/shared/auth/domain/repositories/auth_repository.dart';

class _SignedInAuthRepo implements AuthRepository {
  @override
  Future<UserEntity?> getCurrentUser() async =>
      const UserEntity(id: 'prov-user-1', roles: ['PROVIDER']);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeOrdersRemoteDataSource implements ProviderOrdersRemoteDataSource {
  List<Map<String, dynamic>> pendingOrders = const [];
  bool failReject = false;
  Completer<void>? rejecting;
  final requestedIds = <String?>[];
  int pendingReads = 0;
  int listReads = 0;

  @override
  Future<List<Map<String, dynamic>>> getAllProviderOrders({
    String? status,
  }) async {
    listReads++;
    return const [];
  }

  @override
  Future<Map<String, dynamic>> acceptOrder(String orderId) async => const {
    'status': 'ACCEPTED',
  };

  @override
  Future<List<Map<String, dynamic>>> getPendingOrders({
    String? orderId,
    Set<String> skipped = const {},
  }) async {
    requestedIds.add(orderId);
    pendingReads++;
    return pendingOrders;
  }

  @override
  Future<Map<String, dynamic>> rejectOrder(
    String orderId, {
    required String reason,
  }) async {
    await rejecting?.future;
    if (failReject) throw Exception('network error');
    return const {'status': 'REJECTED'};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StaticDashboard extends ProviderDashboardNotifier {
  final bool online;
  _StaticDashboard({this.online = true});

  @override
  Future<ProviderDashboardEntity> build() async =>
      ProviderDashboardEntity(isOnline: online, availabilityVerified: true);
}

void main() {
  test('does not poll pending orders while dashboard is offline', () async {
    final ds = _FakeOrdersRemoteDataSource();
    final container = ProviderContainer(
      overrides: [
        providerOrdersRemoteDataSourceProvider.overrideWithValue(ds),
        providerDashboardProvider.overrideWith(
          () => _StaticDashboard(online: false),
        ),
        orderNotificationEventsProvider.overrideWith(
          (ref) => const Stream<OrderNotification>.empty(),
        ),
      ],
    );
    addTearDown(container.dispose);

    await container.read(providerDashboardProvider.future);
    final sub = container.listen(providerIncomingOrdersProvider, (_, _) {});
    addTearDown(sub.close);
    await Future<void>.delayed(Duration.zero);

    expect(ds.pendingReads, 0);
  });
  test('defers incoming refreshes until a rejection is committed', () async {
    final ds = _FakeOrdersRemoteDataSource()..rejecting = Completer<void>();
    final container = ProviderContainer(
      overrides: [
        providerOrdersRemoteDataSourceProvider.overrideWithValue(ds),
        providerDashboardProvider.overrideWith(_StaticDashboard.new),
        orderNotificationEventsProvider.overrideWith(
          (ref) => const Stream<OrderNotification>.empty(),
        ),
      ],
    );
    addTearDown(container.dispose);
    final subscription = container.listen(
      providerIncomingOrdersProvider,
      (_, _) {},
    );
    addTearDown(subscription.close);
    await container.read(providerDashboardProvider.future);
    final notifier = container.read(providerIncomingOrdersProvider.notifier);
    await Future<void>.delayed(Duration.zero);
    final readsBefore = ds.pendingReads;
    final pending = notifier.rejectOrder('order-id');
    await notifier.checkPendingOrders(queueIfBusy: true);
    await notifier.checkPendingOrders(queueIfBusy: true);
    expect(ds.pendingReads, readsBefore);
    ds.rejecting!.complete();
    expect(await pending, isTrue);
    await Future<void>.delayed(Duration.zero);
    expect(ds.pendingReads, readsBefore + 1);
  });
  test('IncomingOrderEntity adds platformFundedAmount, respects expired deadline, and leaves missing rating null', () {
    final pastDeadline = DateTime.now()
        .subtract(const Duration(seconds: 5))
        .toUtc()
        .toIso8601String();
    final order = IncomingOrderEntity.fromJson({
      'id': 'ord-1',
      'totalAmount': 150000,
      'platformFundedAmount': 50000,
      'commissionAmount': 30000,
      'providerResponseDeadlineAt': pastDeadline,
    });

    expect(order.platformFundedAmount, 50000);
    expect(order.earningsAmount, 170000);
    expect(order.countdownSeconds, 0);
    expect(order.isExpired, isTrue);
    expect(order.rating, isNull);
  });

  test(
    'IncomingOrderEntity parses scheduled date/time and deduplicated approximate area',
    () {
      final start = DateTime(2026, 12, 21, 14, 0);
      final end = DateTime(2026, 12, 21, 15, 30);
      final order = IncomingOrderEntity.fromJson({
        'id': 'ord-sched-1',
        'bookingType': 'SCHEDULED',
        'serviceName': 'Chăm sóc da chuyên sâu',
        'durationMinutes': 90,
        'scheduledAt': start.toUtc().toIso8601String(),
        'expectedEndAt': end.toUtc().toIso8601String(),
        'addressWardName': 'Phường Bến Nghé',
        'addressDistrictName': 'Quận 1',
        'addressProvinceName': 'TP. Hồ Chí Minh',
        'travelDistanceKm': 4.2,
        'providerResponseDeadlineAt': DateTime.now()
            .add(const Duration(minutes: 5))
            .toUtc()
            .toIso8601String(),
      });

      expect(order.isAsap, isFalse);
      expect(order.scheduledStartAt, start);
      expect(order.scheduledEndAt, end);
      expect(order.timeWindow, '14:00 – 15:30');
      expect(order.address, 'Phường Bến Nghé, Quận 1, TP. Hồ Chí Minh');
      expect(order.isApproximateAddress, isTrue);

      final twoTierOrder = IncomingOrderEntity.fromJson({
        'id': 'ord-sched-2',
        'bookingType': 'SCHEDULED',
        'durationMinutes': 60,
        'scheduledAt': start.toUtc().toIso8601String(),
        'addressWardName': 'Phường Mỹ Đình 1',
        'addressDistrictName': 'Chưa xác định',
        'addressProvinceName': 'Hà Nội',
      });

      expect(twoTierOrder.timeWindow, '14:00 – 15:00');
      expect(twoTierOrder.address, 'Phường Mỹ Đình 1, Hà Nội');
      expect(twoTierOrder.isApproximateAddress, isTrue);
    },
  );

  testWidgets(
    'IncomingOrderModal clearly displays execution date, time window, and location for scheduled orders',
    (tester) async {
      final start = DateTime(2030, 12, 23, 14, 0);
      final end = DateTime(2030, 12, 23, 15, 30);
      final order = IncomingOrderEntity.fromJson({
        'id': 'ord-sched-modal',
        'bookingType': 'SCHEDULED',
        'serviceName': 'Chăm sóc da mặt',
        'durationMinutes': 90,
        'totalAmount': 350000,
        'commissionAmount': 35000,
        'scheduledAt': start.toUtc().toIso8601String(),
        'expectedStartAt': start.toUtc().toIso8601String(),
        'expectedEndAt': end.toUtc().toIso8601String(),
        'addressWardName': 'Phường Bến Nghé',
        'addressDistrictName': 'Quận 1',
        'addressProvinceName': 'TP. Hồ Chí Minh',
        'travelDistanceKm': 3.5,
        'customer': {'fullName': 'Chị Minh'},
        'providerResponseDeadlineAt': DateTime.now()
            .add(const Duration(seconds: 60))
            .toUtc()
            .toIso8601String(),
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: IncomingOrderModal(order: order)),
        ),
      );
      await tester.pump();

      expect(find.text('ĐƠN ĐẶT HẸN GIỜ'), findsOneWidget);
      expect(find.text('THỜI GIAN THỰC HIỆN'), findsOneWidget);
      expect(find.text('Thứ Hai, 23/12/2030'), findsOneWidget);
      expect(find.text('14:00 – 15:30'), findsOneWidget);
      expect(find.textContaining('Có mặt trong'), findsNothing);
      expect(find.text('ĐỊA ĐIỂM THỰC HIỆN'), findsOneWidget);
      expect(
        find.text('Phường Bến Nghé, Quận 1, TP. Hồ Chí Minh'),
        findsOneWidget,
      );
      expect(
        find.text('Địa chỉ cụ thể sẽ hiển thị sau khi nhận đơn'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
    },
  );

  test(
    'notifier ignores expired orders and keeps order visible if reject fails',
    () async {
      final ds = _FakeOrdersRemoteDataSource()
        ..pendingOrders = [
          {
            'id': 'ord-expired',
            'totalAmount': 100000,
            'providerResponseDeadlineAt': DateTime.now()
                .subtract(const Duration(seconds: 1))
                .toUtc()
                .toIso8601String(),
          },
          {
            'id': 'ord-live',
            'totalAmount': 200000,
            'platformFundedAmount': 30000,
            'commissionAmount': 20000,
            'providerResponseDeadlineAt': DateTime.now()
                .add(const Duration(seconds: 25))
                .toUtc()
                .toIso8601String(),
          },
        ];

      final container = ProviderContainer(
        overrides: [
          providerOrdersRemoteDataSourceProvider.overrideWithValue(ds),
          providerDashboardProvider.overrideWith(_StaticDashboard.new),
          orderNotificationEventsProvider.overrideWith(
            (ref) => const Stream<OrderNotification>.empty(),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(providerDashboardProvider.future);
      await container
          .read(providerIncomingOrdersProvider.notifier)
          .checkPendingOrders();

      expect(container.read(providerIncomingOrdersProvider)?.id, 'ord-live');
      expect(
        container.read(providerIncomingOrdersProvider)?.earningsAmount,
        210000,
      );

      ds.failReject = true;
      final rejected = await container
          .read(providerIncomingOrdersProvider.notifier)
          .rejectOrder('ord-live');

      expect(rejected, isFalse);
      expect(container.read(providerIncomingOrdersProvider)?.id, 'ord-live');

      ds.failReject = false;
      final retried = await container
          .read(providerIncomingOrdersProvider.notifier)
          .rejectOrder('ord-live');
      expect(retried, isTrue);
      expect(container.read(providerIncomingOrdersProvider), isNull);
    },
  );

  testWidgets(
    'IncomingOrderModal stays open with error message when reject fails',
    (tester) async {
      bool? modalResult;
      const order = IncomingOrderEntity(
        id: 'ord-modal',
        serviceName: 'Gội đầu dưỡng sinh',
        serviceDescription: '60 phút',
        earningsAmount: 180000,
        timeWindow: '14:00 – 15:00',
        customerName: 'Chị Lan',
        address: '123 Lê Lợi',
        distanceKm: 2.1,
        countdownSeconds: 20,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  modalResult = await IncomingOrderModal.show(
                    context,
                    order: order,
                    onReject: () async => false,
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pump();
      expect(find.text('Từ chối'), findsOneWidget);
      expect(find.textContaining('Chưa có đánh giá'), findsOneWidget);

      await tester.tap(find.text('Từ chối'));
      await tester.pumpAndSettle();

      expect(find.text('Từ chối'), findsOneWidget);
      expect(
        find.text(
          'Không thể từ chối đơn hàng. Vui lòng kiểm tra mạng và thử lại.',
        ),
        findsOneWidget,
      );
      expect(modalResult, isNull);
    },
  );

  test(
    'SSE and FCM fetch a new order once and ignore signals after mode switch',
    () async {
      final ds = _FakeOrdersRemoteDataSource();
      final events = StreamController<OrderNotification>();
      final container = ProviderContainer(
        overrides: [
          providerOrdersRemoteDataSourceProvider.overrideWithValue(ds),
          authRepositoryProvider.overrideWithValue(_SignedInAuthRepo()),
          providerDashboardProvider.overrideWith(_StaticDashboard.new),
          orderNotificationEventsProvider.overrideWith((ref) => events.stream),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(events.close);
      await container.read(authNotifierProvider.notifier).refreshSession();
      await container.read(providerDashboardProvider.future);
      final sub = container.listen(providerIncomingOrdersProvider, (_, _) {});
      addTearDown(sub.close);
      await Future<void>.delayed(Duration.zero);
      ds.pendingOrders = [
        {
          'id': 'test-order',
          'providerResponseDeadlineAt': DateTime.now()
              .add(const Duration(seconds: 30))
              .toUtc()
              .toIso8601String(),
        },
      ];
      events.add(
        OrderNotification(
          id: 'n',
          orderId: 'test-order',
          event: 'ORDER_REQUESTED',
          recipientRole: 'PROVIDER',
          createdAt: DateTime.now(),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      final notifier = container.read(providerIncomingOrdersProvider.notifier);
      await notifier.checkPendingOrders(orderId: 'test-order', source: 'fcm');
      expect(container.read(providerIncomingOrdersProvider)?.id, 'test-order');
      expect(ds.requestedIds.where((id) => id == 'test-order'), hasLength(1));
      notifier.stopPolling();
      await notifier.checkPendingOrders(orderId: 'new-order');
      expect(container.read(providerIncomingOrdersProvider), isNull);
      expect(ds.requestedIds, isNot(contains('new-order')));
    },
  );

  testWidgets(
    'an incoming order opens over the income tab and closes on cancellation',
    (tester) async {
      final ds = _FakeOrdersRemoteDataSource();
      final events = StreamController<OrderNotification>();
      final router = GoRouter(
        initialLocation: '/income',
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (_, _, shell) =>
                ProviderMainScreen(navigationShell: shell),
            branches: [
              for (final path in ['/home', '/orders', '/income', '/account'])
                StatefulShellBranch(
                  routes: [GoRoute(path: path, builder: (_, _) => Text(path))],
                ),
            ],
          ),
        ],
      );
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(_SignedInAuthRepo()),
          providerOrdersRemoteDataSourceProvider.overrideWithValue(ds),
          providerDashboardProvider.overrideWith(_StaticDashboard.new),
          orderNotificationEventsProvider.overrideWith((ref) => events.stream),
          resumeProviderTrackingProvider.overrideWith((_) async {}),
        ],
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('/income'), findsOneWidget);
      ds.pendingOrders = [
        {
          'id': 'order-tab',
          'providerResponseDeadlineAt': DateTime.now()
              .add(const Duration(seconds: 30))
              .toUtc()
              .toIso8601String(),
        },
      ];
      void notify(String event) => events.add(
        OrderNotification(
          id: event,
          orderId: 'order-tab',
          event: event,
          recipientRole: 'PROVIDER',
          createdAt: DateTime.now(),
        ),
      );
      notify('ORDER_REQUESTED');
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.byType(IncomingOrderModal), findsOneWidget);
      ds.pendingOrders = [];
      notify('ORDER_CANCELLED');
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.byType(IncomingOrderModal), findsNothing);
      await tester.pumpWidget(const SizedBox());
      container.dispose();
      router.dispose();
      unawaited(events.close());
      await tester.pump();
    },
  );

  test('acceptOrder invalidates providerOrdersListProvider', () async {
    final ds = _FakeOrdersRemoteDataSource();
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(_SignedInAuthRepo()),
        providerOrdersRemoteDataSourceProvider.overrideWithValue(ds),
        providerDashboardProvider.overrideWith(_StaticDashboard.new),
        orderNotificationEventsProvider.overrideWith(
          (ref) => const Stream<OrderNotification>.empty(),
        ),
      ],
    );
    addTearDown(container.dispose);

    await container.read(authNotifierProvider.notifier).refreshSession();
    final sub = container.listen(providerOrdersListProvider, (_, _) {});
    addTearDown(sub.close);
    await container.read(providerOrdersListProvider.future);
    final readsBefore = ds.listReads;

    await container
        .read(providerIncomingOrdersProvider.notifier)
        .acceptOrder('ord-acc');
    await container.read(providerOrdersListProvider.future);

    expect(ds.listReads, greaterThan(readsBefore));
  });

  testWidgets(
    'shows incoming order popup over an active service screen and stays on active work after accept',
    (tester) async {
      final ds = _FakeOrdersRemoteDataSource();
      final events = StreamController<OrderNotification>();
      final router = GoRouter(
        initialLocation: '/home',
        routes: [
          GoRoute(
            path: '/provider/orders/:id',
            builder: (_, state) => Scaffold(
              body: Text('Active work ${state.pathParameters['id']}'),
            ),
          ),
          StatefulShellRoute.indexedStack(
            builder: (_, _, shell) =>
                ProviderMainScreen(navigationShell: shell),
            branches: [
              for (final path in ['/home', '/orders', '/income', '/account'])
                StatefulShellBranch(
                  routes: [GoRoute(path: path, builder: (_, _) => Text(path))],
                ),
            ],
          ),
        ],
      );
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(_SignedInAuthRepo()),
          providerOrdersRemoteDataSourceProvider.overrideWithValue(ds),
          providerDashboardProvider.overrideWith(_StaticDashboard.new),
          orderNotificationEventsProvider.overrideWith((ref) => events.stream),
          resumeProviderTrackingProvider.overrideWith((_) async {}),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      // Provider enters active order execution screen for order-active-1
      router.push('/provider/orders/order-active-1');
      await tester.pumpAndSettle();
      expect(find.text('Active work order-active-1'), findsOneWidget);

      // Another order arrives via SSE while performing order-active-1
      ds.pendingOrders = [
        {
          'id': 'order-new-2',
          'serviceName': 'Sơn gel Hàn Quốc',
          'providerResponseDeadlineAt': DateTime.now()
              .add(const Duration(seconds: 30))
              .toUtc()
              .toIso8601String(),
        },
      ];
      events.add(
        OrderNotification(
          id: 'notice-2',
          orderId: 'order-new-2',
          event: 'ORDER_REQUESTED',
          recipientRole: 'PROVIDER',
          createdAt: DateTime.now(),
        ),
      );
      await tester.pump();
      await tester.pumpAndSettle();

      // Popup MUST appear over the active work screen
      expect(find.byType(IncomingOrderModal), findsOneWidget);

      // Accepting keeps provider on their active work screen
      await tester.tap(find.textContaining('NHẬN ĐƠN'));
      await tester.pumpAndSettle();
      expect(find.byType(IncomingOrderModal), findsNothing);
      expect(find.text('Active work order-active-1'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      container.dispose();
      router.dispose();
      unawaited(events.close());
      await tester.pump();
    },
  );
}
