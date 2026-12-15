import 'dart:async';
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/routing/app_route_observer.dart';
import 'package:mobile/core/widgets/common/app_cached_image.dart';
import 'package:mobile/features/provider/workspace/application/provider_dashboard_notifier.dart';
import 'package:mobile/features/provider/workspace/data/datasources/provider_orders_remote_datasource.dart';
import 'package:mobile/features/provider/workspace/di/provider_workspace_providers.dart';
import 'package:mobile/features/provider/workspace/domain/entities/provider_dashboard_entity.dart';
import 'package:mobile/features/shared/order_notifications/data/order_notifications_remote_datasource.dart';
import 'package:mobile/features/shared/order_notifications/domain/order_notification.dart';
import 'package:mobile/features/shared/order_notifications/presentation/order_notifications_provider.dart';

class _IdleSseAdapter implements HttpClientAdapter {
  final StreamController<Uint8List> controller;
  _IdleSseAdapter(this.controller);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody(
      controller.stream,
      200,
      headers: {
        Headers.contentTypeHeader: ['text/event-stream'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _CountingProviderOrdersDataSource
    implements ProviderOrdersRemoteDataSource {
  int pendingReads = 0;

  @override
  Future<List<Map<String, dynamic>>> getPendingOrders({
    String? orderId,
    Set<String> skipped = const {},
  }) async {
    pendingReads++;
    return const [];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _OnlineDashboard extends ProviderDashboardNotifier {
  @override
  Future<ProviderDashboardEntity> build() async =>
      const ProviderDashboardEntity(isOnline: true, availabilityVerified: true);
}

class _VisibilityProbe extends StatefulWidget {
  final ValueChanged<bool> onChanged;
  const _VisibilityProbe({required this.onChanged});

  @override
  State<_VisibilityProbe> createState() => _VisibilityProbeState();
}

class _VisibilityProbeState extends State<_VisibilityProbe>
    with WidgetsBindingObserver, RouteAware, RouteVisibility {
  @override
  void onVisibilityChanged(bool visible) => widget.onChanged(visible);

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

void main() {
  testWidgets('RouteVisibility notifies false when TickerMode disables tab', (
    tester,
  ) async {
    final events = <bool>[];
    final tickerEnabled = ValueNotifier<bool>(true);
    addTearDown(tickerEnabled.dispose);

    await tester.pumpWidget(
      MaterialApp(
        navigatorObservers: [appRouteObserver],
        home: ValueListenableBuilder<bool>(
          valueListenable: tickerEnabled,
          builder: (_, enabled, __) => TickerMode(
            enabled: enabled,
            child: _VisibilityProbe(onChanged: events.add),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(events, [true]);

    tickerEnabled.value = false;
    await tester.pump();
    expect(events, [true, false]);

    tickerEnabled.value = true;
    await tester.pump();
    expect(events, [true, false, true]);
  });

  testWidgets(
    'AppCachedImage preserves aspect ratio by omitting memCacheHeight and caps disk cache width',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                AppCachedImage.avatar(
                  imageUrl: 'https://example.test/avatar.jpg',
                  size: 48,
                ),
                AppCachedImage.thumbnail(
                  imageUrl: 'https://example.test/thumb.jpg',
                  width: 80,
                  height: 80,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();

      final images = tester
          .widgetList<CachedNetworkImage>(find.byType(CachedNetworkImage))
          .toList();
      expect(images, hasLength(2));
      for (final img in images) {
        expect(img.memCacheWidth, isNotNull);
        expect(img.memCacheHeight, isNull);
        expect(img.maxWidthDiskCache, isNotNull);
      }
    },
  );

  test('OrderNotificationsRemoteDataSource reports SSE connected before first event and false on disconnect', () async {
    final streamCtrl = StreamController<Uint8List>();
    final states = <bool>[];
    final connectedCompleter = Completer<void>();
    final disconnectedCompleter = Completer<void>();
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost:5000/api'))
      ..httpClientAdapter = _IdleSseAdapter(streamCtrl);
    final source = OrderNotificationsRemoteDataSource(dio);
    final cancel = CancelToken();

    final sub = source
        .watch(
          cancelToken: cancel,
          onConnectionChanged: (connected) {
            states.add(connected);
            if (connected && !connectedCompleter.isCompleted) {
              connectedCompleter.complete();
            } else if (!connected && !disconnectedCompleter.isCompleted) {
              disconnectedCompleter.complete();
            }
          },
        )
        .listen((_) {});
    await connectedCompleter.future.timeout(const Duration(seconds: 2));

    expect(states, [true]);

    cancel.cancel();
    await streamCtrl.close();
    await disconnectedCompleter.future.timeout(const Duration(seconds: 2));
    await sub.cancel();
    expect(states, [true, false]);
  });

  test('ProviderIncomingOrdersNotifier stretches fallback poll to 25s when SSE is connected (no 5s radio hammering)', () {
    fakeAsync((async) {
      final ds = _CountingProviderOrdersDataSource();
      final container = ProviderContainer(
        overrides: [
          providerOrdersRemoteDataSourceProvider.overrideWithValue(ds),
          providerDashboardProvider.overrideWith(_OnlineDashboard.new),
          orderNotificationEventsProvider.overrideWith(
            (ref) => const Stream<OrderNotification>.empty(),
          ),
          orderNotificationSseConnectedProvider.overrideWith((ref) => true),
        ],
      );
      addTearDown(container.dispose);

      container.read(providerDashboardProvider);
      async.flushMicrotasks();
      final sub = container.listen(providerIncomingOrdersProvider, (_, _) {});
      addTearDown(sub.close);
      async.flushMicrotasks();

      // Initial check when going online
      expect(ds.pendingReads, 1);

      // After 20s with healthy SSE, zero extra 5s polls should have fired.
      async.elapse(const Duration(seconds: 20));
      expect(ds.pendingReads, 1);

      // At 25s, single fallback poll fires.
      async.elapse(const Duration(seconds: 6));
      expect(ds.pendingReads, 2);

      // When SSE drops, immediately tightens back to 5s fallback SLA.
      container.read(orderNotificationSseConnectedProvider.notifier).state =
          false;
      async.flushMicrotasks();
      async.elapse(const Duration(seconds: 6));
      expect(ds.pendingReads, 3);
      container.read(orderNotificationSseConnectedProvider.notifier).state =
          true;
      async.flushMicrotasks();
      expect(ds.pendingReads, 4);
    });
  });
}
