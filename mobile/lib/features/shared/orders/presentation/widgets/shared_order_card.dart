import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:mobile/core/theme/app_colors.dart';
import 'package:mobile/core/widgets/common/lambe_icon_widget.dart';
import 'package:mobile/core/widgets/common/order_status_badge.dart';
import 'package:mobile/core/utils/date_formatters.dart';

import '../../domain/order_service_item.dart';
import 'order_services_list.dart';

/// Dữ liệu hiển thị cho một thẻ đơn hàng dùng chung giữa Khách và Thợ.
class SharedOrderCardItem {
  final String id;
  final String serviceName;
  final List<OrderServiceItem> serviceItems;
  final String? serviceIconUrl;
  final String status;
  final String? cancellationStatus;
  final int totalAmount;
  final String bookingType;
  final DateTime? scheduledAt;
  final DateTime? createdAt;
  final String? counterpartName;
  final int? durationMinutes;
  final String? paymentMethod;
  final String locationText;
  final int? reviewRating;
  final bool canReview;
  final VoidCallback onTap;
  final VoidCallback? onOpenReview;

  const SharedOrderCardItem({
    required this.id,
    required this.serviceName,
    this.serviceItems = const [],
    this.serviceIconUrl,
    required this.status,
    this.cancellationStatus,
    required this.totalAmount,
    required this.bookingType,
    this.scheduledAt,
    this.createdAt,
    this.counterpartName,
    this.durationMinutes,
    this.paymentMethod,
    required this.locationText,
    this.reviewRating,
    this.canReview = false,
    required this.onTap,
    this.onOpenReview,
  });
}

/// Thẻ đơn hàng gọn gàng, giàu thông tin dùng chung cho màn hình Lịch sử đơn hàng (Khách)
/// và Đơn đặt lịch (Chuyên viên).
class SharedOrderCard extends StatelessWidget {
  static const _primary = Color(0xFF0F766E);
  static const _dark = Color(0xFF0B1C30);
  static const _muted = Color(0xFF64748B);

  final SharedOrderCardItem item;
  final NumberFormat currencyFormatter;

  const SharedOrderCard({
    super.key,
    required this.item,
    required this.currencyFormatter,
  });

  String _shortCode(String rawId) {
    final cleaned = rawId.trim();
    if (cleaned.isEmpty) return '';
    return cleaned.length > 8
        ? '#${cleaned.substring(0, 8).toUpperCase()}'
        : '#${cleaned.toUpperCase()}';
  }

  String _paymentLabel(String? method) {
    switch (method?.toUpperCase()) {
      case 'CASH':
        return 'Tiền mặt';
      case 'BANK_TRANSFER':
        return 'Chuyển khoản';
      case 'WALLET':
        return 'Ví điện tử';
      case 'CARD':
        return 'Thẻ';
      default:
        return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAsap = item.bookingType == 'ASAP';
    final timeText = isAsap
        ? (item.createdAt != null
              ? 'Đặt ngay · ${AppDateFormats.hmBulletDmy.format(item.createdAt!)}'
              : 'Đặt ngay')
        : (item.scheduledAt != null
              ? AppDateFormats.hmBulletDmy.format(item.scheduledAt!)
              : 'Đã hẹn trước');

    final shortCode = _shortCode(item.id);
    final paymentText = _paymentLabel(item.paymentMethod);
    final counterpart = item.counterpartName?.trim() ?? '';
    final duration = (item.durationMinutes ?? 0) > 0
        ? '${item.durationMinutes} phút'
        : '';
    final hasMetaLine = counterpart.isNotEmpty || duration.isNotEmpty;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: _dark.withValues(alpha: 0.035),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: item.onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Header: Thời gian + Mã đơn + Badge trạng thái
                Row(
                  children: [
                    Icon(
                      isAsap ? Icons.bolt_rounded : Icons.schedule_rounded,
                      size: 14,
                      color: _muted,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            flex: 3,
                            fit: FlexFit.loose,
                            child: Text(
                              timeText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: _muted,
                              ),
                            ),
                          ),
                          if (shortCode.isNotEmpty) ...[
                            Container(
                              width: 3,
                              height: 3,
                              margin: const EdgeInsets.symmetric(horizontal: 5),
                              decoration: const BoxDecoration(
                                color: Color(0xFFCBD5E1),
                                shape: BoxShape.circle,
                              ),
                            ),
                            Flexible(
                              flex: 2,
                              fit: FlexFit.loose,
                              child: Text(
                                shortCode,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF94A3B8),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 140),
                      child: OrderStatusBadge(
                        status: item.status,
                        cancellationStatus: item.cancellationStatus,
                        isCompact: true,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 9),

                // 2. Nội dung chính: Icon dịch vụ + Tên/Đối tác/Thời lượng + Giá/Thanh toán bên phải
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppColors.categoryIconBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.categoryIconBorder),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(11),
                        child: Center(
                          child: LambeIconWidget(
                            iconStr: item.serviceIconUrl,
                            size: 22,
                            imageSize: 44,
                            imageFit: BoxFit.cover,
                            color: AppColors.categoryIconFg,
                            fallbackIcon: Icons.spa_rounded,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          OrderServicesList(
                            items: item.serviceItems,
                            fallbackServiceName: item.serviceName,
                            compact: true,
                            maxVisible: 3,
                            singleTitleStyle: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: _dark,
                              height: 1.25,
                            ),
                            itemTextStyle: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: _dark,
                              height: 1.25,
                            ),
                          ),
                          if (hasMetaLine) ...[
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                if (counterpart.isNotEmpty) ...[
                                  const Icon(
                                    Icons.person_outline_rounded,
                                    size: 13,
                                    color: _muted,
                                  ),
                                  const SizedBox(width: 3),
                                  Flexible(
                                    child: Text(
                                      counterpart,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                        color: _muted,
                                      ),
                                    ),
                                  ),
                                ],
                                if (counterpart.isNotEmpty &&
                                    duration.isNotEmpty)
                                  Container(
                                    width: 3,
                                    height: 3,
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                    ),
                                    decoration: const BoxDecoration(
                                      color: Color(0xFFCBD5E1),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                if (duration.isNotEmpty)
                                  Text(
                                    duration,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w500,
                                      color: _muted,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          currencyFormatter.format(item.totalAmount),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: _primary,
                          ),
                        ),
                        if (paymentText.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            paymentText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: _muted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),

                // 3. Footer: Địa điểm & Đánh giá / Mũi tên chi tiết
                const SizedBox(height: 9),
                const Divider(height: 1, color: Color(0xFFF1F5F9)),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (item.locationText.isNotEmpty) ...[
                      const Icon(
                        Icons.location_on_outlined,
                        size: 14,
                        color: _muted,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          item.locationText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: _muted,
                          ),
                        ),
                      ),
                    ] else
                      const Spacer(),
                    if (item.canReview) ...[
                      const SizedBox(width: 8),
                      _CompactReviewAction(onTap: item.onOpenReview),
                    ] else if (item.reviewRating != null) ...[
                      const SizedBox(width: 8),
                      _CompactReviewBadge(rating: item.reviewRating!),
                    ] else ...[
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: Color(0xFF94A3B8),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CompactReviewAction extends StatelessWidget {
  final VoidCallback? onTap;

  const _CompactReviewAction({this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.categoryIconBg,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFF99F6E4)),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.star_outline_rounded,
                size: 13.5,
                color: Color(0xFF0F766E),
              ),
              SizedBox(width: 4),
              Text(
                'Đánh giá',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0F766E),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactReviewBadge extends StatelessWidget {
  final int rating;

  const _CompactReviewBadge({required this.rating});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.categoryIconBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.categoryIconBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.star_rounded,
            size: 13,
            color: Color(0xFF0F766E),
          ),
          const SizedBox(width: 3),
          Text(
            '$rating★',
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: Color(0xFF0F766E),
            ),
          ),
        ],
      ),
    );
  }
}
