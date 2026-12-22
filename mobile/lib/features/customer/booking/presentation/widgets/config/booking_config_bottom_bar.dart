import 'package:flutter/material.dart';

import 'package:mobile/core/utils/currency_utils.dart';
import 'package:mobile/core/widgets/feedback/app_dialog.dart';

import '../../../domain/entities/booking_draft_entity.dart';

class BookingConfigBottomBar extends StatelessWidget {
  final BookingDraftEntity draft;
  final VoidCallback onContinue;
  final bool continueToQuote;
  final Map<String, int> durationOverrides;

  const BookingConfigBottomBar({
    super.key,
    required this.draft,
    required this.onContinue,
    this.continueToQuote = false,
    this.durationOverrides = const {},
  });

  @override
  Widget build(BuildContext context) {
    final isValid = draft.isConfigValid;
    final count = draft.selectedServices.length;
    final totalDuration = draft.selectedServices.fold<int>(
      0,
      (sum, service) =>
          sum +
          (durationOverrides[service.id] ?? service.defaultDurationMinutes),
    );
    final displayPrice = draft.providerPriceAmount ?? draft.estimatedPrice;
    final pricePrefix = draft.providerPriceAmount != null ? '' : 'từ ';

    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        MediaQuery.paddingOf(context).bottom + 12,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(
          top: BorderSide(color: Color(0xFFE2E8F0), width: 1),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Row(
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$count dịch vụ • ~$totalDuration phút',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '$pricePrefix${CurrencyUtils.vndDecimal.format(displayPrice)}đ',
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF0F766E),
                  letterSpacing: -0.3,
                ),
              ),
            ],
          ),
          const SizedBox(width: 14),
          Expanded(
            child: SizedBox(
              height: 48,
              child: ElevatedButton(
                onPressed: isValid
                    ? onContinue
                    : () => _showValidationFeedback(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: isValid
                      ? const Color(0xFF0F766E)
                      : const Color(0xFF94A3B8),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(100),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        continueToQuote ? 'Xem báo giá' : 'Chọn chuyên viên',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Icon(Icons.arrow_forward_rounded, size: 18),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showValidationFeedback(BuildContext context) {
    String message = 'Vui lòng hoàn thiện thông tin đặt lịch.';
    if (!draft.hasValidAddress) {
      message = 'Vui lòng chọn hoặc thêm địa chỉ đón chuyên viên.';
    } else if (draft.contactName.trim().length < 2) {
      message = 'Vui lòng nhập họ và tên người nhận (tối thiểu 2 ký tự).';
    } else if (!draft.hasValidContact) {
      message = 'Số điện thoại người nhận chưa đúng định dạng (10 số).';
    } else if (draft.bookingType == BookingType.asap &&
        draft.directProviderOnline == false) {
      message = 'Chuyên viên đã offline. Vui lòng chọn đặt lịch trước.';
    } else if (!draft.hasValidTime) {
      message = 'Thời gian hẹn phải từ 60 phút trở lên so với hiện tại.';
    }

    AppDialog.warning(
      context,
      title: 'Thông tin chưa đầy đủ',
      message: message,
    );
  }
}
