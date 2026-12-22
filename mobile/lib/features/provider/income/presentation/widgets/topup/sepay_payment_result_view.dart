import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:mobile/core/theme/app_colors.dart';

import '../../../domain/entities/topup_response_entity.dart';
import 'sepay_payment_cards.dart';

/// Dedicated clean receipt view for terminal payment states:
/// SUCCEEDED, CANCELLED, EXPIRED, and FAILED.
class SepayPaymentResultView extends StatelessWidget {
  final TopUpResponseEntity topUp;
  final String amountFormatted;
  final void Function(String text, String label) onCopy;
  final VoidCallback onReturnToWallet;
  final VoidCallback onCreateNewTopUp;

  const SepayPaymentResultView({
    super.key,
    required this.topUp,
    required this.amountFormatted,
    required this.onCopy,
    required this.onReturnToWallet,
    required this.onCreateNewTopUp,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final displayAmount = formatVndDisplay(amountFormatted);

    final isSuccess = topUp.isSucceeded;
    final isCancelled = topUp.isCancelled;
    final isExpired = topUp.isExpired;
    final needsReview = topUp.needsReview;

    final Color accentColor;
    final Color softBg;
    final IconData icon;
    final String title;
    final String subtitle;
    final String statusLabel;

    if (isSuccess) {
      accentColor = AppColors.activeEmerald;
      softBg = AppColors.activeEmeraldRing.withValues(alpha: 0.5);
      icon = Icons.check_rounded;
      title = 'Nạp tiền thành công';
      subtitle = 'Số dư đã được cộng vào Ví nhận đơn của bạn.';
      statusLabel = 'Thành công';
    } else if (topUp.isVerifying) {
      accentColor = const Color(0xFFD97706);
      softBg = AppColors.hotBadgeBg;
      icon = Icons.schedule_rounded;
      title = 'Đang đối soát giao dịch';
      subtitle =
          'Hệ thống đang kiểm tra với SePay. Vui lòng không chuyển lại tiền.';
      statusLabel = 'Đang kiểm tra';
    } else if (needsReview) {
      accentColor = const Color(0xFFD97706);
      softBg = AppColors.hotBadgeBg;
      icon = Icons.schedule_rounded;
      title = 'Giao dịch cần đối soát';
      subtitle =
          topUp.resultMessage ??
          'Vui lòng không chuyển lại tiền và liên hệ hỗ trợ.';
      statusLabel = 'Chờ đối soát';
    } else if (isCancelled) {
      accentColor = AppColors.onSurfaceVariant;
      softBg = colorScheme.surfaceContainerLow;
      icon = Icons.close_rounded;
      title = 'Đã hủy giao dịch';
      subtitle = 'Yêu cầu nạp tiền này đã được hủy. Bạn có thể tạo giao dịch mới bất cứ lúc nào.';
      statusLabel = 'Đã hủy';
    } else if (isExpired) {
      accentColor = const Color(0xFFD97706);
      softBg = AppColors.hotBadgeBg;
      icon = Icons.schedule_rounded;
      title = 'Giao dịch đã hết hạn';
      subtitle =
          topUp.resultMessage ??
          'Thời gian chờ thanh toán đã kết thúc. Vui lòng tạo giao dịch mới.';
      statusLabel = 'Hết hạn';
    } else {
      accentColor = AppColors.error;
      softBg = AppColors.errorContainer.withValues(alpha: 0.55);
      icon = Icons.priority_high_rounded;
      title = 'Thanh toán không thành công';
      subtitle =
          topUp.resultMessage ??
          'Không thể xác nhận giao dịch thanh toán. Vui lòng thử lại.';
      statusLabel = 'Thất bại';
    }

    final timestamp = topUp.paidAt ?? topUp.createdAt;
    final formattedTime = timestamp != null
        ? DateFormat('dd/MM/yyyy • HH:mm').format(timestamp.toLocal())
        : null;
    final transferCode =
        (topUp.bankTransfer?.transferContent.isNotEmpty == true)
        ? topUp.bankTransfer!.transferContent
        : topUp.orderId;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Clean Hero Card
          Container(
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 28),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: colorScheme.outlineVariant.withValues(alpha: 0.28),
              ),
              boxShadow: [
                BoxShadow(
                  color: AppColors.onSurface.withValues(alpha: 0.035),
                  blurRadius: 20,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              children: [
                Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(
                    color: softBg,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: accentColor,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, color: Colors.white, size: 32),
                  ),
                ),
                const SizedBox(height: 20),

                Text(
                  title,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: colorScheme.onSurface,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),

                Text(
                  isSuccess ? '+$displayAmount' : displayAmount,
                  style: theme.textTheme.displaySmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: isSuccess ? accentColor : colorScheme.onSurface,
                    letterSpacing: -0.6,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 10),

                Text(
                  subtitle,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.textMuted,
                    height: 1.45,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // Clean Receipt Details
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: colorScheme.outlineVariant.withValues(alpha: 0.28),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Chi tiết giao dịch',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 16),
                _ReceiptRow(
                  label: 'Trạng thái',
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: softBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      statusLabel,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: accentColor,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.1,
                      ),
                    ),
                  ),
                ),
                const _ReceiptDivider(),
                _ReceiptRow(
                  label: 'Mã giao dịch',
                  value: transferCode,
                  onCopy: () => onCopy(transferCode, 'mã giao dịch'),
                ),
                if (topUp.sepayTransId?.isNotEmpty == true) ...[
                  const _ReceiptDivider(),
                  _ReceiptRow(
                    label: 'Mã tham chiếu',
                    value: topUp.sepayTransId!,
                    onCopy: () => onCopy(topUp.sepayTransId!, 'mã tham chiếu'),
                  ),
                ],
                if (formattedTime != null) ...[
                  const _ReceiptDivider(),
                  _ReceiptRow(
                    label: isSuccess ? 'Thời gian thanh toán' : 'Thời gian tạo',
                    value: formattedTime,
                  ),
                ],
                const _ReceiptDivider(),
                const _ReceiptRow(
                  label: 'Phương thức',
                  value: 'Chuyển khoản nhanh VietQR',
                ),
              ],
            ),
          ),

          if (!isSuccess && !isCancelled) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.support_agent_rounded,
                    size: 18,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Nếu ngân hàng đã trừ tiền nhưng ví chưa được cộng, vui lòng lưu mã giao dịch và liên hệ hỗ trợ Lambe.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 28),

          if (isSuccess || needsReview || topUp.isVerifying)
            SizedBox(
              height: 50,
              child: ElevatedButton(
                onPressed: onReturnToWallet,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  textStyle: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  elevation: 0,
                ),
                child: const Text('Về ví của tôi'),
              ),
            )
          else
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: OutlinedButton(
                      onPressed: onReturnToWallet,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colorScheme.onSurfaceVariant,
                        side: BorderSide(
                          color: colorScheme.outlineVariant.withValues(
                            alpha: 0.65,
                          ),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        textStyle: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      child: const Text('Về ví'),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: SizedBox(
                    height: 48,
                    child: ElevatedButton(
                      onPressed: onCreateNewTopUp,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        textStyle: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                        elevation: 0,
                      ),
                      child: const Text('Tạo giao dịch mới'),
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _ReceiptRow extends StatelessWidget {
  final String label;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onCopy;

  const _ReceiptRow({
    required this.label,
    this.value,
    this.trailing,
    this.onCopy,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          label,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: AppColors.textMuted,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child:
                trailing ??
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        value ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: colorScheme.onSurface,
                        ),
                      ),
                    ),
                    if (onCopy != null) ...[
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: onCopy,
                        borderRadius: BorderRadius.circular(6),
                        child: const Padding(
                          padding: EdgeInsets.all(4),
                          child: Icon(
                            Icons.copy_rounded,
                            size: 16,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
          ),
        ),
      ],
    );
  }
}

class _ReceiptDivider extends StatelessWidget {
  const _ReceiptDivider();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Divider(
        height: 1,
        color: Theme.of(context).colorScheme.outlineVariant
            .withValues(alpha: 0.25),
      ),
    );
  }
}
