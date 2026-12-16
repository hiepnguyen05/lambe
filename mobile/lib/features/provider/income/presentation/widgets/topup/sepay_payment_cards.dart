import 'package:flutter/material.dart';

import 'package:mobile/core/theme/app_colors.dart';

import '../../../domain/entities/topup_response_entity.dart';

String formatVndDisplay(String rawAmountFormatted) {
  final trimmed = rawAmountFormatted.trim();
  if (trimmed.endsWith('đ') || trimmed.endsWith('Đ')) {
    return trimmed;
  }
  return '$trimmed đ';
}

String rawDigitsForCopy(String rawAmountFormatted, double fallbackAmount) {
  final digits = rawAmountFormatted.replaceAll(RegExp(r'\D'), '');
  if (digits.isNotEmpty) return digits;
  return fallbackAmount.round().toString();
}

({String shortName, String fullName}) _splitBankDisplay(BankTransferInfo bank) {
  final code = bank.bankCode.trim();
  final rawName = bank.bankName.trim();
  if (code.isNotEmpty && rawName.isNotEmpty && rawName != code) {
    final cleanedFull = rawName
        .replaceFirst(RegExp('^Ngân hàng\\s+', caseSensitive: false), '')
        .replaceFirst(RegExp('\\s+${RegExp.escape(code)}\$', caseSensitive: false), '')
        .trim();
    return (
      shortName: code.toUpperCase(),
      fullName: cleanedFull.isNotEmpty ? cleanedFull : rawName,
    );
  }
  if (rawName.isNotEmpty) {
    return (shortName: rawName, fullName: '');
  }
  if (code.isNotEmpty) {
    return (shortName: code.toUpperCase(), fullName: '');
  }
  return (shortName: 'Ngân hàng nhận chuyển khoản', fullName: '');
}

/// Unified hero card: synchronized countdown header, amount, clean VietQR frame,
/// and direct "Tải mã QR" action button.
class SepayQrCard extends StatelessWidget {
  final TopUpResponseEntity topUp;
  final String amountFormatted;
  final Duration remainingTime;
  final bool hasCountdown;
  final bool isDownloadingQr;
  final VoidCallback onRefreshQr;
  final VoidCallback? onDownloadQr;
  final void Function(String text, String label) onCopy;

  const SepayQrCard({
    super.key,
    required this.topUp,
    required this.amountFormatted,
    required this.remainingTime,
    required this.hasCountdown,
    this.isDownloadingQr = false,
    required this.onRefreshQr,
    this.onDownloadQr,
    required this.onCopy,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final bankTransfer = topUp.bankTransfer;
    final hasInlineQr = bankTransfer != null && bankTransfer.hasQr;
    final displayAmount = formatVndDisplay(amountFormatted);

    final totalSeconds = remainingTime.inSeconds.clamp(0, 86400);
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    final timeStr =
        '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    final isUrgent = hasCountdown && totalSeconds > 0 && totalSeconds <= 180;

    return Container(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 24),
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
          // Synchronized status & countdown header row
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: AppColors.primaryContainer,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Chờ thanh toán',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (hasCountdown && totalSeconds > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: isUrgent
                        ? AppColors.errorContainer.withValues(alpha: 0.55)
                        : AppColors.categoryIconBg,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: isUrgent
                          ? AppColors.error.withValues(alpha: 0.25)
                          : AppColors.categoryIconBorder,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.schedule_rounded,
                        size: 13,
                        color: isUrgent ? AppColors.error : AppColors.primary,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        timeStr,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: isUrgent ? AppColors.error : AppColors.primary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),

          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Divider(
              height: 1,
              color: colorScheme.outlineVariant.withValues(alpha: 0.25),
            ),
          ),

          // Amount hero
          Text(
            'Số tiền nạp vào ví',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.textMuted,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  displayAmount,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.displaySmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: colorScheme.onSurface,
                    letterSpacing: -0.6,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                onPressed: () => onCopy(
                  rawDigitsForCopy(amountFormatted, topUp.amount),
                  'số tiền',
                ),
                icon: const Icon(Icons.copy_rounded, size: 17),
                color: AppColors.textMuted,
                tooltip: 'Sao chép số tiền',
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.all(6),
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Clean QR container
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: colorScheme.outlineVariant.withValues(alpha: 0.35),
              ),
            ),
            child: hasInlineQr
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(
                      bankTransfer.qrCodeUrl,
                      width: 220,
                      height: 220,
                      fit: BoxFit.contain,
                      loadingBuilder: (context, child, loadingProgress) {
                        if (loadingProgress == null) return child;
                        return const SizedBox(
                          width: 220,
                          height: 220,
                          child: Center(
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: AppColors.primary,
                            ),
                          ),
                        );
                      },
                      errorBuilder: (context, error, stackTrace) {
                        return _QrFallbackBody(
                          title: 'Không tải được mã QR',
                          subtitle: 'Vui lòng thử tải lại hoặc chuyển khoản thủ công',
                          onRefresh: onRefreshQr,
                        );
                      },
                    ),
                  )
                : _QrFallbackBody(
                    title: 'Đang chuẩn bị mã VietQR',
                    subtitle: 'Nhấn tải lại để cập nhật mã QR thanh toán',
                    onRefresh: onRefreshQr,
                  ),
          ),

          const SizedBox(height: 12),
          Text(
            'Quét mã VietQR bằng ứng dụng ngân hàng bất kỳ',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.textMuted,
            ),
            textAlign: TextAlign.center,
          ),

          if (hasInlineQr && onDownloadQr != null) ...[
            const SizedBox(height: 16),
            SizedBox(
              height: 42,
              child: FilledButton.tonalIcon(
                onPressed: isDownloadingQr ? null : onDownloadQr,
                icon: isDownloadingQr
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.primary,
                        ),
                      )
                    : const Icon(Icons.download_rounded, size: 18),
                label: Text(
                  isDownloadingQr ? 'Đang lưu mã QR...' : 'Tải mã QR xuống máy',
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.categoryIconBg,
                  foregroundColor: AppColors.primary,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  textStyle: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _QrFallbackBody extends StatelessWidget {
  final String title;
  final String subtitle;
  final VoidCallback onRefresh;

  const _QrFallbackBody({
    required this.title,
    required this.subtitle,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(
        minWidth: 220,
        maxWidth: 220,
        minHeight: 196,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: AppColors.categoryIconBg,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.qr_code_2_rounded,
              size: 30,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.textMuted,
              height: 1.35,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: onRefresh,
            icon: const Icon(Icons.refresh_rounded, size: 16),
            label: const Text('Tải lại mã QR'),
          ),
        ],
      ),
    );
  }
}

/// Clean bank transfer information card with bank logo, beneficiary holder,
/// account number, amount, and transfer content.
class SepayBankInfoCard extends StatelessWidget {
  final TopUpResponseEntity topUp;
  final String amountFormatted;
  final void Function(String text, String label) onCopy;

  const SepayBankInfoCard({
    super.key,
    required this.topUp,
    required this.amountFormatted,
    required this.onCopy,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final bank = topUp.bankTransfer;
    final transferContent = (bank?.transferContent.isNotEmpty == true)
        ? bank!.transferContent
        : topUp.orderId;
    final displayAmount = formatVndDisplay(amountFormatted);
    final bankDisplay = bank != null ? _splitBankDisplay(bank) : null;
    final accountName = bank?.accountName.trim() ?? '';

    return Container(
      padding: const EdgeInsets.all(22),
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Thông tin chuyển khoản',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 16),

          // Bank Identity Header with Logo
          if (bank != null && bankDisplay != null) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colorScheme.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.25),
                ),
              ),
              child: Row(
                children: [
                  _BankLogoBadge(
                    bankCode: bank.bankCode,
                    logoUrl: bank.bankLogoUrl,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          bankDisplay.shortName,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colorScheme.onSurface,
                          ),
                        ),
                        if (bankDisplay.fullName.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            bankDisplay.fullName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.textMuted,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
          ],

          // Beneficiary / Account Holder Name
          _TransferInfoRow(
            label: 'Chủ tài khoản thụ hưởng',
            value: accountName.isNotEmpty
                ? accountName
                : 'Tự động hiển thị theo số tài khoản',
            isMutedValue: accountName.isEmpty,
            onCopy: accountName.isNotEmpty
                ? () => onCopy(accountName, 'tên chủ tài khoản')
                : null,
          ),
          const _AiryDivider(),

          // Account Number
          if (bank != null && bank.accountNumber.isNotEmpty) ...[
            _TransferInfoRow(
              label: 'Số tài khoản',
              value: bank.accountNumber,
              isProminent: true,
              onCopy: () => onCopy(bank.accountNumber, 'số tài khoản'),
            ),
            const _AiryDivider(),
          ],

          // Amount
          _TransferInfoRow(
            label: 'Số tiền chuyển khoản',
            value: displayAmount,
            valueColor: AppColors.primary,
            onCopy: () => onCopy(
              rawDigitsForCopy(amountFormatted, topUp.amount),
              'số tiền',
            ),
          ),
          const _AiryDivider(),

          // Transfer content / Transaction reference
          Text(
            'Nội dung chuyển khoản',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            decoration: BoxDecoration(
              color: AppColors.categoryIconBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.categoryIconBorder),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    transferContent,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _CopyActionChip(
                  onTap: () => onCopy(transferContent, 'nội dung chuyển khoản'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(
                  Icons.info_outline_rounded,
                  size: 15,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Vui lòng giữ nguyên nội dung chuyển khoản để hệ thống tự động cộng tiền vào ví sau 5–10 giây.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.textMuted,
                    height: 1.4,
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

class _BankLogoBadge extends StatelessWidget {
  final String bankCode;
  final String logoUrl;

  const _BankLogoBadge({
    required this.bankCode,
    required this.logoUrl,
  });

  @override
  Widget build(BuildContext context) {
    final normalized = bankCode.trim().toUpperCase();
    final hasLogo = logoUrl.trim().isNotEmpty;

    return Container(
      width: 44,
      height: 44,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Theme.of(context)
              .colorScheme
              .outlineVariant
              .withValues(alpha: 0.35),
        ),
      ),
      alignment: Alignment.center,
      child: hasLogo
          ? Image.network(
              logoUrl,
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) =>
                  _BankMonogram(code: normalized),
            )
          : _BankMonogram(code: normalized),
    );
  }
}

class _BankMonogram extends StatelessWidget {
  final String code;

  const _BankMonogram({required this.code});

  @override
  Widget build(BuildContext context) {
    final isBidv = code == 'BIDV' || code == '970418';
    final label = isBidv
        ? 'BIDV'
        : (code.length > 4 ? code.substring(0, 4) : (code.isEmpty ? 'QR' : code));

    return Stack(
      alignment: Alignment.center,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: isBidv ? const Color(0xFF006B68) : AppColors.primary,
              letterSpacing: -0.3,
            ),
          ),
        ),
        if (isBidv)
          Positioned(
            top: 0,
            right: 0,
            child: Container(
              width: 7,
              height: 7,
              decoration: const BoxDecoration(
                color: Color(0xFFF5B700),
                shape: BoxShape.circle,
              ),
            ),
          ),
      ],
    );
  }
}

class _TransferInfoRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  final bool isProminent;
  final bool isMutedValue;
  final VoidCallback? onCopy;

  const _TransferInfoRow({
    required this.label,
    required this.value,
    this.valueColor,
    this.isProminent = false,
    this.isMutedValue = false,
    this.onCopy,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: (isProminent
                        ? theme.textTheme.titleMedium
                        : theme.textTheme.titleSmall)
                    ?.copyWith(
                      fontWeight: isMutedValue
                          ? FontWeight.w500
                          : (isProminent ? FontWeight.w800 : FontWeight.w700),
                      color: isMutedValue
                          ? AppColors.textMuted
                          : (valueColor ?? colorScheme.onSurface),
                      letterSpacing: isProminent ? 0.5 : 0,
                    ),
              ),
            ],
          ),
        ),
        if (onCopy != null) ...[
          const SizedBox(width: 12),
          _CopyActionChip(onTap: onCopy!),
        ],
      ],
    );
  }
}

class _CopyActionChip extends StatelessWidget {
  final VoidCallback onTap;

  const _CopyActionChip({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: Theme.of(context)
                .colorScheme
                .outlineVariant
                .withValues(alpha: 0.4),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.copy_rounded,
              size: 14,
              color: AppColors.primary,
            ),
            const SizedBox(width: 5),
            Text(
              'Sao chép',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: AppColors.primary,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AiryDivider extends StatelessWidget {
  const _AiryDivider();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Divider(
        height: 1,
        color: Theme.of(context)
            .colorScheme
            .outlineVariant
            .withValues(alpha: 0.25),
      ),
    );
  }
}
