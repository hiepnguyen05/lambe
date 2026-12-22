import 'package:flutter/material.dart';

import 'package:mobile/core/theme/app_colors.dart';
import 'package:mobile/core/utils/currency_utils.dart';

/// Mô hình nhẹ dùng chung cho thanh giỏ dịch vụ đã chọn ở cả Danh mục và Hồ sơ đối tác.
class SelectedBookingPreviewItem {
  final String id;
  final String name;
  final int priceAmount;
  final int durationMinutes;
  final String categoryName;

  const SelectedBookingPreviewItem({
    required this.id,
    required this.name,
    required this.priceAmount,
    required this.durationMinutes,
    required this.categoryName,
  });
}

/// Hộp thoại xác nhận khi người dùng bấm `+` vào dịch vụ thuộc danh mục khác.
Future<bool> showCategoryConflictDialog(
  BuildContext context, {
  required String currentCategoryName,
  required String nextCategoryName,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      contentPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      title: const Text(
        'Đổi danh mục đặt lịch?',
        style: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: AppColors.onSurface,
        ),
      ),
      content: Text(
        'Khi chưa chọn thợ, bạn chỉ có thể chọn dịch vụ trong cùng một danh mục. '
        'Bạn đang chọn dịch vụ thuộc "$currentCategoryName". '
        'Chuyển sang "$nextCategoryName" và tạo danh sách mới?',
        style: const TextStyle(
          fontSize: 13.5,
          height: 1.5,
          color: AppColors.onSurfaceVariant,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          style: TextButton.styleFrom(
            foregroundColor: AppColors.onSurfaceVariant,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          ),
          child: const Text(
            'Giữ danh sách cũ',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(100),
            ),
          ),
          child: const Text(
            'Chuyển danh mục',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
  return result == true;
}

/// Nút tròn/bo góc `+` (chưa chọn) hoặc `✓` (đã chọn) dùng thống nhất trên thẻ dịch vụ.
class ServiceSelectToggleButton extends StatelessWidget {
  final bool isSelected;
  final VoidCallback? onTap;
  final String? tooltip;

  const ServiceSelectToggleButton({
    super.key,
    required this.isSelected,
    this.onTap,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip ?? (isSelected ? 'Bỏ chọn dịch vụ' : 'Thêm dịch vụ'),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(100),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: isSelected
                  ? AppColors.primaryContainer
                  : AppColors.categoryIconBg,
              shape: BoxShape.circle,
              border: Border.all(
                color: isSelected
                    ? AppColors.primaryContainer
                    : AppColors.primaryContainer.withValues(alpha: 0.35),
                width: 1.4,
              ),
              boxShadow: isSelected
                  ? [
                      BoxShadow(
                        color: AppColors.primaryContainer.withValues(
                          alpha: 0.25,
                        ),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 160),
              transitionBuilder: (child, anim) =>
                  ScaleTransition(scale: anim, child: child),
              child: Icon(
                isSelected ? Icons.check_rounded : Icons.add_rounded,
                key: ValueKey(isSelected),
                size: 20,
                color: isSelected ? Colors.white : AppColors.primary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Thanh tóm tắt giỏ dịch vụ nổi ở đáy màn hình, mở sheet xem/gỡ nhanh khi chạm vào phần tóm tắt.
class BookingSelectionBottomBar extends StatelessWidget {
  final List<SelectedBookingPreviewItem> items;
  final String pricePrefix;
  final bool showPrice;
  final String ctaLabel;
  final bool isLoading;
  final VoidCallback onContinue;
  final ValueChanged<String> onRemoveItem;
  final VoidCallback onClearAll;

  const BookingSelectionBottomBar({
    super.key,
    required this.items,
    this.pricePrefix = 'từ ',
    this.showPrice = true,
    this.ctaLabel = 'Đặt lịch',
    this.isLoading = false,
    required this.onContinue,
    required this.onRemoveItem,
    required this.onClearAll,
  });

  int get _totalPrice =>
      items.fold<int>(0, (sum, item) => sum + item.priceAmount);

  int get _totalDuration =>
      items.fold<int>(0, (sum, item) => sum + item.durationMinutes);

  void _openPreviewSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        final categories = items
            .map((item) => item.categoryName)
            .where((name) => name.isNotEmpty)
            .toSet();
        final categoryName = categories.length > 1
            ? 'Nhiều danh mục'
            : (categories.firstOrNull ?? '');
        return SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.7,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 10),
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.outlineVariant.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(100),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 12, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Dịch vụ đã chọn (${items.length}/10)',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: AppColors.onSurface,
                              ),
                            ),
                            if (categoryName.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                '${categories.length > 1 ? categoryName : 'Danh mục: $categoryName'} • ~$_totalDuration phút',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: AppColors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          onClearAll();
                        },
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.error,
                        ),
                        child: const Text(
                          'Xóa hết',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: Color(0xFFE2E8F0)),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(20, 12, 16, 12),
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, index) {
                      final item = items[index];
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.onSurface,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    showPrice
                                        ? '${item.durationMinutes} phút • $pricePrefix${CurrencyUtils.vndDecimal.format(item.priceAmount)}đ'
                                        : '~${item.durationMinutes} phút',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.onSurfaceVariant,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              onPressed: () {
                                Navigator.of(sheetContext).pop();
                                onRemoveItem(item.id);
                              },
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: AppColors.onSurfaceVariant,
                              ),
                              tooltip: 'Xóa dịch vụ',
                              visualDensity: VisualDensity.compact,
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  child: SizedBox(
                    height: 48,
                    child: FilledButton(
                      onPressed: isLoading
                          ? null
                          : () {
                              Navigator.of(sheetContext).pop();
                              onContinue();
                            },
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primaryContainer,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(100),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            showPrice
                                ? '$ctaLabel • $pricePrefix${CurrencyUtils.vndDecimal.format(_totalPrice)}đ'
                                : (items.length > 1
                                      ? '$ctaLabel (${items.length})'
                                      : ctaLabel),
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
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
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const SizedBox.shrink();
    }

    final categories = items
        .map((item) => item.categoryName)
        .where((name) => name.isNotEmpty)
        .toSet();
    final categoryLabel = categories.length > 1
        ? 'Nhiều danh mục'
        : (categories.firstOrNull ?? '');

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(
          top: BorderSide(
            color: AppColors.outlineVariant.withValues(alpha: 0.35),
            width: 1,
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0B1C30).withValues(alpha: 0.08),
            blurRadius: 18,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Row(
            children: [
              // Khu vực tóm tắt giỏ (chạm để mở danh sách dịch vụ đã chọn)
              Expanded(
                child: InkWell(
                  onTap: () => _openPreviewSheet(context),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2.5,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.categoryIconBg,
                                borderRadius: BorderRadius.circular(100),
                                border: Border.all(
                                  color: AppColors.categoryIconBorder,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '${items.length} dịch vụ',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                  const SizedBox(width: 2),
                                  const Icon(
                                    Icons.keyboard_arrow_up_rounded,
                                    size: 14,
                                    color: AppColors.primary,
                                  ),
                                ],
                              ),
                            ),
                            if (showPrice) ...[
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  '~$_totalDuration phút',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.onSurfaceVariant,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 5),
                        if (showPrice)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              if (pricePrefix.isNotEmpty)
                                Text(
                                  pricePrefix,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.outline,
                                  ),
                                ),
                              Flexible(
                                child: Text(
                                  '${CurrencyUtils.vndDecimal.format(_totalPrice)}đ',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.primaryContainer,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                              ),
                            ],
                          )
                        else
                          Text(
                            categoryLabel.isNotEmpty
                                ? '$categoryLabel • ~$_totalDuration phút'
                                : '~$_totalDuration phút',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppColors.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),

              // Nút CTA chính
              SizedBox(
                height: 46,
                child: FilledButton(
                  onPressed: isLoading ? null : onContinue,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primaryContainer,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(100),
                    ),
                  ),
                  child: isLoading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              ctaLabel,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 6),
                            const Icon(Icons.arrow_forward_rounded, size: 17),
                          ],
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
