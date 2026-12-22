import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:mobile/core/constants/api_endpoints.dart';
import 'package:mobile/core/theme/app_colors.dart';
import 'package:mobile/core/widgets/common/order_countdown.dart';
import 'package:mobile/core/widgets/feedback/app_dialog.dart';

import '../../di/provider_income_providers.dart';
import '../../domain/entities/topup_response_entity.dart';
import '../../domain/sepay_checkout_url.dart';
import '../widgets/topup/qr_image_saver.dart';
import '../widgets/topup/sepay_payment_cards.dart';
import '../widgets/topup/sepay_payment_result_view.dart';
import '../widgets/topup/top_up_polling_mixin.dart';

class SepayPaymentScreen extends ConsumerStatefulWidget {
  final TopUpResponseEntity topUp;
  final String amountFormatted;

  const SepayPaymentScreen({
    super.key,
    required this.topUp,
    required this.amountFormatted,
  });

  @override
  ConsumerState<SepayPaymentScreen> createState() => _SepayPaymentScreenState();
}

class _SepayPaymentScreenState extends ConsumerState<SepayPaymentScreen>
    with WidgetsBindingObserver, TopUpPollingMixin<SepayPaymentScreen> {
  bool _isDownloadingQr = false;
  bool _isCancelling = false;
  bool _isRequesting = false;
  bool _isReporting = false;

  Future<void> _requestReconcile() async {
    if (_isRequesting || isCheckingTopUp || !currentTopUp.canReconcile) return;
    setState(() {
      _isRequesting = true;
      isCheckingTopUp = true;
    });
    try {
      final updated = await ref
          .read(providerWalletRepositoryProvider)
          .requestReconcile(currentTopUp.id);
      if (!mounted) return;
      setState(() => currentTopUp = updated);
      if (updated.isSucceeded) {
        ref.read(providerWalletNotifierProvider.notifier).loadWalletData();
      } else {
        _showToast('Đã tiếp nhận kiểm tra. Không chuyển lại tiền.');
        resumeTopUpPolling();
      }
      ref.invalidate(providerTopUpHistoryProvider);
    } catch (_) {
      if (mounted) {
        _showToast(
          'Chưa thể yêu cầu kiểm tra. Vui lòng thử lại.',
          isError: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isRequesting = false;
          isCheckingTopUp = false;
        });
      }
    }
  }

  Future<void> _reportIncident() async {
    if (_isReporting) return;
    String note = '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đã chuyển tiền nhưng chưa nhận được?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Chỉ gửi yêu cầu nếu bạn đã chuyển khoản. Hệ thống sẽ kiểm tra giao dịch; không chuyển tiền lần nữa.',
            ),
            const SizedBox(height: 12),
            TextField(
              maxLength: 500,
              maxLines: 3,
              onChanged: (value) => note = value,
              decoration: const InputDecoration(
                labelText: 'Ghi chú (không bắt buộc)',
                hintText: 'Mã giao dịch hoặc thời gian chuyển khoản. Không nhập PIN, OTP hay mật khẩu.',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Quay lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Gửi yêu cầu'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _isReporting = true);
    try {
      final incident = await ref
          .read(providerWalletRepositoryProvider)
          .reportIncident(
            currentTopUp.id,
            note: note.trim().isEmpty ? null : note.trim(),
          );
      if (!mounted) return;
      ref.invalidate(providerWalletIncidentsProvider);
      ref.invalidate(providerTopUpHistoryProvider);
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Yêu cầu hỗ trợ'),
          content: SelectableText(
            '${incident.label}\nMã hồ sơ: ${incident.id}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Đóng'),
            ),
          ],
        ),
      );
    } catch (_) {
      if (mounted) {
        _showToast('Không thể gửi yêu cầu. Vui lòng thử lại.', isError: true);
      }
    } finally {
      if (mounted) setState(() => _isReporting = false);
    }
  }

  Future<void> _openHostedCheckout() async {
    final uri = Uri.tryParse(currentTopUp.payUrl ?? '');
    if (uri == null ||
        !isTrustedSePayCheckout(
          uri,
          topUpId: currentTopUp.id,
          apiBaseUrl: ApiEndpoints.baseUrl,
          publicCheckoutOrigin: const String.fromEnvironment(
            'SEPAY_CHECKOUT_ORIGIN',
          ),
        )) {
      _showToast('Đường dẫn thanh toán chưa được xác thực.', isError: true);
      return;
    }
    try {
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
          mounted) {
        _showToast('Không thể mở trang thanh toán SePay.', isError: true);
      }
    } catch (_) {
      if (mounted) {
        _showToast('Không thể mở trang thanh toán SePay.', isError: true);
      }
    }
  }

  @override
  void initState() {
    super.initState();
    initTopUpPolling(widget.topUp);
  }

  @override
  void dispose() {
    disposeTopUpPolling();
    super.dispose();
  }

  void _showToast(String message, {bool isError = false}) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(
                isError
                    ? Icons.error_outline_rounded
                    : Icons.check_circle_rounded,
                color: Colors.white,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(message)),
            ],
          ),
          behavior: SnackBarBehavior.floating,
          backgroundColor: isError ? AppColors.error : AppColors.inverseSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  void _copyToClipboard(String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    HapticFeedback.lightImpact();
    _showToast('Đã sao chép $label');
  }

  Future<void> _downloadQrCode() async {
    final qrUrl = currentTopUp.bankTransfer?.qrCodeUrl;
    if (qrUrl == null || qrUrl.isEmpty || _isDownloadingQr) return;

    setState(() => _isDownloadingQr = true);
    final code = currentTopUp.bankTransfer?.transferContent.isNotEmpty == true
        ? currentTopUp.bankTransfer!.transferContent
        : currentTopUp.orderId;
    final outcome = await QrImageSaver.downloadAndSave(
      qrUrl,
      fileName: 'vietqr_$code.png',
    );
    if (!mounted) return;
    setState(() => _isDownloadingQr = false);

    switch (outcome) {
      case QrSaveOutcome.savedToGallery:
        HapticFeedback.mediumImpact();
        _showToast('Đã lưu mã QR vào thư viện ảnh');
      case QrSaveOutcome.shared:
        break;
      case QrSaveOutcome.failed:
        _showToast('Không thể tải mã QR. Vui lòng thử lại.', isError: true);
    }
  }

  Future<void> _confirmAndCancel() async {
    if (_isCancelling) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        return AlertDialog(
          title: const Text('Hủy giao dịch nạp tiền?'),
          content: const Text(
            'Giao dịch đang chờ sẽ bị hủy và bạn sẽ không thể dùng lại mã QR này để thanh toán.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Giữ lại'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.error,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                textStyle: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: const Text('Hủy giao dịch'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isCancelling = true);
    final cancelled = await ref
        .read(providerWalletNotifierProvider.notifier)
        .cancelTopUp(currentTopUp.id);
    if (!mounted) return;
    setState(() => _isCancelling = false);

    if (cancelled == null) {
      final errorMsg =
          ref.read(providerWalletNotifierProvider).error ??
          'Không thể hủy giao dịch. Vui lòng thử lại.';
      AppDialog.error(context, message: errorMsg);
      return;
    }

    setState(() {
      currentTopUp = cancelled;
    });
    if (cancelled.isSucceeded) {
      ref.read(providerWalletNotifierProvider.notifier).loadWalletData();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isPending =
        currentTopUp.isPending &&
        !currentTopUp.isVerifying &&
        !currentTopUp.needsReview;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        title: Text(
          isPending ? 'Chuyển khoản nạp tiền' : 'Kết quả giao dịch',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            color: colorScheme.onSurface,
          ),
        ),
        actions: [
          if (isPending)
            IconButton(
              icon: isCheckingTopUp
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.primary,
                      ),
                    )
                  : const Icon(Icons.refresh_rounded),
              tooltip: 'Cập nhật trạng thái',
              onPressed: (isCheckingTopUp || _isCancelling)
                  ? null
                  : () => checkTopUpStatus(),
            ),
        ],
      ),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        child: isPending
            ? _buildPendingBody(context)
            : SepayPaymentResultView(
                key: ValueKey(currentTopUp.status),
                topUp: currentTopUp,
                amountFormatted: widget.amountFormatted,
                onCopy: _copyToClipboard,
                onReturnToWallet: () => Navigator.of(context).pop(false),
                onCreateNewTopUp: () => Navigator.of(context).pop(true),
              ),
      ),
      bottomNavigationBar:
          currentTopUp.isSucceeded || currentTopUp.provider != 'SEPAY'
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (currentTopUp.isVerifying)
                      const Text(
                        'Đang đối soát với SePay. Không chuyển lại tiền.',
                      ),
                    if (!isPending && currentTopUp.canReconcile)
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed:
                              _isRequesting ||
                                  isCheckingTopUp ||
                                  currentTopUp.retryAfterSeconds > 0 &&
                                      currentTopUp.isVerifying
                              ? null
                              : _requestReconcile,
                          icon: const Icon(Icons.sync),
                          label: Text(
                            _isRequesting ? 'Đang gửi...' : 'Yêu cầu đối soát',
                          ),
                        ),
                      ),
                    TextButton(
                      onPressed: _isReporting ? null : _reportIncident,
                      child: Text(
                        _isReporting
                            ? 'Đang gửi...'
                            : 'Đã chuyển tiền nhưng chưa nhận được',
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildPendingBody(BuildContext context) {
    return SingleChildScrollView(
      key: const ValueKey('PENDING_PAYMENT'),
      padding: EdgeInsets.fromLTRB(
        18,
        18,
        18,
        MediaQuery.paddingOf(context).bottom + 28,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Unified QR + Amount + Synchronized Countdown + Download QR
          if (currentTopUp.expiresAt != null)
            OrderCountdown(
              deadline: currentTopUp.expiresAt!,
              onExpired: () => checkTopUpStatus(),
              builder: (context, remaining) => SepayQrCard(
                topUp: currentTopUp,
                amountFormatted: widget.amountFormatted,
                remainingTime: remaining,
                hasCountdown: true,
                isDownloadingQr: _isDownloadingQr,
                onRefreshQr: () => checkTopUpStatus(),
                onDownloadQr: _downloadQrCode,
                onCopy: _copyToClipboard,
              ),
            )
          else
            SepayQrCard(
              topUp: currentTopUp,
              amountFormatted: widget.amountFormatted,
              remainingTime: Duration.zero,
              hasCountdown: false,
              isDownloadingQr: _isDownloadingQr,
              onRefreshQr: () => checkTopUpStatus(),
              onDownloadQr: _downloadQrCode,
              onCopy: _copyToClipboard,
            ),
          const SizedBox(height: 18),
          if (currentTopUp.bankTransfer?.hasQr != true &&
              currentTopUp.payUrl?.isNotEmpty == true)
            OutlinedButton.icon(
              onPressed: _openHostedCheckout,
              icon: const Icon(Icons.open_in_new),
              label: const Text('Mở trang thanh toán SePay'),
            ),

          // Bank Logo + Beneficiary + Account Number + Transfer Content
          SepayBankInfoCard(
            topUp: currentTopUp,
            amountFormatted: widget.amountFormatted,
            onCopy: _copyToClipboard,
          ),
          const SizedBox(height: 24),

          // Inline bottom actions (scroll with content, not floating)
          _buildPendingActions(context),
        ],
      ),
    );
  }

  Widget _buildPendingActions(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      children: [
        Expanded(
          flex: 2,
          child: SizedBox(
            height: 48,
            child: OutlinedButton(
              onPressed: (_isCancelling || isCheckingTopUp)
                  ? null
                  : _confirmAndCancel,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.error,
                side: BorderSide(
                  color: AppColors.error.withValues(alpha: 0.35),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: _isCancelling
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.error,
                      ),
                    )
                  : const Text('Hủy giao dịch'),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 3,
          child: SizedBox(
            height: 48,
            child: ElevatedButton.icon(
              onPressed: (isCheckingTopUp || _isCancelling)
                  ? null
                  : currentTopUp.canReconcile
                  ? _requestReconcile
                  : () => checkTopUpStatus(),
              icon: isCheckingTopUp
                  ? const SizedBox(
                      width: 17,
                      height: 17,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.sync_rounded, size: 18),
              label: Text(
                isCheckingTopUp ? 'Đang kiểm tra...' : 'Kiểm tra giao dịch',
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
                elevation: 0,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
