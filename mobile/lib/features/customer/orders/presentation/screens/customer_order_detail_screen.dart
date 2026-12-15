import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:mobile/core/routing/app_route_observer.dart';
import 'package:mobile/core/utils/currency_utils.dart';
import 'package:mobile/core/widgets/common/order_countdown.dart';
import 'package:mobile/features/shared/guidance/presentation/guidance_trigger.dart';
import 'package:mobile/features/shared/order_safety/domain/order_safety.dart';
import 'package:mobile/features/shared/order_safety/presentation/order_safety_button.dart';
import 'package:mobile/features/shared/order_safety/presentation/order_safety_history_button.dart';
import 'package:mobile/features/shared/payment_dispute/domain/payment_dispute_order.dart';
import 'package:mobile/features/shared/payment_dispute/presentation/payment_dispute_summary.dart';
import 'package:mobile/features/shared/payment_dispute/presentation/payment_dispute_updates.dart';

import '../../domain/entities/customer_order_entity.dart';
import '../controllers/customer_order_action_coordinator.dart';
import '../providers/customer_orders_providers.dart';
import '../widgets/detail/customer_order_evidence_card.dart';
import '../widgets/detail/customer_order_info_cards.dart';
import '../widgets/detail/customer_order_provider_card.dart';
import '../widgets/detail/order_status_timeline.dart';
import '../widgets/shared/customer_order_scaffold_gate.dart';

class CustomerOrderDetailScreen extends ConsumerStatefulWidget {
  final String orderId;

  const CustomerOrderDetailScreen({super.key, required this.orderId});

  @override
  ConsumerState<CustomerOrderDetailScreen> createState() =>
      _CustomerOrderDetailScreenState();
}

class _CustomerOrderDetailScreenState
    extends ConsumerState<CustomerOrderDetailScreen>
    with WidgetsBindingObserver, RouteAware, RouteVisibility {
  bool _startingRematch = false;

  Future<void> _chooseAnotherProvider() async {
    if (_startingRematch) return;
    setState(() => _startingRematch = true);
    try {
      await CustomerOrderActionCoordinator.startRematch(
        context: context,
        ref: ref,
        orderId: widget.orderId,
      );
    } finally {
      if (mounted) setState(() => _startingRematch = false);
    }
  }

  @override
  void onVisibilityChanged(bool visible) {
    final notifier = ref.read(
      customerOrderDetailNotifierProvider(widget.orderId).notifier,
    );
    if (visible) {
      notifier.resumePolling(this);
    } else {
      notifier.pausePolling(this);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(customerOrderDetailNotifierProvider(widget.orderId), (
      previous,
      next,
    ) {
      if (previous?.order?.status != next.order?.status && next.order != null) {
        ref.invalidate(customerOrdersListProvider);
      }
    });

    final currencyFormatter = CurrencyUtils.vndCurrency;

    return CustomerOrderScaffoldGate(
      orderId: widget.orderId,
      fallbackTitle: 'Chi tiết đơn hàng',
      builder:
          (context, order, state, safetyScope, paymentScope, refreshPayment) {
            return GuidanceTrigger(
              tourId: order.isCompleted
                  ? 'customer_review'
                  : 'customer_tracking',
              enabled:
                  !order.isPending &&
                  !state.isCancelling &&
                  (order.isActive || order.isCompleted),
              child: Scaffold(
                backgroundColor: const Color(0xFFF8F9FF),
                appBar: AppBar(
                  title: const Text(
                    'Chi tiết đơn hàng',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF0B1C30),
                    ),
                  ),
                  centerTitle: true,
                  backgroundColor: Colors.white,
                  surfaceTintColor: Colors.transparent,
                  elevation: 0,
                  leading: IconButton(
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 20,
                      color: Color(0xFF0B1C30),
                    ),
                    onPressed: () {
                      if (GoRouter.of(context).canPop()) {
                        context.pop();
                      } else {
                        context.go('/appointments');
                      }
                    },
                  ),
                  actions: [
                    if (order.statusHistory.any(
                      (entry) => entry.toStatus == 'SAFETY_HOLD',
                    ))
                      OrderSafetyHistoryButton(
                        scope: safetyScope,
                        refreshOrder: () => ref
                            .read(
                              customerOrderDetailNotifierProvider(
                                widget.orderId,
                              ).notifier,
                            )
                            .fetchOrder(silent: true),
                      ),
                    if (canRaiseSafety(order.status, role: safetyScope.role))
                      OrderSafetyButton(scope: safetyScope),
                  ],
                ),
                body: GuidanceAnchor(
                  id: 'customer_order',
                  child: RefreshIndicator(
                    color: const Color(0xFF0F766E),
                    onRefresh: () => ref
                        .read(
                          customerOrderDetailNotifierProvider(widget.orderId)
                              .notifier,
                        )
                        .fetchOrder(),
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                      children: [
                        PaymentDisputeUpdates(
                          scope: paymentScope,
                          refreshOrder: refreshPayment,
                        ),
                        if (order.paymentDispute?.hasHistory == true)
                          PaymentDisputeSummary(
                            order: order.paymentDispute!,
                            role: PaymentDisputeRole.customer,
                          ),
                        CustomerOrderInteractiveBanners(
                          order: order,
                          mutationBlocked: state.isCancelling,
                          cancellationFirst: false,
                        ),
                        // Banner theo dõi trực tiếp trên bản đồ khi đơn đang active
                        if (order.isActive) _buildLiveTrackingBanner(order),

                        // Banner đếm ngược phản hồi khi PENDING_PROVIDER
                        if (order.isPending &&
                            order.providerResponseDeadlineAt != null)
                          _buildPendingCountdownBanner(order),

                        // 1. Khối gộp Thông tin đơn hàng (Trạng thái, Mã đơn, Dịch vụ, Thời gian, Địa chỉ)
                        OrderSummaryCard(order: order),
                        const SizedBox(height: 10),

                        // 2. Chuyên viên phục vụ
                        CustomerOrderProviderCard(
                          order: order,
                          onCall: (phone) =>
                              CustomerOrderActionCoordinator.makeCall(
                                context,
                                phone,
                              ),
                          showRating: false,
                        ),
                        const SizedBox(height: 10),

                        // 3. Hình ảnh thực hiện (chỉ tải khi nhấn Xem)
                        CustomerOrderEvidenceCard(order: order),

                        // 4. Chi tiết thanh toán
                        CustomerOrderPricingCard(
                          order: order,
                          currencyFormatter: currencyFormatter,
                        ),
                        const SizedBox(height: 10),

                        // 5. Đánh giá đã hoàn tất (nếu có)
                        if (order.review != null) ...[
                          CustomerOrderReviewSummaryCard(review: order.review!),
                          const SizedBox(height: 10),
                        ],

                        // 6. Timeline trạng thái
                        OrderStatusTimeline(
                          history: order.statusHistory,
                          currentStatus: order.status,
                        ),
                        const SizedBox(height: 80),
                      ],
                    ),
                  ),
                ),
                bottomNavigationBar: _buildBottomBar(order),
              ),
            );
          },
    );
  }

  Widget _buildLiveTrackingBanner(CustomerOrderEntity order) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0F766E), Color(0xFF115E59)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x330F766E),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.near_me_rounded,
              color: Colors.white,
              size: 24,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tiến trình đang diễn ra',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Xem vị trí thợ & tiến trình trực tiếp',
                  style: TextStyle(fontSize: 12, color: Color(0xFFCCFBF1)),
                ),
              ],
            ),
          ),
          ElevatedButton(
            onPressed: () {
              context.push('/appointments/${order.id}/tracking');
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xFF0F766E),
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Theo dõi',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPendingCountdownBanner(CustomerOrderEntity order) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: const Color(0xFFFEF3C7),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.timer_outlined,
              color: Color(0xFFD97706),
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Đang chờ chuyên viên xác nhận',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF92400E),
                  ),
                ),
                const SizedBox(height: 2),
                OrderCountdown(
                  deadline: order.providerResponseDeadlineAt!,
                  onExpired: () => ref
                      .read(
                        customerOrderDetailNotifierProvider(widget.orderId)
                            .notifier,
                      )
                      .fetchOrder(silent: true),
                  builder: (_, remaining) => Text(
                    'Hết hạn sau: ${remaining.inMinutes.toString().padLeft(2, '0')}:${(remaining.inSeconds % 60).toString().padLeft(2, '0')} (Tự động cập nhật)',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFB45309),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget? _buildBottomBar(CustomerOrderEntity order) {
    if (order.isRejected || order.isExpired) {
      return SafeArea(
        minimum: const EdgeInsets.all(16),
        child: FilledButton.icon(
          onPressed: _startingRematch ? null : _chooseAnotherProvider,
          icon: _startingRematch
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.person_search_outlined),
          label: Text(
            _startingRematch
                ? 'Đang tìm chuyên viên...'
                : 'Chọn chuyên viên khác',
          ),
        ),
      );
    }
    // Nút duyệt/từ chối hủy đơn đã nằm trong OrderCancellationDecisionCard ở phần thân
    // (có khóa chống bấm đúp); không lặp lại ở bottom bar.
    if (order.canCancel) {
      return Container(
        padding: EdgeInsets.fromLTRB(
          16,
          10,
          16,
          MediaQuery.paddingOf(context).bottom + 10,
        ),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
        ),
        child: SizedBox(
          width: double.infinity,
          height: 46,
          child: OutlinedButton.icon(
            onPressed: () =>
                CustomerOrderActionCoordinator.openCancellationSheet(
                  context: context,
                  ref: ref,
                  orderId: widget.orderId,
                ),
            icon: const Icon(Icons.cancel_outlined, size: 18),
            label: const Text(
              'Hủy đơn đặt lịch',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFDC2626),
              side: const BorderSide(color: Color(0xFFFECACA)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
      );
    }

    if (order.isCompleted && order.review == null) {
      return Container(
        padding: EdgeInsets.fromLTRB(
          16,
          10,
          16,
          MediaQuery.paddingOf(context).bottom + 10,
        ),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
        ),
        child: SizedBox(
          width: double.infinity,
          height: 46,
          child: ElevatedButton.icon(
            onPressed: () => CustomerOrderActionCoordinator.openReviewSheet(
              context: context,
              ref: ref,
              order: order,
            ),
            icon: const Icon(Icons.star_rounded, size: 18),
            label: const Text(
              'Đánh giá chất lượng dịch vụ',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0F766E),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
      );
    }

    return null;
  }
}
