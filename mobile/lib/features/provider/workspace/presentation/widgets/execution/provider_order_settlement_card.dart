import 'package:flutter/material.dart';

import 'package:mobile/core/theme/app_colors.dart';
import 'package:mobile/core/utils/currency_utils.dart';
import 'package:mobile/core/widgets/common/app_cached_image.dart';
import 'package:mobile/core/widgets/feedback/app_dialog.dart';
import 'package:mobile/features/shared/orders/domain/order_service_item.dart';
import 'package:mobile/features/shared/orders/presentation/widgets/order_services_list.dart';

import '../../../domain/entities/provider_order_entity.dart';

class ProviderOrderSettlementCard extends StatelessWidget {
  final Map<String, dynamic> order;
  final bool cashReceivedChecked;
  final ValueChanged<bool> onCashCheckChanged;
  final bool isActionLoading;
  final VoidCallback onConfirmComplete;
  final VoidCallback onReportUnpaid;
  final VoidCallback onBackToWork;
  final VoidCallback? onCaptureAfterMore;
  final bool completionBlocked;

  const ProviderOrderSettlementCard({
    super.key,
    required this.order,
    required this.cashReceivedChecked,
    required this.onCashCheckChanged,
    required this.isActionLoading,
    required this.onConfirmComplete,
    required this.onReportUnpaid,
    required this.onBackToWork,
    this.onCaptureAfterMore,
    this.completionBlocked = false,
  });

  String _workDurationText(ProviderOrderEntity entity) {
    final startedAt = entity.startedAt;
    if (startedAt == null) return '--';
    final refEnd = entity.workPausedAt ?? DateTime.now();
    var elapsed =
        refEnd.difference(startedAt) -
        Duration(seconds: entity.totalPausedSeconds);
    if (elapsed.isNegative) elapsed = Duration.zero;
    final mins = elapsed.inMinutes;
    if (mins < 1) return '${elapsed.inSeconds} giây';
    final hours = elapsed.inHours;
    if (hours > 0) return '$hours giờ ${mins % 60} phút';
    return '$mins phút';
  }

  void _showPreview(BuildContext context, String url, String title) =>
      AppDialog.imagePreview(context, url: url, title: title);

  @override
  Widget build(BuildContext context) {
    final entity = ProviderOrderEntity.fromJson(order);
    final totalAmount = entity.totalAmount;
    final servicePrice = entity.servicePriceAmount;
    final travelFee = entity.travelFeeAmount;
    final discountAmount = entity.discountAmount;
    final platformFundedAmount = entity.platformFundedAmount;
    final platformFee = entity.commissionAmount;
    final commissionRateBps = entity.commissionRateBps;
    final netEarnings = entity.netEarnings;

    final serviceName = entity.serviceName;
    final customerName = entity.customerName;
    final acceptedAddOns = entity.acceptedAddOns;
    final beforeUrls = entity.beforeWorkUrls;
    final afterUrls = entity.afterWorkUrls;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: onBackToWork,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              foregroundColor: AppColors.primary,
            ),
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 14),
            label: const Text(
              'Quay lại thực hiện',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        const SizedBox(height: 6),

        // 1. Số tiền phải thu (Sáng thoáng, chuẩn hệ thống)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 20),
          decoration: BoxDecoration(
            color: const Color(0xFFF0FDFA),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFF99F6E4)),
          ),
          child: Column(
            children: [
              const Text(
                'TỔNG TIỀN CẦN THU TỪ KHÁCH',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.4,
                  color: AppColors.primaryContainer,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                CurrencyUtils.formatVnd(totalAmount),
                style: const TextStyle(
                  fontSize: 34,
                  fontWeight: FontWeight.w900,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Thanh toán tiền mặt trực tiếp',
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2. Tóm tắt thông tin đơn & Ảnh trước/sau
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Thông tin đơn hàng',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.onSurface,
                ),
              ),
              const SizedBox(height: 10),
              Builder(
                builder: (_) {
                  final resolvedItems = resolveOrderServiceItems(
                    items: entity.serviceItems,
                    fallbackServiceName: serviceName,
                  );
                  if (resolvedItems.length <= 1) {
                    return _SummaryRow(
                      'Dịch vụ',
                      resolvedItems.isNotEmpty
                          ? resolvedItems.first.serviceName
                          : serviceName,
                    );
                  }
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Dịch vụ thực hiện',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: AppColors.onSurfaceVariant,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.categoryIconBg,
                                borderRadius: BorderRadius.circular(100),
                              ),
                              child: Text(
                                '${resolvedItems.length} dịch vụ',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: OrderServicesList(
                            items: resolvedItems,
                            fallbackServiceName: serviceName,
                            showDuration: true,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              _SummaryRow('Khách hàng', customerName),
              _SummaryRow('Thời gian thực hiện', _workDurationText(entity)),
              if (beforeUrls.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text(
                  'Ảnh trước khi làm',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF64748B),
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 76,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: beforeUrls.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, index) => _EvidenceThumbSquare(
                      url: beforeUrls[index],
                      onTap: () => _showPreview(
                        context,
                        beforeUrls[index],
                        'Ảnh trước khi làm (${index + 1})',
                      ),
                    ),
                  ),
                ),
              ],
              if (afterUrls.isNotEmpty || onCaptureAfterMore != null) ...[
                const SizedBox(height: 12),
                const Text(
                  'Ảnh kết quả sau khi làm',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF64748B),
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 76,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (var i = 0; i < afterUrls.length; i++) ...[
                        _EvidenceThumbSquare(
                          url: afterUrls[i],
                          onTap: () => _showPreview(
                            context,
                            afterUrls[i],
                            'Ảnh kết quả (${i + 1})',
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      if (onCaptureAfterMore != null)
                        _AddPhotoTile(
                          onTap: isActionLoading ? null : onCaptureAfterMore,
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 3. Chi tiết thanh toán & Thu nhập
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Chi tiết thu & Chiết khấu',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.onSurface,
                ),
              ),
              const SizedBox(height: 10),
              _SummaryRow('Giá dịch vụ', CurrencyUtils.formatVnd(servicePrice)),
              if (entity.serviceItems.length > 1)
                for (final item in entity.serviceItems)
                  Padding(
                    padding: const EdgeInsets.only(left: 10),
                    child: _SummaryRow(
                      '• ${item.serviceName} (${item.durationMinutes} phút)',
                      CurrencyUtils.formatVnd(item.priceAmount),
                      valueColor: const Color(0xFF475569),
                    ),
                  ),
              for (final item in acceptedAddOns)
                _SummaryRow(
                  '${item.serviceName} (phát sinh)',
                  '+${CurrencyUtils.formatVnd(item.priceAmount)}',
                ),
              if (travelFee > 0)
                _SummaryRow(
                  'Phí di chuyển',
                  '+${CurrencyUtils.formatVnd(travelFee)}',
                ),
              if (discountAmount > 0)
                _SummaryRow(
                  'Khuyến mại / Voucher',
                  '-${CurrencyUtils.formatVnd(discountAmount)}',
                  valueColor: const Color(0xFF16A34A),
                ),
              const Divider(height: 18, color: Color(0xFFF1F5F9)),
              _SummaryRow(
                'Tổng khách trả',
                CurrencyUtils.formatVnd(totalAmount),
                isBold: true,
              ),
              if (platformFundedAmount > 0)
                _SummaryRow(
                  'Sàn hoàn trợ giá voucher',
                  '+${CurrencyUtils.formatVnd(platformFundedAmount)}',
                  valueColor: const Color(0xFF16A34A),
                ),
              _SummaryRow(
                commissionRateBps > 0
                    ? 'Phí nền tảng (${entity.commissionPercentLabel})'
                    : 'Phí nền tảng',
                '-${CurrencyUtils.formatVnd(platformFee)}',
                valueColor: const Color(0xFFDC2626),
              ),
              const Divider(height: 18, color: Color(0xFFF1F5F9)),
              _SummaryRow(
                'Thu nhập ròng',
                '+${CurrencyUtils.formatVnd(netEarnings)}',
                isBold: true,
                valueColor: AppColors.primary,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 4. Xác nhận nhận tiền
        Material(
          color: cashReceivedChecked
              ? const Color(0xFFF0FDFA)
              : const Color(0xFFFFFBEB),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: cashReceivedChecked
                  ? AppColors.primaryContainer
                  : const Color(0xFFFDE68A),
            ),
          ),
          child: CheckboxListTile(
            value: cashReceivedChecked,
            onChanged: isActionLoading
                ? null
                : (val) => onCashCheckChanged(val ?? false),
            activeColor: AppColors.primary,
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 4,
            ),
            title: Text(
              'Xác nhận đã nhận đủ ${CurrencyUtils.formatVnd(totalAmount)} tiền mặt',
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: AppColors.onSurface,
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),

        // 5. Nút Hoàn thành đơn hàng
        SizedBox(
          width: double.infinity,
          height: 52,
          child: ElevatedButton.icon(
            onPressed:
                (cashReceivedChecked && !isActionLoading && !completionBlocked)
                ? onConfirmComplete
                : null,
            icon: isActionLoading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.check_circle_rounded, size: 22),
            label: Text(
              isActionLoading
                  ? 'Đang hoàn thành...'
                  : completionBlocked
                  ? 'Cần xử lý dịch vụ phát sinh trước'
                  : 'Hoàn thành đơn hàng',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              disabledBackgroundColor: const Color(0xFFCBD5E1),
              foregroundColor: Colors.white,
              disabledForegroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Center(
          child: TextButton(
            onPressed: isActionLoading ? null : onReportUnpaid,
            child: const Text(
              'Khách chưa nhận đủ / thanh toán tiền?',
              style: TextStyle(
                fontSize: 13,
                color: Color(0xFF64748B),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  final bool isBold;
  final Color? valueColor;

  const _SummaryRow(
    this.label,
    this.value, {
    this.isBold = false,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isBold ? FontWeight.w700 : FontWeight.w500,
                color: isBold
                    ? AppColors.onSurface
                    : AppColors.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            value,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: isBold ? FontWeight.w800 : FontWeight.w600,
              color: valueColor ?? AppColors.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

class _EvidenceThumbSquare extends StatelessWidget {
  final String url;
  final VoidCallback onTap;

  const _EvidenceThumbSquare({required this.url, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: AppCachedImage.thumbnail(
          imageUrl: url,
          width: 76,
          height: 76,
          borderRadius: BorderRadius.circular(10),
        ),
      ),
    );
  }
}

class _AddPhotoTile extends StatelessWidget {
  final VoidCallback? onTap;

  const _AddPhotoTile({this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: 76,
        height: 76,
        decoration: BoxDecoration(
          color: const Color(0xFFF0FDFA),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFF99F6E4)),
        ),
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_a_photo_rounded, size: 20, color: AppColors.primary),
            SizedBox(height: 4),
            Text(
              'Chụp thêm',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
