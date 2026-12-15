import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:mobile/core/utils/safe_lifecycle_binding.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mobile/core/network/dio_client.dart';
import 'package:mobile/features/shared/auth/di/auth_providers.dart';

import '../data/order_notifications_remote_datasource.dart';
import '../domain/order_notification.dart';

/// Theo dõi trạng thái app đang ở foreground (không đóng SSE khi inactive tạm thời).
final appIsForegroundProvider =
    StateNotifierProvider<_AppForegroundNotifier, bool>(
      (ref) => _AppForegroundNotifier(),
    );

class _AppForegroundNotifier extends StateNotifier<bool>
    with WidgetsBindingObserver {
  _AppForegroundNotifier() : super(true) {
    state = tryRegisterLifecycleObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState appState) {
    if (appState == AppLifecycleState.inactive) return;
    final fg = appState == AppLifecycleState.resumed;
    if (state != fg) state = fg;
  }

  @override
  void dispose() {
    tryUnregisterLifecycleObserver(this);
    super.dispose();
  }
}

/// Trạng thái kết nối thực tế của luồng SSE `/me/notifications/events`.
/// Bật `true` ngay khi handshake HTTP 200 mở stream thành công (không cần đợi sự kiện đầu tiên)
/// và hạ về `false` ngay khi stream ngắt kết nối hoặc app ẩn nền.
final orderNotificationSseConnectedProvider = StateProvider<bool>(
  (ref) => false,
);

final orderNotificationsRemoteDataSourceProvider =
    Provider<OrderNotificationsRemoteDataSource>((ref) {
      ref.watch(authNotifierProvider.select((auth) => auth.valueOrNull?.id));
      return OrderNotificationsRemoteDataSource(ref.watch(dioProvider));
    });

final orderNotificationsProvider = FutureProvider.autoDispose
    .family<List<OrderNotification>, String>(
      (ref, userId) =>
          ref.watch(orderNotificationsRemoteDataSourceProvider).list(),
    );

final orderNotificationEventsProvider = StreamProvider<OrderNotification>((
  ref,
) {
  final userId = ref.watch(
    authNotifierProvider.select((auth) => auth.valueOrNull?.id),
  );
  final isForeground = ref.watch(appIsForegroundProvider);
  if (userId == null || !isForeground) {
    Future<void>.microtask(() {
      try {
        ref.read(orderNotificationSseConnectedProvider.notifier).state = false;
      } catch (_) {}
    });
    return const Stream.empty();
  }
  final cancelToken = CancelToken();
  var disposed = false;
  void setConnected(bool value) {
    if (disposed) return;
    Future<void>.microtask(() {
      if (disposed) return;
      try {
        final notifier = ref.read(
          orderNotificationSseConnectedProvider.notifier,
        );
        if (notifier.state != value) {
          notifier.state = value;
        }
      } catch (_) {}
    });
  }

  ref.onDispose(() {
    disposed = true;
    cancelToken.cancel();
    Future<void>.microtask(() {
      try {
        ref.read(orderNotificationSseConnectedProvider.notifier).state = false;
      } catch (_) {}
    });
  });
  return ref
      .watch(orderNotificationsRemoteDataSourceProvider)
      .watch(cancelToken: cancelToken, onConnectionChanged: setConnected);
});
