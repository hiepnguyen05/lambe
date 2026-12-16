import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mobile/core/theme/app_colors.dart';
import 'package:mobile/core/utils/currency_utils.dart';
import 'package:mobile/core/utils/uuid_utils.dart';
import 'package:mobile/core/widgets/feedback/app_dialog.dart';

import '../../../di/provider_income_providers.dart';
import '../../screens/sepay_payment_screen.dart';

class TopupBottomSheet extends ConsumerStatefulWidget {
  final String initialAmount;

  const TopupBottomSheet({super.key, this.initialAmount = '200.000'});

  @override
  ConsumerState<TopupBottomSheet> createState() => _TopupBottomSheetState();
}

class _TopupBottomSheetState extends ConsumerState<TopupBottomSheet> {
  static const _minAmount = 1000;
  static const _maxAmount = 50000000;
  static const _quickAmounts = [
    50000,
    100000,
    200000,
    500000,
    1000000,
    2000000,
  ];

  late final TextEditingController _controller;
  bool _isLoading = false;
  String? _validationError;
  String? _idempotencyKey;
  int? _idempotencyAmount;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialAmount);
    _controller.addListener(_handleAmountChanged);
  }

  @override
  void dispose() {
    _controller.removeListener(_handleAmountChanged);
    _controller.dispose();
    super.dispose();
  }

  int? _parseAmount(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (RegExp(r'[.,]\d{1,2}$').hasMatch(trimmed)) return null;
    final digitsOnly = trimmed.replaceAll('.', '').replaceAll(',', '');
    return int.tryParse(digitsOnly);
  }

  void _handleAmountChanged() {
    final raw = _controller.text.trim();
    String? nextError;
    if (raw.isNotEmpty) {
      if (RegExp(r'[.,]\d{1,2}$').hasMatch(raw)) {
        nextError =
            'Vui lòng nhập số tiền nguyên (VNĐ), không chứa phần thập phân.';
      } else {
        final parsed = _parseAmount(raw);
        if (parsed == null || parsed < _minAmount || parsed > _maxAmount) {
          nextError = 'Số tiền nạp phải từ 1.000 đ đến 50.000.000 đ.';
        }
      }
    }
    if (nextError != _validationError || mounted) {
      setState(() {
        _validationError = nextError;
      });
    }
  }

  void _setAmount(int amount) {
    final formatted = CurrencyUtils.vndDecimal.format(amount);
    HapticFeedback.selectionClick();
    _controller.value = TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }

  Future<void> _confirmTopup() async {
    if (_isLoading) return;
    final raw = _controller.text.trim();
    if (RegExp(r'[.,]\d{1,2}$').hasMatch(raw)) {
      AppDialog.warning(
        context,
        message:
            'Vui lòng nhập số tiền nguyên (VNĐ), không chứa phần thập phân.',
      );
      return;
    }

    final amountInt = _parseAmount(raw);
    if (amountInt == null || amountInt < _minAmount || amountInt > _maxAmount) {
      AppDialog.warning(
        context,
        message: 'Số tiền nạp phải từ 1.000 đ đến 50.000.000 đ.',
      );
      return;
    }

    setState(() => _isLoading = true);
    if (_idempotencyAmount != amountInt) {
      _idempotencyAmount = amountInt;
      _idempotencyKey = UuidUtils.generateV4();
    }

    final notifier = ref.read(providerWalletNotifierProvider.notifier);
    final topUp = await notifier.createSepayTopUp(
      amountInt.toDouble(),
      idempotencyKey: _idempotencyKey,
    );
    if (!mounted) return;
    setState(() => _isLoading = false);

    if (topUp == null ||
        (topUp.isPending &&
            topUp.payUrl?.isNotEmpty != true &&
            topUp.bankTransfer?.hasQr != true)) {
      _showErrorDialog();
      return;
    }

    final amountFormatted = CurrencyUtils.vndDecimal.format(amountInt);
    final navigator = Navigator.of(context);
    final parentContext = navigator.context;
    navigator.pop();
    final shouldCreateNew = await navigator.push<bool>(
      MaterialPageRoute(
        builder: (context) =>
            SepayPaymentScreen(topUp: topUp, amountFormatted: amountFormatted),
      ),
    );
    if (shouldCreateNew == true && parentContext.mounted) {
      showModalBottomSheet(
        context: parentContext,
        isScrollControlled: true,
        backgroundColor: Theme.of(parentContext)
            .colorScheme
            .surfaceContainerLowest,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (context) => TopupBottomSheet(initialAmount: amountFormatted),
      );
    }
  }

  void _showErrorDialog() {
    final errorMsg =
        ref.read(providerWalletNotifierProvider).error ??
        'Không thể tạo giao dịch. Vui lòng thử lại sau.';
    AppDialog.error(context, message: errorMsg);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final wallet = ref.watch(providerWalletNotifierProvider).wallet;
    final parsedAmount = _parseAmount(_controller.text);
    final isValidAmount =
        parsedAmount != null &&
        parsedAmount >= _minAmount &&
        parsedAmount <= _maxAmount &&
        _validationError == null;

    final currentBalance = (wallet?.availableAmount ?? 0).toInt();
    final projectedBalance =
        currentBalance + (isValidAmount ? parsedAmount : 0);

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.9,
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 12,
          bottom: MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Header
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: AppColors.categoryIconBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.categoryIconBorder),
                  ),
                  child: const Icon(
                    Icons.account_balance_wallet_rounded,
                    color: AppColors.primary,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Nạp tiền Ví nhận đơn',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Chuyển khoản VietQR 24/7, cộng tiền tự động',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: _isLoading
                      ? null
                      : () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, size: 20),
                  style: IconButton.styleFrom(
                    backgroundColor: colorScheme.surfaceContainerLow,
                    foregroundColor: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),

            if (wallet != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Số dư hiện tại',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${CurrencyUtils.vndDecimal.format(currentBalance)} đ',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: colorScheme.onSurface,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 18,
                      color: colorScheme.outline,
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            'Dự kiến sau nạp',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${CurrencyUtils.vndDecimal.format(projectedBalance)} đ',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 18),

            // Amount Input Label
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Số tiền muốn nạp',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: colorScheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '1.000 đ – 50.000.000 đ',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Amount Input Field
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: _validationError != null
                      ? colorScheme.error
                      : isValidAmount
                      ? AppColors.primary
                      : colorScheme.outlineVariant.withValues(alpha: 0.6),
                  width: _validationError != null || isValidAmount ? 1.5 : 1,
                ),
                boxShadow: [
                  if (isValidAmount)
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.08),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                ],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      enabled: !_isLoading,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[\d.]')),
                        _VndAmountInputFormatter(),
                      ],
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colorScheme.onSurface,
                        letterSpacing: -0.5,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Nhập số tiền',
                        hintStyle: theme.textTheme.titleLarge?.copyWith(
                          color: AppColors.textMuted.withValues(alpha: 0.5),
                          fontWeight: FontWeight.w600,
                        ),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(vertical: 8),
                      ),
                    ),
                  ),
                  if (_controller.text.isNotEmpty && !_isLoading)
                    IconButton(
                      onPressed: () {
                        _controller.clear();
                      },
                      icon: const Icon(Icons.cancel_rounded, size: 18),
                      color: AppColors.textMuted.withValues(alpha: 0.6),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                    ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.categoryIconBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'VNĐ',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            if (_validationError != null) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(
                    Icons.error_outline_rounded,
                    size: 14,
                    color: colorScheme.error,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _validationError!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.error,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ],

            const SizedBox(height: 16),

            // Quick amount grid (3x2)
            Text(
              'Chọn nhanh mệnh giá',
              style: theme.textTheme.labelMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _quickAmounts.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 2.55,
              ),
              itemBuilder: (context, index) {
                final amount = _quickAmounts[index];
                final isSelected = parsedAmount == amount;
                return _QuickAmountChip(
                  label: '${CurrencyUtils.vndDecimal.format(amount)} đ',
                  isSelected: isSelected,
                  onTap: _isLoading ? null : () => _setAmount(amount),
                );
              },
            ),

            const SizedBox(height: 18),

            // Payment method summary card
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.categoryIconBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.categoryIconBorder),
              ),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.categoryIconBorder),
                    ),
                    child: const Icon(
                      Icons.qr_code_2_rounded,
                      color: AppColors.primary,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Chuyển khoản nhanh VietQR 24/7',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Miễn phí giao dịch • Tự động cộng tiền vào ví',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.onPrimaryFixedVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.verified_rounded,
                    color: AppColors.primary,
                    size: 20,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // Primary CTA
            SizedBox(
              height: 52,
              child: ElevatedButton.icon(
                onPressed: (_isLoading || !isValidAmount)
                    ? null
                    : _confirmTopup,
                icon: _isLoading
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: colorScheme.onPrimary,
                        ),
                      )
                    : const Icon(Icons.qr_code_scanner_rounded, size: 20),
                label: Text(
                  _isLoading
                      ? 'Đang tạo mã thanh toán...'
                      : isValidAmount
                      ? 'Tiếp tục nạp ${CurrencyUtils.vndDecimal.format(parsedAmount)} đ'
                      : 'Tạo mã thanh toán',
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: colorScheme.onPrimary,
                  disabledBackgroundColor: colorScheme.surfaceContainerHigh,
                  disabledForegroundColor: AppColors.textMuted,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  textStyle: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  elevation: 0,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickAmountChip extends StatelessWidget {
  final String label;
  final bool isSelected;
  final VoidCallback? onTap;

  const _QuickAmountChip({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primary
              : colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected
                ? AppColors.primary
                : colorScheme.outlineVariant.withValues(alpha: 0.4),
          ),
        ),
        alignment: Alignment.center,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            style: theme.textTheme.labelMedium?.copyWith(
              color: isSelected ? colorScheme.onPrimary : colorScheme.onSurface,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

/// Formats integer VNĐ digits with '.' thousand separators as the user types,
/// while preserving pasted decimal strings (like "200000.00") so validation
/// catches them cleanly instead of multiplying by 100.
class _VndAmountInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final raw = newValue.text;
    if (raw.isEmpty) return newValue;

    // Leave decimal pastes untouched so validation shows the clear warning.
    if (RegExp(r'\.\d{1,2}$').hasMatch(raw) &&
        raw.length - oldValue.text.length > 1) {
      return newValue;
    }

    final digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) {
      return const TextEditingValue(text: '');
    }

    // Cap to 9 digits (up to 999.999.999)
    final clamped = digits.length > 9 ? digits.substring(0, 9) : digits;
    final parsed = int.tryParse(clamped);
    if (parsed == null) return oldValue;

    final formatted = CurrencyUtils.vndDecimal.format(parsed);
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}
