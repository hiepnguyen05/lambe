import 'package:flutter/material.dart';

import 'package:mobile/core/theme/app_colors.dart';
import 'package:mobile/core/utils/currency_utils.dart';

import '../../domain/order_service_item.dart';

/// Hiển thị danh sách dịch vụ của đơn hàng theo dạng danh sách rõ ràng,
/// không nối chuỗi kiểu `Dịch vụ A + Dịch vụ B`.
class OrderServicesList extends StatelessWidget {
  final List<OrderServiceItem> items;
  final String fallbackServiceName;
  final bool compact;
  final int? maxVisible;
  final bool showDuration;
  final bool showPrice;
  final TextStyle? singleTitleStyle;
  final TextStyle? itemTextStyle;

  const OrderServicesList({
    super.key,
    this.items = const [],
    required this.fallbackServiceName,
    this.compact = false,
    this.maxVisible,
    this.showDuration = false,
    this.showPrice = false,
    this.singleTitleStyle,
    this.itemTextStyle,
  });

  @override
  Widget build(BuildContext context) {
    final resolved = resolveOrderServiceItems(
      items: items,
      fallbackServiceName: fallbackServiceName,
    );

    if (resolved.isEmpty) {
      return Text(
        fallbackServiceName,
        style:
            singleTitleStyle ??
            const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: Color(0xFF0F172A),
              height: 1.3,
            ),
      );
    }

    // Trường hợp 1 dịch vụ duy nhất: hiển thị gọn 1 dòng tiêu đề (hoặc kèm giá/thời lượng nếu cần)
    if (resolved.length == 1) {
      final item = resolved.first;
      if (!showPrice && !showDuration) {
        return Text(
          item.serviceName,
          maxLines: compact ? 2 : 3,
          overflow: TextOverflow.ellipsis,
          style:
              singleTitleStyle ??
              const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: Color(0xFF0F172A),
                height: 1.3,
              ),
        );
      }
      return _buildDetailedRow(item, index: null);
    }

    // Trường hợp nhiều dịch vụ: hiển thị dạng danh sách dọc rõ ràng
    final visibleCount = maxVisible != null && resolved.length > maxVisible!
        ? maxVisible!
        : resolved.length;
    final hiddenCount = resolved.length - visibleCount;

    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < visibleCount; i++) ...[
            if (i > 0) const SizedBox(height: 3),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Icon(
                    Icons.circle,
                    size: 5,
                    color: AppColors.primaryContainer,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    resolved[i].serviceName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        itemTextStyle ??
                        const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF0F172A),
                          height: 1.3,
                        ),
                  ),
                ),
              ],
            ),
          ],
          if (hiddenCount > 0) ...[
            const SizedBox(height: 3),
            Padding(
              padding: const EdgeInsets.only(left: 11),
              child: Text(
                '+$hiddenCount dịch vụ khác',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
              ),
            ),
          ],
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < visibleCount; i++) ...[
          if (i > 0) const SizedBox(height: 6),
          _buildDetailedRow(resolved[i], index: i + 1),
        ],
        if (hiddenCount > 0) ...[
          const SizedBox(height: 4),
          Text(
            '+$hiddenCount dịch vụ khác',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.primary,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildDetailedRow(OrderServiceItem item, {int? index}) {
    final hasDuration = showDuration && item.durationMinutes > 0;
    final hasPrice = showPrice && item.priceAmount > 0;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (index != null) ...[
          Container(
            width: 18,
            height: 18,
            margin: const EdgeInsets.only(top: 1),
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: AppColors.categoryIconBg,
              shape: BoxShape.circle,
            ),
            child: Text(
              '$index',
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.serviceName,
                style:
                    itemTextStyle ??
                    const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF0F172A),
                      height: 1.3,
                    ),
              ),
              if (hasDuration) ...[
                const SizedBox(height: 1),
                Text(
                  '${item.durationMinutes} phút',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: Color(0xFF64748B),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (hasPrice) ...[
          const SizedBox(width: 10),
          Text(
            CurrencyUtils.formatVnd(item.priceAmount),
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
            ),
          ),
        ],
      ],
    );
  }
}
