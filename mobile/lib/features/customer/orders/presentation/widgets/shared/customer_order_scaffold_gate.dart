import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mobile/core/theme/app_colors.dart';
import 'package:mobile/features/shared/order_reschedule/domain/order_reschedule.dart';
import 'package:mobile/features/shared/order_reschedule/presentation/order_reschedule_card.dart';
import 'package:mobile/features/shared/order_safety/application/order_safety_controller.dart';
import 'package:mobile/features/shared/order_safety/domain/order_safety.dart';
import 'package:mobile/features/shared/order_safety/presentation/order_safety_screen.dart';
import 'package:mobile/features/shared/payment_dispute/domain/payment_dispute_order.dart';
import 'package:mobile/features/shared/payment_dispute/presentation/payment_dispute_screen.dart';

import '../../../domain/entities/customer_order_entity.dart';
import '../../controllers/customer_order_action_coordinator.dart';
import '../../providers/customer_orders_providers.dart';
import '../cancellation/order_cancellation_decision_card.dart';
import '../cancellation/order_cancellation_status_banner.dart';
import '../detail/customer_order_add_ons.dart';

/// Khung cổng dùng chung cho màn Theo dõi & Chi tiết đơn hàng của khách:
/// xử lý loading, error, SAFETY_HOLD và PaymentDispute tại một nơi duy nhất.
class CustomerOrderScaffoldGate extends ConsumerWidget {
  final String orderId;
  final String fallbackTitle;
  final VoidCallback? onBack;
  final Widget Function(Widget child)? wrapFallback;
  final Widget Function(
    BuildContext context,
    CustomerOrderEntity order,
    CustomerOrderDetailState state,
    SafetyScope safetyScope,
    PaymentDisputeScope paymentScope,
    Future<void> Function() refreshPayment,
  )
  builder;

  const CustomerOrderScaffoldGate({
    super.key,
    required this.orderId,
    required this.fallbackTitle,
    required this.builder,
    this.onBack,
    this.wrapFallback,
  });

  Widget _maybeWrap(Widget child) =>
      wrapFallback != null ? wrapFallback!(child) : child;

  AppBar _fallbackAppBar() => AppBar(
    leading: onBack == null
        ? null
        : IconButton(
            icon: const Icon(
              Icons.arrow_back_rounded,
              color: AppColors.onBackground,
            ),
            onPressed: onBack,
          ),
    title: Text(
      fallbackTitle,
      style: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: AppColors.onBackground,
      ),
    ),
    backgroundColor: AppColors.surfaceContainerLowest,
    elevation: 0,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(customerOrderDetailNotifierProvider(orderId));
    final notifier = ref.read(
      customerOrderDetailNotifierProvider(orderId).notifier,
    );

    if (state.isLoading && state.order == null) {
      return _maybeWrap(
        Scaffold(
          backgroundColor: AppColors.surface,
          appBar: _fallbackAppBar(),
          body: const Center(
            child: CircularProgressIndicator(color: AppColors.primary),
          ),
        ),
      );
    }

    if (state.errorMessage != null && state.order == null) {
      return _maybeWrap(
        Scaffold(
          backgroundColor: AppColors.surface,
          appBar: _fallbackAppBar(),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    size: 48,
                    color: AppColors.error,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    state.errorMessage!,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textMuted,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () => notifier.fetchOrder(),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: AppColors.onPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text('Thử lại'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final order = state.order;
    if (order == null) {
      return _maybeWrap(
        Scaffold(
          backgroundColor: AppColors.surface,
          appBar: _fallbackAppBar(),
          body: const Center(
            child: CircularProgressIndicator(color: AppColors.primary),
          ),
        ),
      );
    }

    final safetyScope = SafetyScope(orderId, SafetyRole.customer);
    final safety = ref.watch(orderSafetyProvider(safetyScope));
    if (order.isSafetyHold || safety.blocksOrder) {
      return OrderSafetyScreen(
        scope: safetyScope,
        refreshOrder: () =>
            notifier.fetchOrder(silent: true, queueIfBusy: true),
      );
    }

    final paymentScope = PaymentDisputeScope(
      orderId,
      PaymentDisputeRole.customer,
    );
    Future<void> refreshPayment() async {
      await notifier.fetchOrder(silent: true, queueIfBusy: true);
      if (context.mounted) ref.invalidate(customerOrdersListProvider);
    }

    if (order.isPaymentDispute && order.paymentDispute != null) {
      return PaymentDisputeScreen(
        scope: paymentScope,
        snapshot: order.paymentDispute!,
        refreshOrder: refreshPayment,
        error: state.errorMessage,
      );
    }

    return builder(
      context,
      order,
      state,
      safetyScope,
      paymentScope,
      refreshPayment,
    );
  }
}

/// Khối banner nghiệp vụ dùng chung (Hủy đơn, Đổi lịch, Phát sinh) cho cả Tracking & Detail.
class CustomerOrderInteractiveBanners extends ConsumerWidget {
  final CustomerOrderEntity order;
  final bool mutationBlocked;
  final bool cancellationFirst;

  const CustomerOrderInteractiveBanners({
    super.key,
    required this.order,
    required this.mutationBlocked,
    this.cancellationFirst = true,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(
      customerOrderDetailNotifierProvider(order.id).notifier,
    );

    final cancellationWidgets = <Widget>[
      if (order.cancellationRequest?.status == 'PENDING_CUSTOMER' ||
          order.cancellationRequest?.status == 'SUPPORT_REVIEW')
        OrderCancellationDecisionCard(
          request: order.cancellationRequest!,
          onDecide: ({required approve, note}) async {
            final success = await notifier.decideCancellation(
              approve: approve,
              note: note,
            );
            if (success) ref.invalidate(customerOrdersListProvider);
            return success;
          },
        ),
      if (order.cancellationRequest?.status == 'DENIED')
        OrderCancellationStatusBanner(
          status: order.cancellationRequest!.status,
        ),
    ];

    final scheduleAndAddOnWidgets = <Widget>[
      OrderRescheduleCard(
        scope: RescheduleScope(order.id, RescheduleRole.customer),
        snapshot: order.rescheduleSnapshot,
        onContact: order.provider?.phone?.isNotEmpty == true
            ? () => CustomerOrderActionCoordinator.makeCall(
                context,
                order.provider!.phone!,
              )
            : null,
        onCancel: order.canCancel
            ? () => CustomerOrderActionCoordinator.openCancellationSheet(
                context: context,
                ref: ref,
                orderId: order.id,
              )
            : null,
        mutationBlocked: mutationBlocked,
        refreshOrder: () async {
          await notifier.fetchOrder(silent: true, queueIfBusy: true);
          if (context.mounted) ref.invalidate(customerOrdersListProvider);
        },
      ),
      CustomerOrderAddOns(order: order, mutationBlocked: mutationBlocked),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: cancellationFirst
          ? [...cancellationWidgets, ...scheduleAndAddOnWidgets]
          : [...scheduleAndAddOnWidgets, ...cancellationWidgets],
    );
  }
}
