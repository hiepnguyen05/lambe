import 'package:mobile/features/customer/orders/domain/entities/customer_order_entity.dart';
import 'package:mobile/features/shared/orders/domain/order_service_item.dart';

import '../widgets/shared_order_card.dart';

class SharedOrderHistoryEntry {
  final String id;
  final String status;
  final String searchText;
  final SharedOrderCardItem cardItem;

  const SharedOrderHistoryEntry({
    required this.id,
    required this.status,
    required this.searchText,
    required this.cardItem,
  });
}

abstract class SharedOrderHistoryMapper {
  static List<SharedOrderHistoryEntry> fromCustomerOrders(
    List<CustomerOrderEntity> orders, {
    required void Function(String path) onNavigate,
    required void Function(CustomerOrderEntity order) onOpenReview,
  }) {
    return orders.map((order) {
      final detailPath = '/appointments/${order.id}';
      final target = order.isActive ? '$detailPath/tracking' : detailPath;
      return SharedOrderHistoryEntry(
        id: order.id,
        status: order.status,
        searchText:
            '${order.serviceName} ${order.provider?.displayName ?? ''} ${order.id}'
                .toLowerCase(),
        cardItem: SharedOrderCardItem(
          id: order.id,
          serviceName: order.serviceName,
          serviceItems: order.serviceItems,
          serviceIconUrl: order.serviceIconUrl,
          status: order.status,
          cancellationStatus: order.cancellationRequest?.status,
          totalAmount: order.totalAmount,
          bookingType: order.bookingType,
          scheduledAt: order.scheduledAt,
          createdAt: order.createdAt,
          counterpartName: order.provider?.displayName,
          durationMinutes: order.durationMinutes,
          paymentMethod: order.paymentMethod,
          locationText: order.addressLine?.trim() ?? '',
          reviewRating: order.review?.rating,
          canReview: order.canReview,
          onTap: () => onNavigate(target),
          onOpenReview: () => onOpenReview(order),
        ),
      );
    }).toList(growable: false);
  }

  static List<SharedOrderHistoryEntry> fromProviderOrders(
    List<Map<String, dynamic>> orders, {
    required void Function(String path) onNavigate,
    void Function(Map<String, dynamic> order)? onOpenPendingOrder,
  }) {
    return orders.map((order) {
      final id = order['id']?.toString() ?? '';
      final status = order['status']?.toString() ?? '';
      final serviceName = order['serviceName']?.toString() ?? 'Dịch vụ làm đẹp';
      final customerName =
          (order['customer'] as Map?)?['fullName']?.toString() ?? '';
      final contactName = order['contactName']?.toString() ?? '';
      final addressLine = order['addressLine']?.toString();
      final addressLabel = order['addressLabel']?.toString();
      final locationText = addressLine?.isNotEmpty == true
          ? addressLine!
          : (addressLabel?.isNotEmpty == true
                ? 'Khu vực: $addressLabel'
                : 'Hiển thị địa chỉ sau khi nhận đơn');

      final serviceIconUrl =
          order['serviceIconUrl']?.toString() ??
          ((order['providerService'] as Map?)?['service'] as Map?)?['iconUrl']
              ?.toString() ??
          (((order['providerService'] as Map?)?['service'] as Map?)?['category']
                  as Map?)?['iconUrl']
              ?.toString();

      final scheduledStr = order['scheduledAt']?.toString();
      final scheduledAt = scheduledStr != null
          ? DateTime.tryParse(scheduledStr)?.toLocal()
          : null;
      final createdStr = order['createdAt']?.toString();
      final createdAt = createdStr != null
          ? DateTime.tryParse(createdStr)?.toLocal()
          : null;
      final counterpartName = contactName.isNotEmpty
          ? contactName
          : customerName;
      final durationMinutes = (order['durationMinutes'] as num?)?.toInt();
      final paymentMethod = order['paymentMethod']?.toString();
      final reviewMap = order['review'];
      final reviewRating = reviewMap is Map && reviewMap['rating'] is num
          ? (reviewMap['rating'] as num).toInt()
          : null;

      return SharedOrderHistoryEntry(
        id: id,
        status: status,
        searchText: '$serviceName $customerName $contactName $id'.toLowerCase(),
        cardItem: SharedOrderCardItem(
          id: id,
          serviceName: serviceName,
          serviceItems: parseOrderServiceItems(order['items']),
          serviceIconUrl: serviceIconUrl,
          status: status,
          cancellationStatus:
              (order['cancellationRequest'] as Map?)?['status']?.toString(),
          totalAmount: (order['totalAmount'] as num?)?.toInt() ?? 0,
          bookingType: order['bookingType']?.toString() ?? 'ASAP',
          scheduledAt: scheduledAt,
          createdAt: createdAt,
          counterpartName: counterpartName,
          durationMinutes: durationMinutes,
          paymentMethod: paymentMethod,
          locationText: locationText,
          reviewRating: reviewRating,
          canReview: false,
          onTap: () {
            if (status == 'PENDING_PROVIDER' && onOpenPendingOrder != null) {
              onOpenPendingOrder(order);
            } else {
              onNavigate('/provider/orders/$id');
            }
          },
        ),
      );
    }).toList(growable: false);
  }
}
