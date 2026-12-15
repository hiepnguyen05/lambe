import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
  late TextEditingController _controller;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialAmount);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _setAmount(String amount) {
    setState(() {
      _controller.text = amount;
    });
  }

  void _confirmTopup() async {
    final raw = _controller.text.trim();
    // Chặn lỗi dán số thập phân (ví dụ "200000.00" -> bị nhân 100 thành 20.000.000đ).
    if (RegExp(r'[.,]\d{1,2}$').hasMatch(raw)) {
      AppDialog.warning(
        context,
        message: 'Vui lòng nhập số tiền nguyên (VNĐ), không chứa phần thập phân.',
      );
      return;
    }
    final amountStr = raw.replaceAll('.', '').replaceAll(',', '');
    final amountInt = int.tryParse(amountStr);
    final amount = amountInt?.toDouble();

    // Quy chuẩn tailieuUI: 1.000 đến 50.000.000 VND
    if (amount == null || amount < 1000 || amount > 50000000) {
      AppDialog.warning(
        context,
        message: 'Số tiền nạp phải từ 1.000 đ đến 50.000.000 đ.',
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    final notifier = ref.read(providerWalletNotifierProvider.notifier);

    final topUp = await notifier.createSepayTopUp(amount);
    if (!mounted) return;
    setState(() => _isLoading = false);

    if (topUp == null || topUp.payUrl?.isNotEmpty != true) {
      _showErrorDialog();
      return;
    }

    final amountFormatted = _controller.text;
    final navigator = Navigator.of(context);
    navigator.pop();
    navigator.push(
      MaterialPageRoute(
        builder: (context) => SepayPaymentScreen(
          topUp: topUp,
          amountFormatted: amountFormatted,
        ),
      ),
    );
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

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.only(
          left: 24,
          right: 24,
          top: 24,
          bottom: MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: colorScheme.primary.withAlpha(25),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.account_balance_wallet_outlined,
                          color: colorScheme.primary,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Nạp tiền Ví nhận đơn',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close),
                style: IconButton.styleFrom(
                  backgroundColor: colorScheme.surfaceContainer,
                  foregroundColor: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          Text(
            'Số tiền muốn nạp (VNĐ)',
            style: theme.textTheme.labelMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),

          Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[\d.]')),
                    ],
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onSurface,
                    ),
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
                Text(
                  'đ',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: colorScheme.primary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Nút chọn nhanh mệnh giá
          Row(
            children: [
              Expanded(child: _buildQuickButton('100.000', context)),
              const SizedBox(width: 8),
              Expanded(
                child: _buildQuickButton('200.000', context, isPrimary: true),
              ),
              const SizedBox(width: 8),
              Expanded(child: _buildQuickButton('500.000', context)),
            ],
          ),
          const SizedBox(height: 20),

          ElevatedButton.icon(
            onPressed: _isLoading ? null : _confirmTopup,
            icon: _isLoading
                ? SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: colorScheme.onPrimary,
                    ),
                  )
                : const Icon(Icons.lock_outline, size: 20),
            label: Text(
              _isLoading
                  ? 'Đang kết nối cổng thanh toán...'
                  : 'TIẾP TỤC VỚI SEPAY',
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: colorScheme.primary,
              foregroundColor: colorScheme.onPrimary,
              padding: const EdgeInsets.symmetric(vertical: 14),
              textStyle: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
              elevation: 0,
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _buildQuickButton(
    String label,
    BuildContext context, {
    bool isPrimary = false,
  }) {
    final colorScheme = Theme.of(context).colorScheme;

    return InkWell(
      onTap: () => _setAmount(label),
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: isPrimary
              ? colorScheme.primary
              : colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(4),
        ),
        alignment: Alignment.center,
        child: Text(
          '$label đ',
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: isPrimary
                ? colorScheme.onPrimary
                : colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}
