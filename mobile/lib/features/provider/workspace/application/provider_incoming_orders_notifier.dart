import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:mobile/core/utils/safe_lifecycle_binding.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile/features/provider/income/di/provider_income_providers.dart';

import 'provider_upcoming_appointments_provider.dart';

import '../data/datasources/provider_orders_remote_datasource.dart';
import '../di/provider_workspace_providers.dart';
import '../domain/entities/incoming_order_entity.dart';

import 'package:mobile/features/shared/auth/di/auth_providers.dart';
import 'package:mobile/features/shared/notifications/presentation/providers/notifications_providers.dart';
import 'package:mobile/features/shared/order_notifications/presentation/order_notifications_provider.dart';
import 'package:mobile/features/shared/order_notifications/domain/order_notification.dart';

class ProviderIncomingOrdersNotifier extends StateNotifier<IncomingOrderEntity?>
    with WidgetsBindingObserver {
  final ProviderOrdersRemoteDataSource _dataSource;
  final Ref _ref;

  Timer? _pollTimer;
  Duration? _pollInterval;
  final Set<String> _dismissedOrderIds = {};
  String? _loadingOrderId;
  int _generation = 0;
  bool get _isActiveProvider => _foreground && !_stoppedForMode;
  bool get _canPollAutomatically =>
      _isActiveProvider &&
      _ref.read(providerDashboardProvider).valueOrNull?.isOnline == true;
  bool _isPolling = false;
  bool _recheckQueued = false;
  bool _isActing = false;
  bool _foreground = true;
  bool _sseHealthy = false;
  bool _stoppedForMode = false;

  ProviderIncomingOrdersNotifier(this._dataSource, this._ref) : super(null) {
    _foreground = tryRegisterLifecycleObserver(this);
    _sseHealthy = _ref.read(orderNotificationSseConnectedProvider);

    final initialOnline =
        _ref.read(providerDashboardProvider).valueOrNull?.isOnline == true;
    _syncPolling(initialOnline);
    _ref.listen<bool>(orderNotificationSseConnectedProvider, (_, healthy) {
      if (healthy != _sseHealthy) {
        _sseHealthy = healthy;
        final isOnline =
            _ref.read(providerDashboardProvider).valueOrNull?.isOnline == true;
        if (isOnline && _foreground && !_stoppedForMode) {
          _syncPolling(true, skipImmediateCheck: true);
          if (healthy) {
            unawaited(
              checkPendingOrders(queueIfBusy: true, source: 'reconnect'),
            );
          }
        }
      }
    });
    _ref.listen<AsyncValue<OrderNotification>>(
      orderNotificationEventsProvider,
      (_, next) {
        final notice = next.valueOrNull;
        if (notice?.recipientRole != 'PROVIDER') return;
        final userId = _ref.read(authNotifierProvider).valueOrNull?.id;
        if (userId != null &&
            _ref.exists(notificationsNotifierProvider(userId))) {
          _ref.invalidate(notificationsNotifierProvider(userId));
        }
        if (notice!.event == 'ORDER_REQUESTED') {
          _dismissedOrderIds.remove(notice.orderId);
          unawaited(
            checkPendingOrders(
              orderId: notice.orderId,
              queueIfBusy: true,
              source: 'sse',
              allowWhenOffline: true,
            ),
          );
        } else if (state?.id == notice.orderId ||
            _loadingOrderId == notice.orderId) {
          unawaited(
            checkPendingOrders(
              queueIfBusy: true,
              source: 'sse',
              allowWhenOffline: true,
            ),
          );
        }
      },
    );
    // Lắng nghe khi thợ chuyển trạng thái Online/Offline
    _ref.listen<AsyncValue<dynamic>>(providerDashboardProvider, (prev, next) {
      final wasOnline = prev?.valueOrNull?.isOnline == true;
      final isNowOnline = next.valueOrNull?.isOnline == true;
      if (isNowOnline) {
        if (!wasOnline) {
          _syncPolling(true);
        }
      } else {
        _generation++;
        _syncPolling(false);
        if (state != null) {
          state = null;
        }
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) return;
    final fg = state == AppLifecycleState.resumed;
    if (_foreground == fg) return;
    _foreground = fg;
    final isOnline =
        _ref.read(providerDashboardProvider).valueOrNull?.isOnline == true;
    if (_foreground && isOnline && !_stoppedForMode) {
      _syncPolling(true, skipImmediateCheck: true);
      unawaited(checkPendingOrders(queueIfBusy: true, source: 'resume'));
    } else {
      _generation++;
      this.state = null;
      _cancelTimer();
    }
  }

  void stopPolling() {
    _generation++;
    _stoppedForMode = true;
    state = null;
    _cancelTimer();
  }

  void _cancelTimer() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _pollInterval = null;
  }

  void _syncPolling(bool isOnline, {bool skipImmediateCheck = false}) {
    if (!isOnline || !_foreground || _stoppedForMode) {
      _cancelTimer();
      return;
    }
    // Khi SSE thực sự đang kết nối, giãn chu kỳ poll dự phòng lên 25s (tiết kiệm 5x request radio);
    // nếu SSE đứt kết nối thì hạ ngay về 5s để giữ SLA nhận đơn.
    final desiredInterval = Duration(seconds: _sseHealthy ? 25 : 5);
    final wasInactive = _pollTimer == null;
    if (_pollTimer != null && _pollInterval != desiredInterval) {
      _cancelTimer();
    }
    _pollTimer ??= Timer.periodic(desiredInterval, (_) {
      checkPendingOrders();
    });
    _pollInterval = desiredInterval;
    if (wasInactive && !skipImmediateCheck) {
      // Gọi ngay lần đầu khi chuyển sang trạng thái online / quay lại foreground
      unawaited(checkPendingOrders(queueIfBusy: true));
    }
  }

  @override
  void dispose() {
    tryUnregisterLifecycleObserver(this);
    _cancelTimer();
    super.dispose();
  }

  /// Mở trực tiếp popup nhận đơn cho một đơn `PENDING_PROVIDER` khi thợ bấm từ danh sách/thông báo.
  void presentOrder(IncomingOrderEntity order) {
    if (!_isActiveProvider || order.isExpired) return;
    _dismissedOrderIds.remove(order.id);
    state = order;
  }

  /// Tải lại và mở popup nhận đơn theo `orderId` (dùng khi bấm từ thông báo hoặc danh sách).
  Future<bool> openOrderPopup(String orderId) async {
    if (!_isActiveProvider) return false;
    _dismissedOrderIds.remove(orderId);
    await checkPendingOrders(
      orderId: orderId,
      queueIfBusy: true,
      source: 'manual',
      allowWhenOffline: true,
    );
    return state?.id == orderId;
  }

  /// Kiểm tra các đơn hàng mới đang chờ thợ phản hồi
  Future<void> checkPendingOrders({
    bool queueIfBusy = false,
    String? orderId,
    String source = 'polling',
    bool allowWhenOffline = false,
  }) async {
    final canFetch = allowWhenOffline || source == 'fcm' || source == 'sse'
        ? _isActiveProvider
        : _canPollAutomatically;
    if (!canFetch) return;
    if (orderId != null &&
        (_dismissedOrderIds.contains(orderId) ||
            state?.id == orderId ||
            (_isPolling && _loadingOrderId == orderId))) {
      return;
    }
    if (_isPolling || _isActing) {
      if (queueIfBusy) _recheckQueued = true;
      return;
    }
    // The next authoritative list read after the open order closes picks up queued offers.
    if (orderId != null && state != null && !state!.isExpired) return;
    _isPolling = true;
    _loadingOrderId = orderId;
    _recheckQueued = false;
    final generation = _generation;
    try {
      if (orderId != null) {
        debugPrint(
          '[IncomingOrder] signal source=$source orderId=$orderId at=${DateTime.now().toUtc().toIso8601String()}',
        );
      }
      final list = await _dataSource.getPendingOrders(
        orderId: orderId,
        skipped: _dismissedOrderIds,
      );
      final stillAllowed =
          allowWhenOffline || source == 'fcm' || source == 'sse'
          ? _isActiveProvider
          : _canPollAutomatically;
      if (!mounted ||
          generation != _generation ||
          !stillAllowed ||
          _isActing) {
        return;
      }
      final offers = list
          .where((r) => !_dismissedOrderIds.contains(r['id']))
          .map(IncomingOrderEntity.fromJson)
          .where((o) => !o.isExpired);
      if (offers.any((o) => o.id == state?.id)) return;
      final next = offers.firstOrNull;
      if (next != null) {
        debugPrint(
          '[IncomingOrder] loaded source=$source orderId=${next.id} at=${DateTime.now().toUtc().toIso8601String()}',
        );
      }
      state = next;
    } catch (e) {
      debugPrint('⚠️ [ProviderIncomingOrders] Check error: $e');
    } finally {
      _loadingOrderId = null;
      _isPolling = false;
      if (_recheckQueued && mounted && !_isActing) {
        _recheckQueued = false;
        unawaited(checkPendingOrders());
      }
    }
  }

  /// Chấp nhận đơn hàng thật qua API
  Future<bool> acceptOrder(String orderId) async {
    if (_isActing) return false;
    _generation++;
    _isActing = true;
    try {
      await _dataSource.acceptOrder(orderId);
      if (mounted) {
        _ref.invalidate(providerUpcomingAppointmentsProvider);
        _ref.invalidate(providerOrdersListProvider);
        if (_ref.exists(providerWalletNotifierProvider)) {
          unawaited(
            _ref.read(providerWalletNotifierProvider.notifier).loadWalletData(),
          );
        }
      }
      _dismissedOrderIds.add(orderId);
      if (!mounted) return true;
      state = null;
      // Làm mới danh sách đơn
      return true;
    } catch (e) {
      debugPrint('❌ [ProviderIncomingOrders] Accept error: $e');
      rethrow;
    } finally {
      _isActing = false;
      if (mounted) unawaited(checkPendingOrders(queueIfBusy: true));
    }
  }

  /// Từ chối đơn hàng thật qua API
  Future<bool> rejectOrder(String orderId, {String? reason}) async {
    if (_isActing) return false;
    _generation++;
    _isActing = true;
    try {
      await _dataSource.rejectOrder(
        orderId,
        reason: reason ?? 'Không thể phục vụ trong khung giờ này.',
      );
      if (mounted) {
        _ref.invalidate(providerOrdersListProvider);
        if (_ref.exists(providerWalletNotifierProvider)) {
          unawaited(
            _ref.read(providerWalletNotifierProvider.notifier).loadWalletData(),
          );
        }
      }
      _dismissedOrderIds.add(orderId);
      if (!mounted) return true;
      state = null;
      return true;
    } catch (e) {
      debugPrint('❌ [ProviderIncomingOrders] Reject error: $e');
      return false;
    } finally {
      _isActing = false;
      if (mounted) unawaited(checkPendingOrders(queueIfBusy: true));
    }
  }

  /// Bỏ qua popup khi hết giờ hoặc đóng
  void dismissOrder(String orderId) {
    _dismissedOrderIds.add(orderId);
    if (state?.id == orderId) {
      state = null;
      unawaited(checkPendingOrders(queueIfBusy: true));
    }
  }
}
