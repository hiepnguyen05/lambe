import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mobile/core/utils/currency_utils.dart';
import 'package:mobile/core/utils/date_formatters.dart';
import 'package:mobile/core/widgets/common/lambe_icon_widget.dart';
import 'package:mobile/core/widgets/common/order_status_badge.dart';
import 'package:mobile/features/shared/orders/domain/order_service_item.dart';
import 'package:mobile/features/shared/orders/presentation/widgets/order_services_list.dart';

import '../../../domain/entities/customer_order_entity.dart';

BoxDecoration _cleanCardDecoration() => BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(14),
  border: Border.all(color: const Color(0xFFE5E7EB)),
);

Widget _sectionLabel(String text) {
  return Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: const TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w700,
      color: Color(0xFF64748B),
    ),
  );
}

/// Khối gộp thống nhất toàn bộ "Thông tin đơn hàng" (Trạng thái, Mã đơn, Dịch vụ,
/// Thời gian, Ghi chú, Địa chỉ & Người nhận) vào 1 thẻ gọn gàng ở đầu màn hình.
class OrderSummaryCard extends StatelessWidget {
  final CustomerOrderEntity order;
  final String? statusOverride;
  final String? cancellationStatusOverride;
  final String? statusLabel;
  final String? addressOverride;

  const OrderSummaryCard({
    super.key,
    required this.order,
    this.statusOverride,
    this.cancellationStatusOverride,
    this.statusLabel,
    this.addressOverride,
  });

  @override
  Widget build(BuildContext context) {
    final status = statusOverride ?? order.status;
    final cancellationStatus =
        cancellationStatusOverride ?? order.cancellationRequest?.status;
    final rawId = order.id.trim();
    final shortId = rawId.length > 8
        ? '#${rawId.substring(0, 8).toUpperCase()}'
        : rawId.isNotEmpty
        ? '#${rawId.toUpperCase()}'
        : '';
    final isAsap = order.bookingType == 'ASAP';
    final timeStr = isAsap
        ? 'Phục vụ làm ngay (ASAP)'
        : (order.scheduledAt != null
              ? AppDateFormats.hmDashDmy.format(order.scheduledAt!.toLocal())
              : 'Đã hẹn trước');
    final acceptedAddOns = order.addOnSnapshot?.accepted ?? const [];
    final totalDurationMinutes =
        order.durationMinutes +
        acceptedAddOns.fold<int>(0, (sum, item) => sum + item.durationMinutes);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cleanCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Tiêu đề + Mã đơn + Trạng thái
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      statusLabel ?? 'Thông tin đơn hàng',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    if (shortId.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Mã đơn $shortId',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: OrderStatusBadge(
                  status: status,
                  cancellationStatus: cancellationStatus,
                  isCompact: true,
                ),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(height: 1, color: Color(0xFFF1F5F9)),
          ),

          // 2. Dịch vụ & Thời gian
          Builder(
            builder: (context) {
              final resolvedItems = resolveOrderServiceItems(
                items: order.serviceItems,
                fallbackServiceName: order.serviceName,
              );
              final isMulti = resolvedItems.length > 1;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: isMulti
                        ? CrossAxisAlignment.start
                        : CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0FDFA),
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(color: const Color(0xFFCCFBF1)),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Center(
                            child: LambeIconWidget(
                              iconStr: order.serviceIconUrl,
                              size: 22,
                              imageSize: 44,
                              imageFit: BoxFit.cover,
                              color: const Color(0xFF0F766E),
                              fallbackIcon: Icons.spa_rounded,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (isMulti) ...[
                              Row(
                                children: [
                                  const Text(
                                    'Dịch vụ thực hiện',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF0F172A),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFEFF6F5),
                                      borderRadius: BorderRadius.circular(100),
                                    ),
                                    child: Text(
                                      '${resolvedItems.length} dịch vụ',
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF0F766E),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                            ],
                            OrderServicesList(
                              items: resolvedItems,
                              fallbackServiceName: order.serviceName,
                              showDuration: isMulti,
                              showPrice: isMulti,
                              singleTitleStyle: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF0F172A),
                                height: 1.25,
                              ),
                              itemTextStyle: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF0F172A),
                                height: 1.3,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 2,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  timeStr,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                    color: Color(0xFF475569),
                                  ),
                                ),
                                const Text(
                                  '•',
                                  style: TextStyle(color: Color(0xFFCBD5E1)),
                                ),
                                Text(
                                  '$totalDurationMinutes phút',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
          if (order.customerNote != null &&
              order.customerNote!.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'Ghi chú: ${order.customerNote!}',
              style: const TextStyle(
                fontSize: 12.5,
                color: Color(0xFF475569),
                height: 1.35,
              ),
            ),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(height: 1, color: Color(0xFFF1F5F9)),
          ),

          // 3. Địa chỉ & Người nhận
          _sectionLabel('Địa chỉ & Người nhận'),
          const SizedBox(height: 6),
          Text(
            addressOverride ??
                order.addressLine ??
                'Tại địa chỉ khách hàng cung cấp',
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: Color(0xFF0F172A),
              height: 1.35,
            ),
          ),
          if (order.addressNote != null &&
              order.addressNote!.trim().isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              'Chỉ dẫn: ${order.addressNote!}',
              style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
            ),
          ],
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                order.contactName ?? 'Khách hàng',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF475569),
                ),
              ),
              if (order.contactPhone != null &&
                  order.contactPhone!.isNotEmpty) ...[
                const Text('•', style: TextStyle(color: Color(0xFFCBD5E1))),
                Text(
                  order.contactPhone!,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF0F766E),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class CustomerOrderPricingCard extends StatelessWidget {
  final CustomerOrderEntity order;
  final NumberFormat? currencyFormatter;
  final int platformFundedAmount;
  final int commissionAmount;
  final int commissionRateBps;
  final int? netEarnings;
  final String? earningsLabel;
  final bool showEarningsBreakdown;

  const CustomerOrderPricingCard({
    super.key,
    required this.order,
    this.currencyFormatter,
    this.platformFundedAmount = 0,
    this.commissionAmount = 0,
    this.commissionRateBps = 0,
    this.netEarnings,
    this.earningsLabel,
    this.showEarningsBreakdown = false,
  });

  Widget _buildRow(
    String label,
    String value, {
    Color? valueColor,
    bool isBold = false,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isBold ? FontWeight.w700 : FontWeight.w400,
              color: isBold ? const Color(0xFF0F172A) : const Color(0xFF64748B),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Text(
          value,
          style: TextStyle(
            fontSize: isBold ? 14 : 13,
            fontWeight: isBold ? FontWeight.w800 : FontWeight.w600,
            color: valueColor ?? const Color(0xFF0F172A),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final formatter = currencyFormatter ?? CurrencyUtils.vndCurrency;
    final hasVoucherDiscount = order.discountAmount > 0;
    final acceptedAddOns = order.addOnSnapshot?.accepted ?? const [];
    final addOnsTotal = acceptedAddOns.fold<int>(
      0,
      (sum, item) => sum + item.priceAmount,
    );
    final subtotal =
        order.subtotalAmount ??
        (order.servicePriceAmount + addOnsTotal + order.travelFeeAmount);
    final isPlatformVoucher = order.voucherIssuer == 'PLATFORM';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cleanCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionLabel('Chi tiết thanh toán'),
          const SizedBox(height: 12),
          _buildRow('Giá dịch vụ', formatter.format(order.servicePriceAmount)),
          if (order.serviceItems.length > 1)
            for (final item in order.serviceItems) ...[
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: _buildRow(
                  '• ${item.serviceName} (${item.durationMinutes} phút)',
                  formatter.format(item.priceAmount),
                  valueColor: const Color(0xFF475569),
                ),
              ),
            ],
          for (final item in order.addOnSnapshot?.accepted ?? []) ...[
            const SizedBox(height: 8),
            _buildRow(
              '${item.serviceName} (phát sinh)',
              formatter.format(item.priceAmount),
            ),
          ],
          const SizedBox(height: 8),
          _buildRow(
            order.travelDistanceKm != null && order.travelDistanceKm! > 0
                ? 'Phí di chuyển (${order.travelDistanceKm!.toStringAsFixed(1)} km)'
                : 'Phí di chuyển',
            order.travelFeeAmount == 0
                ? 'Miễn phí'
                : formatter.format(order.travelFeeAmount),
            valueColor: order.travelFeeAmount == 0
                ? const Color(0xFF16A34A)
                : const Color(0xFF0F172A),
          ),
          if (hasVoucherDiscount) ...[
            const SizedBox(height: 8),
            _buildRow(
              'Tạm tính',
              formatter.format(subtotal),
              valueColor: const Color(0xFF64748B),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 2,
                    children: [
                      const Text(
                        'Giảm giá voucher',
                        style: TextStyle(
                          fontSize: 13,
                          color: Color(0xFF64748B),
                        ),
                      ),
                      if (order.voucherCode != null)
                        Text(
                          order.voucherCode!,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF334155),
                          ),
                        ),
                      if (order.voucherIssuer != null)
                        Text(
                          isPlatformVoucher ? '(Sàn)' : '(Thợ)',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: isPlatformVoucher
                                ? const Color(0xFF0F766E)
                                : const Color(0xFF7C3AED),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '-${formatter.format(order.discountAmount)}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF16A34A),
                  ),
                ),
              ],
            ),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(height: 1, color: Color(0xFFE5E7EB)),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text(
                  'Tổng tiền mặt COD',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                formatter.format(order.totalAmount),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF0F766E),
                ),
              ),
            ],
          ),
          if (showEarningsBreakdown) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Divider(height: 1, color: Color(0xFFF1F5F9)),
            ),
            if (platformFundedAmount > 0) ...[
              _buildRow(
                'Trợ giá từ sàn',
                '+${formatter.format(platformFundedAmount)}',
                valueColor: const Color(0xFF16A34A),
              ),
              const SizedBox(height: 6),
            ],
            _buildRow(
              commissionRateBps > 0
                  ? 'Phí nền tảng (${(commissionRateBps / 100).toStringAsFixed(0)}%)'
                  : 'Phí nền tảng',
              '-${formatter.format(commissionAmount)}',
              valueColor: const Color(0xFFDC2626),
            ),
            const SizedBox(height: 6),
            _buildRow(
              earningsLabel ?? 'Thực nhận',
              formatter.format(
                netEarnings ??
                    (order.totalAmount +
                        platformFundedAmount -
                        commissionAmount),
              ),
              valueColor: const Color(0xFF15803D),
              isBold: true,
            ),
          ],
        ],
      ),
    );
  }
}

class CustomerOrderReviewSummaryCard extends StatelessWidget {
  final OrderReviewEntity review;
  final String title;

  const CustomerOrderReviewSummaryCard({
    super.key,
    required this.review,
    this.title = 'Đánh giá của bạn',
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cleanCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(child: _sectionLabel(title)),
              const SizedBox(width: 8),
              Row(
                children: List.generate(
                  5,
                  (i) => Icon(
                    i < review.rating
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    size: 16,
                    color: const Color(0xFFEAB308),
                  ),
                ),
              ),
            ],
          ),
          if (review.comment != null && review.comment!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '“${review.comment!}”',
              style: const TextStyle(
                fontSize: 13,
                color: Color(0xFF334155),
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
