import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/core/location/user_location_provider.dart';

import '../../domain/entities/incoming_order_entity.dart';
import '../widgets/incoming_order/incoming_order_modal.dart';
import '../../di/provider_workspace_providers.dart';

class ProviderMainScreen extends ConsumerStatefulWidget {
  final StatefulNavigationShell navigationShell;

  const ProviderMainScreen({super.key, required this.navigationShell});

  @override
  ConsumerState<ProviderMainScreen> createState() => _ProviderMainScreenState();
}

class _ProviderMainScreenState extends ConsumerState<ProviderMainScreen> {
  DialogRoute<bool>? _dialog;
  String? _visibleId;
  bool _submitting = false;

  void _syncDialog() {
    if (!mounted) return;
    final next = ref.read(providerIncomingOrdersProvider);
    final dialog = _dialog;
    if (dialog != null) {
      if (!_submitting && next?.id != _visibleId && dialog.isActive) {
        dialog.navigator?.removeRoute(dialog);
      }
      return;
    }
    // Cho phép hiện popup đè lên cả màn hình đang thực hiện dịch vụ (/provider/orders/:id),
    // chat, thông báo... miễn là nhánh ProviderMainScreen vẫn đang hoạt động.
    if (next == null || ModalRoute.of(context)?.isActive != true) return;
    final currentPath = GoRouter.of(
      context,
    ).routerDelegate.currentConfiguration.uri.path;
    if (currentPath == '/provider/orders/${next.id}') return;
    final notifier = ref.read(providerIncomingOrdersProvider.notifier);
    if (next.isExpired) {
      notifier.dismissOrder(next.id);
      return;
    }
    unawaited(_showOrder(next));
  }

  Future<void> _showOrder(IncomingOrderEntity order) async {
    final notifier = ref.read(providerIncomingOrdersProvider.notifier);
    final wasOnProviderMain = ModalRoute.of(context)?.isCurrent == true;
    final route = DialogRoute<bool>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (_) => IncomingOrderModal(
        order: order,
        onAccept: () async {
          _submitting = true;
          try {
            await notifier.acceptOrder(order.id);
            if (mounted) ref.invalidate(providerDashboardProvider);
          } finally {
            _submitting = false;
          }
        },
        onReject: () async {
          _submitting = true;
          try {
            return await notifier.rejectOrder(order.id);
          } finally {
            _submitting = false;
          }
        },
        onTimeout: () => notifier.dismissOrder(order.id),
      ),
    );
    _dialog = route;
    _visibleId = order.id;
    final result = await Navigator.of(context, rootNavigator: true).push(route);
    if (!mounted) return;
    _dialog = null;
    _visibleId = null;
    if (result == true) {
      if (wasOnProviderMain) {
        context.push('/provider/orders/${order.id}');
      } else {
        // Đang ở màn hình làm việc của đơn khác -> giữ nguyên màn hình hiện tại và báo đã nhận thành công.
        final messenger = ScaffoldMessenger.maybeOf(context);
        messenger?.hideCurrentSnackBar();
        messenger?.showSnackBar(
          SnackBar(
            content: const Text(
              'Đã nhận đơn đặt lịch mới! Bạn có thể xem trong mục Đơn đặt lịch.',
            ),
            behavior: SnackBarBehavior.floating,
            action: SnackBarAction(
              label: 'Xem đơn',
              onPressed: () {
                if (mounted) context.push('/provider/orders/${order.id}');
              },
            ),
          ),
        );
      }
    } else if (ref.read(providerIncomingOrdersProvider)?.id == order.id) {
      notifier.dismissOrder(order.id);
    }
    _scheduleDialog();
  }

  void _scheduleDialog() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncDialog());
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    final route = _dialog;
    if (route != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (route.isActive) route.navigator?.removeRoute(route);
      });
    }
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(userLocationProvider.notifier).stopPositionStream();
      }
    });
  }

  void _onTap(int index) {
    widget.navigationShell.goBranch(
      index,
      initialLocation: index == widget.navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(providerIncomingOrdersProvider, (_, _) => _scheduleDialog());
    if (ModalRoute.of(context)?.isActive == true &&
        ref.read(providerIncomingOrdersProvider) != null) {
      _scheduleDialog();
    }
    ref.watch(resumeProviderTrackingProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      body: widget.navigationShell,
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: colorScheme.surface.withAlpha(
            240,
          ), // withOpacity -> withAlpha(240)
          border: Border(
            top: BorderSide(
              color: colorScheme.surfaceContainerHighest.withAlpha(150),
              width: 1,
            ),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(12),
              blurRadius: 24,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          child: SizedBox(
            height: 64,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildNavItem(
                  context: context,
                  index: 0,
                  icon: Icons.home_outlined,
                  activeIcon: Icons.home,
                  label: 'Trang chủ',
                ),
                _buildNavItem(
                  context: context,
                  index: 1,
                  icon: Icons.calendar_month_outlined,
                  activeIcon: Icons.calendar_month,
                  label: 'Đơn đặt',
                ),
                _buildNavItem(
                  context: context,
                  index: 2,
                  icon: Icons.account_balance_wallet_outlined,
                  activeIcon: Icons.account_balance_wallet,
                  label: 'Thu nhập',
                ),
                _buildNavItem(
                  context: context,
                  index: 3,
                  icon: Icons.person_outline,
                  activeIcon: Icons.person,
                  label: 'Tài khoản',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem({
    required BuildContext context,
    required int index,
    required IconData icon,
    required IconData activeIcon,
    required String label,
  }) {
    final isActive = widget.navigationShell.currentIndex == index;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final color = isActive ? colorScheme.primary : colorScheme.onSurfaceVariant;
    final fontWeight = isActive ? FontWeight.bold : FontWeight.normal;

    return Expanded(
      child: InkWell(
        onTap: () => _onTap(index),
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(isActive ? activeIcon : icon, color: color, size: 22),
            const SizedBox(height: 2),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 10.5,
                fontWeight: fontWeight,
                color: color,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
