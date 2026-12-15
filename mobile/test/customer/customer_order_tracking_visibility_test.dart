import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:mobile/core/routing/app_route_observer.dart';
import 'package:mobile/features/customer/orders/domain/entities/customer_order_entity.dart';
import 'package:mobile/features/customer/orders/domain/repositories/customer_orders_repository.dart';
import 'package:mobile/features/customer/orders/presentation/providers/customer_orders_providers.dart';
import 'package:mobile/features/customer/orders/presentation/screens/customer_order_detail_screen.dart';
import 'package:mobile/features/customer/orders/presentation/screens/customer_order_tracking_screen.dart';
import 'package:mobile/features/shared/order_safety/data/order_safety_repository.dart';
import 'package:mobile/features/shared/order_safety/domain/order_safety.dart';
import 'package:mobile/features/shared/tracking/domain/order_tracking_snapshot.dart';
import 'package:mobile/features/shared/tracking/presentation/order_tracking_provider.dart';

class _OfflineOrders implements CustomerOrdersRepository {
  @override
  Future<CustomerOrderEntity> getMyOrderById(String orderId) async {
    throw StateError('offline');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ActiveOrders implements CustomerOrdersRepository {
  final String status;
  _ActiveOrders([this.status = 'EN_ROUTE']);
  @override
  Future<CustomerOrderEntity> getMyOrderById(String orderId) async {
    return CustomerOrderEntity(
      id: orderId,
      bookingType: 'ASAP',
      status: status,
      serviceName: 'Cắt tóc nam',
      servicePriceAmount: 100000,
      totalAmount: 100000,
      addressLine: '12 Nguyễn Trãi, Hà Nội',
      addressLatitude: 21.0,
      addressLongitude: 105.8,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSafetyRepo implements OrderSafetyRepository {
  @override
  Future<SafetyIncident> mine(SafetyScope scope, CancelToken cancel) async =>
      const SafetyIncident(id: 'none', status: 'CLOSED');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final tracking in [false, true]) {
    for (final status in ['ACCEPTED', 'EN_ROUTE', 'ARRIVED', 'IN_PROGRESS']) {
      testWidgets(
        'customer ${tracking ? 'tracking' : 'detail'} shows SOS only after arrival: $status',
        (tester) async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                customerOrdersRepositoryProvider.overrideWithValue(
                  _ActiveOrders(status),
                ),
                orderSafetyRepositoryProvider.overrideWithValue(
                  _FakeSafetyRepo(),
                ),
                orderTrackingProvider('order-1')
                    .overrideWith((ref) => const Stream.empty()),
              ],
              child: MaterialApp(
                home: tracking
                    ? const CustomerOrderTrackingScreen(orderId: 'order-1')
                    : const CustomerOrderDetailScreen(orderId: 'order-1'),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            find.text('SOS'),
            ['ARRIVED', 'IN_PROGRESS'].contains(status)
                ? findsOneWidget
                : findsNothing,
          );
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  }
  testWidgets('tracking screen handles route and app lifecycle while offline', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          customerOrdersRepositoryProvider.overrideWithValue(_OfflineOrders()),
        ],
        child: MaterialApp(
          navigatorObservers: [appRouteObserver],
          home: const CustomerOrderTrackingScreen(orderId: 'order-1'),
        ),
      ),
    );
    await tester.pump();

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('Other screen')),
      ),
    );
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    navigator.pop();
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'tracking screen handles back and top-right detail icon cleanly',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const orderId = '25a79444-b480-49ea-a46f-fd392bf9faea';
      final router = GoRouter(
        observers: [appRouteObserver],
        initialLocation: '/appointments',
        routes: [
          GoRoute(
            path: '/appointments',
            builder: (_, _) => const Scaffold(body: Text('Appointments')),
          ),
          GoRoute(
            path: '/appointments/:id',
            builder: (_, state) =>
                CustomerOrderDetailScreen(orderId: state.pathParameters['id']!),
          ),
          GoRoute(
            path: '/appointments/:id/tracking',
            builder: (_, state) => CustomerOrderTrackingScreen(
              orderId: state.pathParameters['id']!,
            ),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            customerOrdersRepositoryProvider.overrideWithValue(_ActiveOrders()),
            orderSafetyRepositoryProvider.overrideWithValue(_FakeSafetyRepo()),
            orderTrackingProvider(orderId).overrideWith(
              (ref) => Stream.value(
                OrderTrackingSnapshot(
                  status: 'EN_ROUTE',
                  position: const LatLng(21.001, 105.801),
                  capturedAt: DateTime.now(),
                  routePoints: const [],
                  distanceMeters: 150,
                  durationSeconds: 60,
                ),
              ),
            ),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      router.push('/appointments/$orderId/tracking');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);

      // Tap top-right receipt icon
      await tester.tap(find.byTooltip('Xem chi tiết đơn'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);

      // Pop back from detail to tracking
      router.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);

      // Tap back button on tracking screen
      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      expect(find.text('Appointments'), findsOneWidget);

      // Also test root entry via router.go (canPop == false) + Back -> /appointments
      router.go('/appointments/$orderId/tracking');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      expect(find.text('Appointments'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
