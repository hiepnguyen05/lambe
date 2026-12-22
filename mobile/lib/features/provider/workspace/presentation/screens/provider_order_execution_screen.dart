import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:mobile/core/routing/app_route_observer.dart';
import 'package:mobile/core/theme/app_colors.dart';
import 'package:mobile/core/widgets/feedback/app_dialog.dart';
import 'package:mobile/features/provider/location/di/provider_location_providers.dart';
import 'package:mobile/features/shared/guidance/presentation/guidance_trigger.dart';
import 'package:mobile/features/shared/order_add_ons/application/order_add_ons_controller.dart';
import 'package:mobile/features/shared/order_add_ons/domain/order_add_on.dart';
import 'package:mobile/features/shared/order_reschedule/domain/order_reschedule.dart';
import 'package:mobile/features/shared/order_reschedule/presentation/order_reschedule_card.dart';
import 'package:mobile/features/shared/order_safety/application/order_safety_controller.dart';
import 'package:mobile/features/shared/order_safety/domain/order_safety.dart';
import 'package:mobile/features/shared/order_safety/presentation/order_safety_button.dart';
import 'package:mobile/features/shared/order_safety/presentation/order_safety_history_button.dart';
import 'package:mobile/features/shared/order_safety/presentation/order_safety_screen.dart';
import 'package:mobile/features/shared/payment_dispute/application/payment_dispute_controller.dart';
import 'package:mobile/features/shared/payment_dispute/domain/payment_dispute_order.dart';
import 'package:mobile/features/shared/payment_dispute/presentation/payment_dispute_screen.dart';
import 'package:mobile/features/shared/payment_dispute/presentation/payment_dispute_summary.dart';
import 'package:mobile/features/shared/payment_dispute/presentation/payment_dispute_updates.dart';

import '../../application/provider_order_execution_notifier.dart';
import '../../application/provider_order_execution_state.dart';
import '../../di/provider_workspace_providers.dart';
import '../../domain/entities/incoming_order_entity.dart';
import '../../domain/entities/provider_order_entity.dart';
import '../controllers/provider_order_action_coordinator.dart';
import '../widgets/incoming_order/incoming_order_modal.dart';
import '../widgets/execution/provider_order_add_ons.dart';
import '../widgets/execution/provider_order_app_bar.dart';
import '../widgets/execution/provider_order_bottom_bar.dart';
import '../widgets/execution/provider_order_customer_card.dart';
import '../widgets/execution/provider_order_detail_view.dart';
import '../widgets/execution/provider_order_execution_cards.dart';
import '../widgets/execution/provider_order_service_timer_view.dart';
import '../widgets/execution/provider_order_settlement_card.dart';
import '../widgets/execution/provider_order_travel_view.dart';

class ProviderOrderExecutionScreen extends ConsumerStatefulWidget {
  final String orderId;

  const ProviderOrderExecutionScreen({super.key, required this.orderId});

  @override
  ConsumerState<ProviderOrderExecutionScreen> createState() =>
      _ProviderOrderExecutionScreenState();
}

class _ProviderOrderExecutionScreenState
    extends ConsumerState<ProviderOrderExecutionScreen>
    with WidgetsBindingObserver, RouteAware, RouteVisibility {
  final MapController _mapController = MapController();

  @override
  void onVisibilityChanged(bool visible) {
    final notifier = ref.read(
      providerOrderExecutionNotifierProvider(widget.orderId).notifier,
    );
    if (visible) {
      notifier.resumePolling();
    } else {
      notifier.pausePolling();
    }
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _onStartOrderPressed(bool hasBefore) async {
    if (!hasBefore) {
      await ProviderOrderActionCoordinator.pickAndUploadEvidence(
        context: context,
        ref: ref,
        orderId: widget.orderId,
        type: 'BEFORE_WORK',
      );
      return;
    }
    await ref
        .read(providerOrderExecutionNotifierProvider(widget.orderId).notifier)
        .startOrder();
  }

  Future<void> _onFinishServicePressed(
    bool hasAfterWork,
    ProviderOrderExecutionNotifier notifier,
  ) async {
    if (!hasAfterWork) {
      final uploaded =
          await ProviderOrderActionCoordinator.pickAndUploadEvidence(
            context: context,
            ref: ref,
            orderId: widget.orderId,
            type: 'AFTER_WORK',
          );
      if (!uploaded || !mounted) return;
    }
    notifier.setInProgressSubStep(2);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(providerOrderRefreshSignalProvider(widget.orderId), (
      _,
      __,
    ) {
      ref
          .read(providerOrderExecutionNotifierProvider(widget.orderId).notifier)
          .fetchDetail(silent: true, queueIfBusy: true);
    });

    ref.listen<ProviderOrderExecutionState>(
      providerOrderExecutionNotifierProvider(widget.orderId),
      (prev, next) {
        if (next.order != null &&
            next.errorMessage != null &&
            next.errorMessage != prev?.errorMessage) {
          final msg = next.errorMessage!;
          ref
              .read(
                providerOrderExecutionNotifierProvider(widget.orderId).notifier,
              )
              .clearError();
          if (mounted) AppDialog.error(context, message: msg);
        }
      },
    );

    final state = ref.watch(
      providerOrderExecutionNotifierProvider(widget.orderId),
    );
    final notifier = ref.read(
      providerOrderExecutionNotifierProvider(widget.orderId).notifier,
    );

    if (state.isLoading && state.order == null) {
      return Scaffold(
        backgroundColor: const Color(0xFFF8F9FF),
        appBar: AppBar(title: const Text('Tiến trình đơn dịch vụ')),
        body: const Center(
          child: CircularProgressIndicator(color: Color(0xFF0F766E)),
        ),
      );
    }

    if (state.errorMessage != null && state.order == null) {
      return Scaffold(
        backgroundColor: const Color(0xFFF8F9FF),
        appBar: AppBar(title: const Text('Tiến trình đơn dịch vụ')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  size: 48,
                  color: Color(0xFFDC2626),
                ),
                const SizedBox(height: 12),
                Text(state.errorMessage!, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () => notifier.fetchDetail(),
                  child: const Text('Thử lại'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final order = state.orderEntity;
    if (order == null) {
      return Scaffold(
        backgroundColor: const Color(0xFFF8F9FF),
        appBar: AppBar(title: const Text('Tiến trình đơn dịch vụ')),
        body: const Center(
          child: CircularProgressIndicator(color: Color(0xFF0F766E)),
        ),
      );
    }

    final status = order.status;
    if (status == 'PENDING_PROVIDER') {
      final incoming = IncomingOrderEntity.fromJson(order.raw);
      return Scaffold(
        backgroundColor: Colors.black.withValues(alpha: 0.45),
        body: SafeArea(
          child: IncomingOrderModal(
            order: incoming,
            popOnAccept: false,
            onAccept: () async {
              final ok = await notifier.acceptOrder();
              if (!ok) {
                throw StateError('Không thể nhận đơn hàng.');
              }
              if (mounted) {
                ref.invalidate(providerDashboardProvider);
                ref.invalidate(providerOrdersListProvider);
                if (ref.exists(providerIncomingOrdersProvider)) {
                  ref
                      .read(providerIncomingOrdersProvider.notifier)
                      .dismissOrder(order.id);
                }
              }
            },
            onReject: () async {
              final ok = await notifier.rejectOrder(
                reason: 'Không thể phục vụ trong khung giờ này.',
              );
              if (ok && context.mounted) {
                ref.invalidate(providerOrdersListProvider);
                if (ref.exists(providerIncomingOrdersProvider)) {
                  ref
                      .read(providerIncomingOrdersProvider.notifier)
                      .dismissOrder(order.id);
                }
                if (!context.canPop()) {
                  context.go('/provider/home');
                }
              }
              return ok;
            },
            onTimeout: () {
              if (mounted) {
                ref.invalidate(providerOrdersListProvider);
                if (ref.exists(providerIncomingOrdersProvider)) {
                  ref
                      .read(providerIncomingOrdersProvider.notifier)
                      .dismissOrder(order.id);
                }
                if (!context.canPop()) {
                  context.go('/provider/home');
                }
              }
            },
          ),
        ),
      );
    }

    final safetyScope = SafetyScope(widget.orderId, SafetyRole.provider);
    final safety = ref.watch(orderSafetyProvider(safetyScope));
    if (status == 'SAFETY_HOLD' || safety.blocksOrder) {
      return OrderSafetyScreen(
        scope: safetyScope,
        refreshOrder: () =>
            notifier.fetchDetail(silent: true, queueIfBusy: true),
      );
    }

    final paymentScope = PaymentDisputeScope(
      widget.orderId,
      PaymentDisputeRole.provider,
    );
    final payment = ref.watch(paymentDisputeProvider(paymentScope));
    Future<void> refreshPayment() async {
      await notifier.fetchDetail(silent: true, queueIfBusy: true);
      if (mounted) ref.invalidate(providerOrdersListProvider);
    }

    if (isPaymentDisputed(status) || payment.blocksActions) {
      return PaymentDisputeScreen(
        scope: paymentScope,
        snapshot: PaymentDisputeOrder.fromJson(order.raw),
        refreshOrder: refreshPayment,
        onServerOrder: notifier.applyServerOrder,
        error: state.errorMessage,
      );
    }

    final tourId = switch (status) {
      'ACCEPTED' =>
        order.isScheduled
            ? 'provider_order_scheduled'
            : 'provider_order_accepted',
      'ARRIVED' => 'provider_order_arrived',
      'IN_PROGRESS' =>
        state.inProgressSubStep == 2
            ? 'provider_order_settlement'
            : 'provider_order_work',
      'COMPLETED' => 'provider_order_complete',
      _ => 'provider_workflow',
    };

    return GuidanceTrigger(
      tourId: tourId,
      enabled:
          const [
            'ACCEPTED',
            'ARRIVED',
            'IN_PROGRESS',
            'COMPLETED',
          ].contains(status) &&
          !state.isActionLoading &&
          order.cancellationStatus == null,
      child: Scaffold(
        backgroundColor: const Color(0xFFF8F9FF),
        appBar: ProviderOrderAppBar(
          safetyAction: canRaiseSafety(status, role: safetyScope.role)
              ? OrderSafetyButton(scope: safetyScope)
              : (order.hasSafetyHoldHistory
                    ? OrderSafetyHistoryButton(
                        scope: safetyScope,
                        refreshOrder: () => notifier.fetchDetail(silent: true),
                      )
                    : null),
        ),
        body: GuidanceAnchor(
          id: 'provider_order_body',
          child: Column(
            children: [
              PaymentDisputeUpdates(
                scope: paymentScope,
                refreshOrder: refreshPayment,
              ),
              Expanded(
                child: RefreshIndicator(
                  color: AppColors.primaryContainer,
                  onRefresh: () => notifier.fetchDetail(silent: true),
                  child: _buildPhaseBody(order, state, notifier),
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar:
            (status == 'IN_PROGRESS' && state.inProgressSubStep == 2)
            ? null
            : _buildBottomBar(order, state, notifier),
      ),
    );
  }

  Widget _buildPhaseBody(
    ProviderOrderEntity order,
    ProviderOrderExecutionState state,
    ProviderOrderExecutionNotifier notifier,
  ) {
    final status = order.status;
    if (status == 'EN_ROUTE' || (status == 'ACCEPTED' && !order.isScheduled)) {
      return ProviderOrderTravelView(
        orderId: widget.orderId,
        order: order,
        mapController: _mapController,
        isActionLoading: state.isActionLoading,
        onRefreshOrder: () =>
            notifier.fetchDetail(silent: true, queueIfBusy: true),
        onCall: (phone) =>
            ProviderOrderActionCoordinator.callCustomer(context, phone),
        onNavigate: (dest) =>
            ProviderOrderActionCoordinator.openExternalNavigation(
              context,
              dest,
            ),
        onCancelOrder: () =>
            ProviderOrderActionCoordinator.showCancellationFlow(
              context: context,
              ref: ref,
              orderId: widget.orderId,
              order: order,
            ),
      );
    }

    if (status == 'ARRIVED' || status == 'IN_PROGRESS') {
      return _buildWorkExecutionView(order, state, notifier);
    }

    return ProviderOrderDetailView(
      order: order.raw,
      onCall: (phone) =>
          ProviderOrderActionCoordinator.callCustomer(context, phone),
      topBanners: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (status == 'COMPLETED' && order.hasPaymentDisputeOpened)
            PaymentDisputeSummary(
              order: PaymentDisputeOrder.fromJson(order.raw),
              role: PaymentDisputeRole.provider,
            ),
          _buildOrderBanners(
            order: order,
            isActionLoading: state.isActionLoading,
            notifier: notifier,
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBar(
    ProviderOrderEntity order,
    ProviderOrderExecutionState state,
    ProviderOrderExecutionNotifier notifier,
  ) {
    return GuidanceAnchor(
      id: 'provider_order_action',
      child: Consumer(
        builder: (context, ref, _) {
          int? straightLineMeters;
          var canMarkArrived = true;
          if (order.status == 'EN_ROUTE' && order.customerLatLng != null) {
            straightLineMeters = ref.watch(
              providerLocationCoordinatorProvider.select((coord) {
                final live = coord.tracking;
                final pos =
                    coord.currentPosition ??
                    (live?.hasFreshPosition == true ? live!.position : null);
                return order.distanceMetersFrom(pos);
              }),
            );
            canMarkArrived = ProviderOrderEntity.isWithinArrivalRange(
              straightLineMeters,
            );
          }
          return ProviderOrderBottomBar(
            status: order.status,
            bookingType: order.bookingType,
            departureAvailableAt: order.departureAvailableAt,
            scheduledAt: order.scheduledAt,
            hasBefore: order.hasBeforeWorkEvidence,
            hasAfter: order.hasAfterWorkEvidence,
            cancellationStatus: order.cancellationStatus,
            isActionLoading: state.isActionLoading,
            canMarkArrived: canMarkArrived,
            distanceMetersToCustomer: straightLineMeters,
            onReject: () => ProviderOrderActionCoordinator.showRejectOrder(
              context: context,
              ref: ref,
              orderId: widget.orderId,
            ),
            onAccept: () => notifier.acceptOrder(),
            onStartTravel: () => notifier.markEnRoute(),
            onCancelOrder: order.cancellationRequest == null
                ? () => ProviderOrderActionCoordinator.showCancellationFlow(
                    context: context,
                    ref: ref,
                    orderId: widget.orderId,
                    order: order,
                  )
                : null,
            onMarkArrived: () => ProviderOrderActionCoordinator.markArrived(
              context: context,
              ref: ref,
              orderId: widget.orderId,
            ),
            onStartOrder: () =>
                _onStartOrderPressed(order.hasBeforeWorkEvidence),
            onFinishService: () =>
                _onFinishServicePressed(order.hasAfterWorkEvidence, notifier),
          );
        },
      ),
    );
  }

  Widget _buildOrderBanners({
    required ProviderOrderEntity order,
    required bool isActionLoading,
    required ProviderOrderExecutionNotifier notifier,
  }) {
    final phone = order.contactPhone;
    final cancellationReq = order.cancellationRequest;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        OrderRescheduleCard(
          scope: RescheduleScope(widget.orderId, RescheduleRole.provider),
          snapshot: RescheduleOrder.fromJson(order.raw),
          onContact: phone != null && phone.isNotEmpty
              ? () =>
                    ProviderOrderActionCoordinator.callCustomer(context, phone)
              : null,
          onCancel: order.status == 'ACCEPTED' && cancellationReq == null
              ? () => ProviderOrderActionCoordinator.showAcceptedCancellation(
                  context: context,
                  ref: ref,
                  orderId: widget.orderId,
                )
              : null,
          mutationBlocked: isActionLoading,
          refreshOrder: () async {
            await notifier.fetchDetail(silent: true, queueIfBusy: true);
            if (mounted) ref.invalidate(providerOrdersListProvider);
          },
        ),
        if (cancellationReq != null && order.status != 'CANCELLED') ...[
          ProviderOrderCancellationBanner(
            cancellationReq: cancellationReq,
            status: order.status,
            cancellationStatus: order.cancellationStatus,
            mapCancellationReason: ProviderOrderEntity.mapCancellationReason,
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  Widget _buildWorkExecutionView(
    ProviderOrderEntity order,
    ProviderOrderExecutionState state,
    ProviderOrderExecutionNotifier notifier,
  ) {
    final extras = ref.watch(
      orderAddOnsProvider(AddOnScope(widget.orderId, AddOnRole.provider)),
    );

    if (order.isInProgress && state.inProgressSubStep == 2) {
      return ProviderOrderSettlementCard(
        order: order.raw,
        completionBlocked: extras.busy || notifier.addOnsBlockCompletion,
        cashReceivedChecked: state.cashReceivedChecked,
        onCashCheckChanged: notifier.setCashReceivedChecked,
        isActionLoading: state.isActionLoading,
        onBackToWork: () => notifier.setInProgressSubStep(0),
        onCaptureAfterMore: order.afterWorkCount < 5
            ? () => ProviderOrderActionCoordinator.pickAndUploadEvidence(
                context: context,
                ref: ref,
                orderId: widget.orderId,
                type: 'AFTER_WORK',
              )
            : null,
        onConfirmComplete: () async {
          final success = await notifier.completeOrder(cashReceived: true);
          if (success && mounted) {
            ref.invalidate(providerDashboardProvider);
            context.go('/provider/home');
          }
        },
        onReportUnpaid: () => ProviderOrderActionCoordinator.reportUnpaid(
          context: context,
          ref: ref,
          orderId: widget.orderId,
        ),
      );
    }

    return ProviderOrderServiceTimerView(
      order: order.raw,
      topBanner: _buildOrderBanners(
        order: order,
        isActionLoading: state.isActionLoading,
        notifier: notifier,
      ),
      addOnsSection: ProviderOrderAddOns(order: order.raw),
      customerSection: ProviderOrderCustomerCard(
        order: order.raw,
        onCall: (phone) =>
            ProviderOrderActionCoordinator.callCustomer(context, phone),
        onRecordContactAttempt: order.status == 'ARRIVED'
            ? () => notifier.recordContactAttempt()
            : null,
      ),
      isActionLoading: state.isActionLoading,
      onCaptureBefore: order.status == 'ARRIVED'
          ? () => ProviderOrderActionCoordinator.pickAndUploadEvidence(
              context: context,
              ref: ref,
              orderId: widget.orderId,
              type: 'BEFORE_WORK',
            )
          : null,
      onTogglePause: order.isInProgress
          ? () {
              if (order.isWorkPaused) {
                notifier.resumeWork();
              } else {
                notifier.pauseWork();
              }
            }
          : null,
    );
  }
}
