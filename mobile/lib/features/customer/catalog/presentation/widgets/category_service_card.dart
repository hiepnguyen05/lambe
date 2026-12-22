import 'package:flutter/material.dart';

import 'package:mobile/core/theme/app_colors.dart';
import 'package:mobile/core/utils/currency_utils.dart';
import 'package:mobile/core/widgets/common/lambe_icon_widget.dart';
import 'package:mobile/core/widgets/feedback/app_press_scale.dart';

import '../../domain/entities/service_item_entity.dart';
import 'booking_selection_bottom_bar.dart';

/// Thẻ dịch vụ gọn thoáng cho màn hình Danh sách dịch vụ & Tìm kiếm.
/// Hỗ trợ chọn nhiều dịch vụ cùng danh mục qua nút `+` / `✓`.
class CategoryServiceCard extends StatelessWidget {
  final ServiceItemEntity service;
  final bool isSelected;
  final VoidCallback? onToggleSelect;
  final VoidCallback? onBookNow;
  final VoidCallback? onTap;

  const CategoryServiceCard({
    super.key,
    required this.service,
    this.isSelected = false,
    this.onToggleSelect,
    this.onBookNow,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final duration = service.defaultDurationMinutes > 0
        ? '${service.defaultDurationMinutes} phút'
        : '45 phút';
    final handleToggle = onToggleSelect ?? onBookNow;

    return AppPressScale(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFFF6FEFC)
              : AppColors.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isSelected
                ? AppColors.primaryContainer.withValues(alpha: 0.55)
                : AppColors.outlineVariant.withValues(alpha: 0.22),
            width: isSelected ? 1.4 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.025),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            onTap: onTap ?? handleToggle,
            borderRadius: BorderRadius.circular(18),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Icon dịch vụ bo góc 50x50
                  Container(
                    width: 50,
                    height: 50,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: AppColors.categoryIconBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.categoryIconBorder),
                    ),
                    child: Center(
                      child: LambeIconWidget(
                        iconStr: service.iconUrl?.isNotEmpty == true
                            ? service.iconUrl
                            : service.category.code,
                        size: 24,
                        imageSize: 50,
                        imageFit: BoxFit.cover,
                        color: AppColors.categoryIconFg,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),

                  // Thông tin dịch vụ: Tên, thời lượng + đánh giá, giá
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          service.name,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.onSurface,
                            height: 1.3,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Icon(
                              Icons.schedule_rounded,
                              size: 13,
                              color: AppColors.onSurfaceVariant,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              duration,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(width: 6),
                            const Text(
                              '•',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.outlineVariant,
                              ),
                            ),
                            const SizedBox(width: 6),
                            const Icon(
                              Icons.star_rounded,
                              size: 13,
                              color: AppColors.secondary,
                            ),
                            const SizedBox(width: 2),
                            if (service.rating != null &&
                                service.reviewCount > 0) ...[
                              Text(
                                service.rating!.toStringAsFixed(1),
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.secondary,
                                ),
                              ),
                              const SizedBox(width: 2),
                              Text(
                                '(${service.reviewCount})',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.outline,
                                ),
                              ),
                            ] else
                              const Flexible(
                                child: Text(
                                  'Chưa có đánh giá',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AppColors.outline,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            const Text(
                              'từ ',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppColors.outline,
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                            Flexible(
                              child: Text(
                                '${CurrencyUtils.vndDecimal.format(service.minPriceAmount)}đ',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.primaryContainer,
                                  letterSpacing: -0.2,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),

                  // Nút `+` / `✓` chọn dịch vụ
                  ServiceSelectToggleButton(
                    isSelected: isSelected,
                    onTap: handleToggle,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
