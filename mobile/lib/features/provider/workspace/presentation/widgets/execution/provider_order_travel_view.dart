import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import 'package:mobile/core/theme/app_colors.dart';
import 'package:mobile/core/widgets/map/app_mini_map.dart';
import 'package:mobile/features/provider/location/di/provider_location_providers.dart';
import 'package:mobile/features/shared/order_reschedule/domain/order_reschedule.dart';
import 'package:mobile/features/shared/order_reschedule/presentation/order_reschedule_card.dart';

import '../../../domain/entities/provider_order_entity.dart';
import 'provider_order_customer_card.dart';
import 'provider_order_destination_card.dart';
import 'provider_order_execution_cards.dart';

class ProviderOrderTravelView extends ConsumerWidget {
  final String orderId;
  final ProviderOrderEntity order;
  final MapController mapController;
  final bool isActionLoading;
  final Future<void> Function() onRefreshOrder;
  final ValueChanged<String> onCall;
  final ValueChanged<LatLng> onNavigate;
  final VoidCallback? onCancelOrder;

  const ProviderOrderTravelView({
    super.key,
    required this.orderId,
    required this.order,
    required this.mapController,
    required this.isActionLoading,
    required this.onRefreshOrder,
    required this.onCall,
    required this.onNavigate,
    this.onCancelOrder,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final customerLatLng = order.customerLatLng;
    final cancellationReq = order.cancellationRequest;
    final phone = order.contactPhone;

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        if (customerLatLng != null)
          Consumer(
            builder: (context, ref, _) {
              final tracking = ref.watch(
                providerLocationCoordinatorProvider.select((c) {
                  final live = c.tracking;
                  final fresh =
                      c.orderId == orderId && live?.hasFreshPosition == true;
                  final localAt = c.currentPositionCapturedAt;
                  final localFresh =
                      localAt != null &&
                      DateTime.now().difference(localAt) <
                          const Duration(seconds: 20);
                  final useLocal = localFresh && c.currentPosition != null;
                  return (
                    providerPos: useLocal
                        ? c.currentPosition
                        : (fresh ? live!.position : null),
                    capturedAt: useLocal
                        ? localAt
                        : (fresh ? live!.capturedAt : null),
                    routePoints: fresh ? live!.routePoints : const <LatLng>[],
                    isGeoapifyRoute: fresh && live!.isGeoapifyRoute,
                    durationSeconds: fresh ? live!.durationSeconds : null,
                    distanceMeters: fresh ? live!.distanceMeters : null,
                  );
                }),
              );
              return SizedBox(
                width: double.infinity,
                height: 300,
                child: AppMiniMap(
                  key: ValueKey('provider-tracking-$orderId'),
                  mapController: mapController,
                  mode: AppMiniMapMode.providerNavigation,
                  initialCenter: customerLatLng,
                  destination: customerLatLng,
                  currentPosition: tracking.providerPos,
                  positionCapturedAt: tracking.capturedAt,
                  routePoints: tracking.routePoints,
                  isGeoapifyRoute: tracking.isGeoapifyRoute,
                  durationSeconds: tracking.durationSeconds,
                  distanceMeters: tracking.distanceMeters,
                  destinationLabel: order.destinationLabel,
                  onNavigate: () => onNavigate(customerLatLng),
                ),
              );
            },
          )
        else
          const _MissingDestinationNotice(),
        Transform.translate(
          offset: const Offset(0, -24),
          child: Container(
            decoration: const BoxDecoration(
              color: Color(0xFFF8F9FF),
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              boxShadow: [
                BoxShadow(
                  color: Color(0x14000000),
                  blurRadius: 16,
                  offset: Offset(0, -4),
                ),
              ],
            ),
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 80),
            child: Column(
              children: [
                if (cancellationReq != null && order.status != 'CANCELLED') ...[
                  ProviderOrderCancellationBanner(
                    cancellationReq: cancellationReq,
                    status: order.status,
                    cancellationStatus: order.cancellationStatus,
                    mapCancellationReason:
                        ProviderOrderEntity.mapCancellationReason,
                  ),
                  const SizedBox(height: 12),
                ],
                if (order.isScheduled)
                  OrderRescheduleCard(
                    scope: RescheduleScope(orderId, RescheduleRole.provider),
                    snapshot: RescheduleOrder.fromJson(order.raw),
                    mutationBlocked: isActionLoading,
                    refreshOrder: onRefreshOrder,
                    onContact: phone != null && phone.isNotEmpty
                        ? () => onCall(phone)
                        : null,
                    onCancel: cancellationReq == null ? onCancelOrder : null,
                  ),
                ProviderOrderCustomerCard(order: order.raw, onCall: onCall),
                const SizedBox(height: 12),
                ProviderOrderDestinationCard(
                  order: order.raw,
                  onNavigate: customerLatLng != null
                      ? () => onNavigate(customerLatLng)
                      : null,
                ),
                const SizedBox(height: 64),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _MissingDestinationNotice extends StatelessWidget {
  const _MissingDestinationNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 180,
      color: const Color(0xFFF1F5F4),
      padding: const EdgeInsets.all(24),
      alignment: Alignment.center,
      child: const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.location_off_outlined,
            size: 30,
            color: AppColors.onSurfaceVariant,
          ),
          SizedBox(height: 8),
          Text(
            'Đơn chưa có tọa độ điểm đến',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.onSurface,
            ),
          ),
          SizedBox(height: 4),
          Text(
            'Hãy liên hệ khách để xác nhận địa chỉ trước khi di chuyển.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: AppColors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
