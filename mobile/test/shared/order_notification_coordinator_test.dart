import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/features/shared/auth/di/auth_providers.dart';
import 'package:mobile/features/shared/auth/domain/entities/user_entity.dart';
import 'package:mobile/features/shared/auth/domain/repositories/auth_repository.dart';
import 'package:mobile/features/shared/order_notifications/domain/order_notification.dart';
import 'package:mobile/features/shared/order_notifications/presentation/order_notification_coordinator.dart';
import 'package:mobile/features/shared/order_notifications/presentation/order_notifications_provider.dart';
import 'package:mobile/features/customer/orders/domain/entities/customer_order_entity.dart';
import 'package:mobile/features/customer/orders/domain/repositories/customer_orders_repository.dart';
import 'package:mobile/features/customer/orders/presentation/providers/customer_orders_providers.dart';
import 'package:mobile/features/shared/order_add_ons/application/order_add_ons_controller.dart';
import 'package:mobile/features/shared/order_safety/application/order_safety_controller.dart';

import '../support/add_on_fakes.dart'
    show FakeAddOnsRepository, addOnJson, orderJson;
import '../support/order_safety_fakes.dart' show FakeSafetyRepository;

Widget _coordinatedApp(
  GoRouter router,
  GlobalKey<ScaffoldMessengerState> messengerKey,
) => MaterialApp.router(
  routerConfig: router,
  scaffoldMessengerKey: messengerKey,
  builder: (_, child) => OrderNotificationCoordinator(
    router: router,
    messengerKey: messengerKey,
    child: child!,
  ),
);

void main() {
  testWidgets(
    'a delayed request cannot show a popup after returning to splash',
    (tester) async {
      final router = GoRouter(
        initialLocation: '/home',
        routes: [
          for (final path in ['/home', '/splash'])
            GoRoute(
              path: path,
              builder: (_, _) => Scaffold(body: Text(path)),
            ),
        ],
      );
      addTearDown(router.dispose);
      final orders = _DelayedOrders();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(_SignedInRepository()),
            customerOrdersRepositoryProvider.overrideWithValue(orders),
            orderNotificationsProvider.overrideWith(
              (ref, userId) async => [
                OrderNotification.fromJson({
                  'id': 'notice-delayed',
                  'orderId': 'order-1',
                  'event': 'CANCELLATION_REQUESTED',
                  'recipientRole': 'CUSTOMER',
                  'createdAt': DateTime.now().toUtc().toIso8601String(),
                }),
              ],
            ),
            orderNotificationEventsProvider.overrideWith(
              (ref) => const Stream.empty(),
            ),
          ],
          child: _coordinatedApp(router, GlobalKey<ScaffoldMessengerState>()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      router.go('/splash');
      await tester.pumpAndSettle();
      orders.response.complete(
        await _OrdersRepository('PENDING_CUSTOMER').getMyOrderById('order-1'),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      router.go('/home');
      await tester.pumpAndSettle();
      expect(find.text('Yêu cầu hủy đơn'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final startup in ['/splash', '/auth/otp', '/onboarding']) {
    for (final event in [
      'CANCELLATION_REQUESTED',
      'ORDER_ADD_ON_REQUESTED',
      'ORDER_RESCHEDULE_REQUESTED',
    ]) {
      testWidgets('$event waits until leaving $startup and appears once', (
        tester,
      ) async {
        final router = GoRouter(
          initialLocation: startup,
          routes: [
            for (final path in ['/splash', '/auth/otp', '/onboarding', '/home'])
              GoRoute(
                path: path,
                builder: (_, _) => Scaffold(body: Text(path)),
              ),
          ],
        );
        addTearDown(router.dispose);
        final now = DateTime.now().toUtc();
        final addon = addOnJson(
          id: 'addon-startup',
          expires: now.add(const Duration(minutes: 20)),
        );
        final addOns = FakeAddOnsRepository()
          ..current = orderJson(items: [addon]);
        final messenger = GlobalKey<ScaffoldMessengerState>();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authRepositoryProvider.overrideWithValue(_SignedInRepository()),
              customerOrdersRepositoryProvider.overrideWithValue(
                _OrdersRepository(
                  event == 'CANCELLATION_REQUESTED'
                      ? 'PENDING_CUSTOMER'
                      : 'NONE',
                  addOnItems: event == 'ORDER_ADD_ON_REQUESTED' ? [addon] : [],
                  bookingType: 'SCHEDULED',
                  orderStatus: event == 'ORDER_RESCHEDULE_REQUESTED'
                      ? 'ACCEPTED'
                      : 'IN_PROGRESS',
                  scheduledAt: now.add(const Duration(hours: 3)),
                  rescheduleRequest: event != 'ORDER_RESCHEDULE_REQUESTED'
                      ? null
                      : {
                          'id': 'res-startup',
                          'requestedByRole': 'PROVIDER',
                          'status': 'PENDING',
                          'proposedStartAt': now
                              .add(const Duration(hours: 5))
                              .toIso8601String(),
                          'proposedEndAt': now
                              .add(const Duration(hours: 6))
                              .toIso8601String(),
                          'expiresAt': now
                              .add(const Duration(minutes: 20))
                              .toIso8601String(),
                          'createdAt': now.toIso8601String(),
                        },
                ),
              ),
              orderAddOnsProvider.overrideWith(
                (ref, scope) => OrderAddOnsController(
                  addOns,
                  scope,
                  safetyBlocked: () => false,
                ),
              ),
              orderSafetyProvider.overrideWith(
                (ref, scope) =>
                    OrderSafetyController(FakeSafetyRepository(), scope),
              ),
              orderNotificationsProvider.overrideWith(
                (ref, userId) async => [
                  OrderNotification.fromJson({
                    'id': 'notice-startup',
                    'orderId': 'order-1',
                    'event': event,
                    'recipientRole': 'CUSTOMER',
                    'createdAt': now.toIso8601String(),
                  }),
                ],
              ),
              orderNotificationEventsProvider.overrideWith(
                (ref) => const Stream.empty(),
              ),
            ],
            child: _coordinatedApp(router, messenger),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text(startup), findsOneWidget);
        router.go('/home');
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
        final dialogContext = tester.element(find.byType(AlertDialog));
        Navigator.of(dialogContext).pop();
        await tester.pumpAndSettle();
        router.go('/home');
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
  testWidgets('renders child without intrusive snackbar popups', (
    tester,
  ) async {
    final messengerKey = GlobalKey<ScaffoldMessengerState>();
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => const Scaffold(body: Text('Trang chủ')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(_SignedInRepository()),
          customerOrdersRepositoryProvider.overrideWithValue(
            _OrdersRepository('DENIED'),
          ),
          orderNotificationsProvider.overrideWith(
            (ref, userId) async => [
              OrderNotification.fromJson({
                'id': 'notice-1',
                'orderId': 'order-1',
                'event': 'CANCELLATION_REQUESTED',
                'recipientRole': 'CUSTOMER',
                'createdAt': '2026-10-20T07:00:00.000Z',
              }),
            ],
          ),
          orderNotificationEventsProvider.overrideWith(
            (ref) => const Stream.empty(),
          ),
        ],
        child: _coordinatedApp(router, messengerKey),
      ),
    );

    await tester.pumpAndSettle();
    expect(find.text('Trang chủ'), findsOneWidget);
    // Không hiện SnackBar gây phiền màn hình
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('Xem đơn'), findsNothing);
  });

  testWidgets('prompts customer for an unresolved cancellation request', (
    tester,
  ) async {
    final messengerKey = GlobalKey<ScaffoldMessengerState>();
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, __) => const Scaffold()),
        GoRoute(
          path: '/appointments/:id',
          builder: (_, __) => const Scaffold(),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(_SignedInRepository()),
          customerOrdersRepositoryProvider.overrideWithValue(
            _OrdersRepository('PENDING_CUSTOMER'),
          ),
          orderNotificationsProvider.overrideWith(
            (ref, userId) async => [
              OrderNotification.fromJson({
                'id': 'notice-2',
                'orderId': 'order-1',
                'event': 'CANCELLATION_REQUESTED',
                'recipientRole': 'CUSTOMER',
                'createdAt': '2026-10-20T07:00:00.000Z',
              }),
            ],
          ),
          orderNotificationEventsProvider.overrideWith(
            (ref) => const Stream.empty(),
          ),
        ],
        child: _coordinatedApp(router, messengerKey),
      ),
    );

    await tester.pumpAndSettle();
    expect(find.text('Xem yêu cầu'), findsOneWidget);
  });

  testWidgets('prompts customer with popup dialog for pending add-on request', (
    tester,
  ) async {
    final messengerKey = GlobalKey<ScaffoldMessengerState>();
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, __) => const Scaffold()),
        GoRoute(
          path: '/appointments/:id/tracking',
          builder: (_, __) => const Scaffold(),
        ),
      ],
    );
    addTearDown(router.dispose);

    final proposalMap = addOnJson(
      id: 'addon-1',
      expires: DateTime.now().add(const Duration(minutes: 10)),
    );
    final addOnsRepo = FakeAddOnsRepository()
      ..current = orderJson(items: [proposalMap]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(_SignedInRepository()),
          customerOrdersRepositoryProvider.overrideWithValue(
            _OrdersRepository('NONE', addOnItems: [proposalMap]),
          ),
          orderAddOnsProvider.overrideWith(
            (ref, arg) => OrderAddOnsController(
              addOnsRepo,
              arg,
              safetyBlocked: () => false,
            ),
          ),
          orderSafetyProvider.overrideWith(
            (ref, arg) => OrderSafetyController(FakeSafetyRepository(), arg),
          ),
          orderNotificationsProvider.overrideWith(
            (ref, userId) async => [
              OrderNotification.fromJson({
                'id': 'notice-addon-1',
                'orderId': 'order-1',
                'event': 'ORDER_ADD_ON_REQUESTED',
                'recipientRole': 'CUSTOMER',
                'createdAt': '2026-10-20T07:00:00.000Z',
              }),
            ],
          ),
          orderNotificationEventsProvider.overrideWith(
            (ref) => const Stream.empty(),
          ),
        ],
        child: _coordinatedApp(router, messengerKey),
      ),
    );

    await tester.pumpAndSettle();
    expect(find.text('Đề nghị thêm dịch vụ'), findsOneWidget);
    expect(find.text('Nhuộm tóc'), findsOneWidget);
    expect(find.text('Từ chối'), findsOneWidget);
    expect(find.text('Đồng ý'), findsOneWidget);

    await tester.tap(find.text('Đồng ý'));
    await tester.pumpAndSettle();
    expect(addOnsRepo.decisions, 1);
    expect(find.text('Đề nghị thêm dịch vụ'), findsNothing);
  });

  testWidgets(
    'queues multiple unread prompts instead of dropping subsequent ones',
    (tester) async {
      final messengerKey = GlobalKey<ScaffoldMessengerState>();
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, __) => const Scaffold()),
          GoRoute(
            path: '/appointments/:id',
            builder: (_, __) => const Scaffold(),
          ),
        ],
      );
      addTearDown(router.dispose);

      final proposalMap = addOnJson(
        id: 'addon-2',
        expires: DateTime.now().add(const Duration(minutes: 5)),
      );
      final addOnsRepo = FakeAddOnsRepository()
        ..current = orderJson(items: [proposalMap]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(_SignedInRepository()),
            customerOrdersRepositoryProvider.overrideWithValue(
              _OrdersRepository('PENDING_CUSTOMER', addOnItems: [proposalMap]),
            ),
            orderAddOnsProvider.overrideWith(
              (ref, arg) => OrderAddOnsController(
                addOnsRepo,
                arg,
                safetyBlocked: () => false,
              ),
            ),
            orderSafetyProvider.overrideWith(
              (ref, arg) => OrderSafetyController(FakeSafetyRepository(), arg),
            ),
            orderNotificationsProvider.overrideWith(
              (ref, userId) async => [
                OrderNotification.fromJson({
                  'id': 'notice-cancel',
                  'orderId': 'order-1',
                  'event': 'CANCELLATION_REQUESTED',
                  'recipientRole': 'CUSTOMER',
                  'createdAt': '2026-10-20T07:00:00.000Z',
                }),
                OrderNotification.fromJson({
                  'id': 'notice-addon',
                  'orderId': 'order-2',
                  'event': 'ORDER_ADD_ON_REQUESTED',
                  'recipientRole': 'CUSTOMER',
                  'createdAt': '2026-10-20T07:01:00.000Z',
                }),
              ],
            ),
            orderNotificationEventsProvider.overrideWith(
              (ref) => const Stream.empty(),
            ),
          ],
          child: _coordinatedApp(router, messengerKey),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.text('Yêu cầu hủy đơn'), findsOneWidget);
      await tester.tap(find.text('Xem yêu cầu'));
      await tester.pumpAndSettle();

      expect(find.text('Đề nghị thêm dịch vụ'), findsOneWidget);
    },
  );

  testWidgets(
    'refreshes on SSE ORDER_RESCHEDULE_REQUESTED and prompts customer with pending reschedule dialog',
    (tester) async {
      final messengerKey = GlobalKey<ScaffoldMessengerState>();
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, __) => const Scaffold()),
          GoRoute(
            path: '/appointments/:id',
            builder: (_, __) => const Scaffold(body: Text('Chi tiết lịch hẹn')),
          ),
        ],
      );
      addTearDown(router.dispose);

      final events = StreamController<OrderNotification>.broadcast();
      addTearDown(events.close);

      final now = DateTime.now().toUtc();
      final scheduledAt = now.add(const Duration(hours: 3));
      final proposedStart = now.add(const Duration(hours: 5));
      var currentNotifications = <OrderNotification>[];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(_SignedInRepository()),
            customerOrdersRepositoryProvider.overrideWithValue(
              _OrdersRepository(
                'NONE',
                bookingType: 'SCHEDULED',
                orderStatus: 'ACCEPTED',
                scheduledAt: scheduledAt,
                rescheduleRequest: {
                  'id': 'res-1',
                  'requestedByRole': 'PROVIDER',
                  'status': 'PENDING',
                  'proposedStartAt': proposedStart.toIso8601String(),
                  'proposedEndAt': proposedStart
                      .add(const Duration(minutes: 45))
                      .toIso8601String(),
                  'expiresAt': now
                      .add(const Duration(minutes: 30))
                      .toIso8601String(),
                  'createdAt': now.toIso8601String(),
                },
              ),
            ),
            orderNotificationsProvider.overrideWith(
              (ref, userId) async => currentNotifications,
            ),
            orderNotificationEventsProvider.overrideWith(
              (ref) => events.stream,
            ),
          ],
          child: _coordinatedApp(router, messengerKey),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Đề xuất đổi giờ mới'), findsNothing);

      final rescheduleNotice = OrderNotification.fromJson({
        'id': 'notice-reschedule-1',
        'orderId': 'order-1',
        'event': 'ORDER_RESCHEDULE_REQUESTED',
        'recipientRole': 'CUSTOMER',
        'createdAt': now.toIso8601String(),
      });
      currentNotifications = [rescheduleNotice];
      events.add(rescheduleNotice);

      await tester.pumpAndSettle();
      expect(find.text('Đề xuất đổi giờ mới'), findsOneWidget);
      expect(find.text('Xem đề xuất'), findsOneWidget);
    },
  );
}

class _SignedInRepository implements AuthRepository {
  @override
  Future<UserEntity?> getCurrentUser() async =>
      const UserEntity(id: 'customer-1');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _DelayedOrders extends _OrdersRepository {
  _DelayedOrders() : super('PENDING_CUSTOMER');
  final response = Completer<CustomerOrderEntity>();
  @override
  Future<CustomerOrderEntity> getMyOrderById(String orderId) => response.future;
}

class _OrdersRepository implements CustomerOrdersRepository {
  final String cancellationStatus;
  final List<Map<String, dynamic>> addOnItems;
  final String bookingType;
  final String? orderStatus;
  final DateTime? scheduledAt;
  final Map<String, dynamic>? rescheduleRequest;

  _OrdersRepository(
    this.cancellationStatus, {
    this.addOnItems = const [],
    this.bookingType = 'ASAP',
    this.orderStatus,
    this.scheduledAt,
    this.rescheduleRequest,
  });

  @override
  Future<CustomerOrderEntity> getMyOrderById(String orderId) async =>
      CustomerOrderEntity.fromJson({
        'id': orderId,
        'bookingType': bookingType,
        'status':
            orderStatus ??
            (cancellationStatus == 'NONE' ? 'IN_PROGRESS' : 'EN_ROUTE'),
        if (scheduledAt != null)
          'scheduledAt': scheduledAt!.toUtc().toIso8601String(),
        'serviceName': 'Cắt tóc',
        'servicePriceAmount': 120000,
        'totalAmount': 120000,
        'currencyCode': 'VND',
        'durationMinutes': 45,
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
        if (cancellationStatus != 'NONE')
          'cancellationRequest': {
            'id': 'cancel-1',
            'reason': 'TRANSPORT_ISSUE',
            'status': cancellationStatus,
          },
        if (addOnItems.isNotEmpty) 'addOns': addOnItems,
        if (rescheduleRequest != null) 'rescheduleRequest': rescheduleRequest,
      });

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
