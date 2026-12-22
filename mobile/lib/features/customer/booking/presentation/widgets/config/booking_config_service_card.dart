import 'package:flutter/material.dart';

import 'package:mobile/core/theme/app_colors.dart';
import 'package:mobile/core/utils/currency_utils.dart';
import 'package:mobile/core/widgets/common/lambe_icon_widget.dart';
import 'package:mobile/features/customer/catalog/domain/entities/service_item_entity.dart';

class BookingConfigServiceCard extends StatelessWidget {
  final List<ServiceItemEntity> services;
  final Map<String, int> priceOverrides;
  final Map<String, int> durationOverrides;
  final ValueChanged<String>? onRemoveService;

  const BookingConfigServiceCard({
    super.key,
    required this.services,
    this.priceOverrides = const {},
    this.durationOverrides = const {},
    this.onRemoveService,
  });

  int _priceOf(ServiceItemEntity item) =>
      priceOverrides[item.id] ?? item.minPriceAmount;

  int _durationOf(ServiceItemEntity item) =>
      durationOverrides[item.id] ??
      (item.defaultDurationMinutes > 0 ? item.defaultDurationMinutes : 45);

  @override
  Widget build(BuildContext context) {
    if (services.isEmpty) return const SizedBox.shrink();
    final categories = services.map((s) => s.category.name).toSet();
    final categoryLabel = categories.length > 1
        ? 'Nhiều danh mục'
        : services.first.category.name;
    final totalDuration = services.fold<int>(
      0,
      (sum, item) => sum + _durationOf(item),
    );
    final totalPrice = services.fold<int>(
      0,
      (sum, item) => sum + _priceOf(item),
    );
    final isExactPrice = priceOverrides.isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Category badge + count + total duration
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6F5),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  categoryLabel,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F766E),
                  ),
                ),
              ),
              if (services.length > 1) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primaryContainer.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(100),
                  ),
                  child: Text(
                    '${services.length} dịch vụ',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
              const Spacer(),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.schedule_rounded,
                    size: 13.5,
                    color: Color(0xFF64748B),
                  ),
                  const SizedBox(width: 3),
                  Text(
                    '~$totalDuration phút',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF64748B),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Danh sách từng dịch vụ đã chọn
          for (var i = 0; i < services.length; i++) ...[
            if (i > 0)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Divider(height: 1, color: Color(0xFFF1F5F9)),
              ),
            _SelectedServiceRow(
              service: services[i],
              priceAmount: _priceOf(services[i]),
              durationMinutes: _durationOf(services[i]),
              isExactPrice: isExactPrice,
              canRemove: services.length > 1 && onRemoveService != null,
              onRemove: onRemoveService == null
                  ? null
                  : () => onRemoveService!(services[i].id),
            ),
          ],

          // Tổng dự kiến khi chọn từ 2 dịch vụ trở lên
          if (services.length > 1) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Divider(height: 1, color: Color(0xFFE2E8F0)),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  isExactPrice ? 'Tổng giá dịch vụ' : 'Tổng tạm tính',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF64748B),
                  ),
                ),
                Text(
                  '${isExactPrice ? '' : 'từ '}${CurrencyUtils.vndDecimal.format(totalPrice)}đ',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F766E),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _SelectedServiceRow extends StatelessWidget {
  final ServiceItemEntity service;
  final int priceAmount;
  final int durationMinutes;
  final bool isExactPrice;
  final bool canRemove;
  final VoidCallback? onRemove;

  const _SelectedServiceRow({
    required this.service,
    required this.priceAmount,
    required this.durationMinutes,
    required this.isExactPrice,
    required this.canRemove,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 42,
          height: 42,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: const Color(0xFFF0FDFA),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: const Color(0xFFCCFBF1)),
          ),
          child: Center(
            child: LambeIconWidget(
              iconStr: service.iconUrl?.isNotEmpty == true
                  ? service.iconUrl
                  : service.category.code,
              size: 20,
              imageSize: 42,
              imageFit: BoxFit.cover,
              color: const Color(0xFF0F766E),
              fallbackIcon: Icons.auto_awesome_rounded,
            ),
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                service.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0B1C30),
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '~$durationMinutes phút • ${isExactPrice ? '' : 'từ '}${CurrencyUtils.vndDecimal.format(priceAmount)}đ',
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF64748B),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        if (canRemove) ...[
          const SizedBox(width: 4),
          IconButton(
            onPressed: onRemove,
            icon: const Icon(
              Icons.close_rounded,
              size: 18,
              color: Color(0xFF94A3B8),
            ),
            tooltip: 'Xóa dịch vụ',
            visualDensity: VisualDensity.compact,
          ),
        ],
      ],
    );
  }
}
