import 'package:flutter/material.dart';

import 'package:mobile/core/theme/app_colors.dart';
import 'package:mobile/features/shared/orders/domain/order_service_item.dart';
import 'package:mobile/features/shared/orders/presentation/widgets/order_services_list.dart';

class IncomingOrderServiceInfo extends StatelessWidget {
  final String serviceName;
  final List<OrderServiceItem> serviceItems;
  final String serviceDescription;

  const IncomingOrderServiceInfo({
    super.key,
    required this.serviceName,
    this.serviceItems = const [],
    required this.serviceDescription,
  });

  @override
  Widget build(BuildContext context) {
    final resolved = resolveOrderServiceItems(
      items: serviceItems,
      fallbackServiceName: serviceName,
    );
    final isMulti = resolved.length > 1;

    if (!isMulti) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            resolved.isNotEmpty ? resolved.first.serviceName : serviceName,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: Color(0xFF0F172A),
              height: 1.3,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            serviceDescription,
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFF64748B),
              height: 1.4,
            ),
          ),
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Dịch vụ yêu cầu',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF475569),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.categoryIconBg,
                  borderRadius: BorderRadius.circular(100),
                ),
                child: Text(
                  '${resolved.length} dịch vụ',
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          OrderServicesList(
            items: resolved,
            fallbackServiceName: serviceName,
            showDuration: true,
            showPrice: true,
          ),
        ],
      ),
    );
  }
}
