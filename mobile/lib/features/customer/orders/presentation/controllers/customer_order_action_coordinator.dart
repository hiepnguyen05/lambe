import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:mobile/core/utils/phone_launcher.dart';
import 'package:mobile/core/widgets/feedback/app_dialog.dart';
import 'package:mobile/features/customer/booking/data/booking_rematch_service.dart';
import 'package:mobile/features/customer/booking/presentation/providers/booking_candidates_provider.dart';
import 'package:mobile/features/customer/booking/presentation/providers/booking_draft_provider.dart';

import '../../domain/entities/customer_order_entity.dart';
import '../providers/customer_orders_providers.dart';
import '../widgets/cancellation/order_cancellation_bottom_sheet.dart';
import '../widgets/review/order_review_bottom_sheet.dart';

abstract class CustomerOrderActionCoordinator {
  static Future<void> makeCall(BuildContext context, String phone) {
    return PhoneLauncher.call(
      context,
      phone,
      failureMessage: 'Không thể gọi đến $phone',
    );
  }

  static void openCancellationSheet({
    required BuildContext context,
    required WidgetRef ref,
    required String orderId,
  }) {
    OrderCancellationBottomSheet.show(
      context,
      onConfirm: (reason) async {
        final success = await ref
            .read(customerOrderDetailNotifierProvider(orderId).notifier)
            .cancelOrder(reason);
        if (context.mounted && success) {
          AppDialog.success(
            context,
            message: 'Đã hủy đơn đặt lịch thành công.',
          );
          ref.invalidate(customerOrdersListProvider);
        }
        return success;
      },
    );
  }

  static Future<void> openReviewSheet({
    required BuildContext context,
    required WidgetRef ref,
    required CustomerOrderEntity order,
  }) async {
    String? latestError;
    final saved = await OrderReviewBottomSheet.show(
      context,
      providerName: order.provider?.displayName ?? 'Chuyên viên',
      serviceName: order.serviceName,
      getErrorMessage: () => latestError,
      onConfirm: (rating, comment) async {
        latestError = null;
        final provider = customerOrderDetailNotifierProvider(order.id);
        final sub = ref.listenManual(provider, (_, _) {});
        try {
          final success = await ref
              .read(provider.notifier)
              .submitReview(rating: rating, comment: comment);
          if (!success) {
            latestError = sub.read().errorMessage;
          }
          return success;
        } finally {
          sub.close();
        }
      },
    );
    if (saved == true && context.mounted) {
      ref.invalidate(customerOrdersListProvider);
      await AppDialog.success(
        context,
        message: 'Cảm ơn bạn đã gửi đánh giá dịch vụ!',
      );
    }
  }

  static Future<void> startRematch({
    required BuildContext context,
    required WidgetRef ref,
    required String orderId,
  }) async {
    try {
      final source = await ref.read(bookingRematchServiceProvider).load(orderId);
      if (!context.mounted) return;
      ref
          .read(bookingDraftProvider.notifier)
          .initializeRematch(
            sourceOrderId: orderId,
            service: source.service,
            orderDraft: source.orderDraft,
          );
      ref.invalidate(bookingCandidatesProvider);
      context.push('/booking/providers');
    } catch (error) {
      if (!context.mounted) return;
      await ref
          .read(customerOrderDetailNotifierProvider(orderId).notifier)
          .fetchOrder(silent: true);
      if (context.mounted) {
        await AppDialog.error(
          context,
          message: '$error'.replaceFirst('Exception: ', ''),
        );
      }
    }
  }
}
