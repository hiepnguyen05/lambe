import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:mobile/core/theme/app_colors.dart';
import 'package:mobile/core/widgets/feedback/app_press_scale.dart';

/// Thanh thao tác ở đáy màn hình Chi tiết dịch vụ.
/// - Khi chưa chọn dịch vụ nào: hiển thị gọn 2 nút viên thuốc tách biệt ("Thêm dịch vụ" & "Đặt lịch ngay").
/// - Khi đã có dịch vụ được chọn: mở thêm dải tóm tắt nhẹ phía trên để chạm xem/chỉnh sửa danh sách.
class ServiceDetailBottomBar extends StatelessWidget {
  final VoidCallback onSelectService;
  final VoidCallback? onToggleAdd;
  final VoidCallback? onOpenSelected;
  final int selectedCount;
  final int selectedDurationMinutes;
  final bool isAdded;
  final String buttonText;

  const ServiceDetailBottomBar({
    super.key,
    required this.onSelectService,
    this.onToggleAdd,
    this.onOpenSelected,
    this.selectedCount = 0,
    this.selectedDurationMinutes = 0,
    this.isAdded = false,
    this.buttonText = 'Đặt lịch ngay',
  });

  @override
  Widget build(BuildContext context) {
    final showSelectedSummary = selectedCount > 0 && onOpenSelected != null;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        border: Border(
          top: BorderSide(
            color: AppColors.outlineVariant.withValues(alpha: 0.28),
            width: 1,
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.onSurface.withValues(alpha: 0.06),
            blurRadius: 18,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              child: showSelectedSummary
                  ? _SelectedServicesSummaryStrip(
                      selectedCount: selectedCount,
                      totalDurationMinutes: selectedDurationMinutes,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        onOpenSelected!();
                      },
                    )
                  : const SizedBox.shrink(),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Row(
                children: [
                  if (onToggleAdd != null) ...[
                    Expanded(
                      flex: 10,
                      child: _ToggleAddServiceButton(
                        isAdded: isAdded,
                        onTap: () {
                          HapticFeedback.lightImpact();
                          onToggleAdd!();
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    flex: 12,
                    child: _PrimaryBookButton(
                      label: buttonText,
                      onTap: onSelectService,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SelectedServicesSummaryStrip extends StatelessWidget {
  final int selectedCount;
  final int totalDurationMinutes;
  final VoidCallback onTap;

  const _SelectedServicesSummaryStrip({
    required this.selectedCount,
    required this.totalDurationMinutes,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 14, 10),
              child: Row(
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      color: AppColors.primaryContainer,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '$selectedCount dịch vụ đã chọn',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.onSurface,
                            ),
                          ),
                          if (totalDurationMinutes > 0)
                            TextSpan(
                              text: ' · ~$totalDurationMinutes phút',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: AppColors.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Xem',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                      SizedBox(width: 2),
                      Icon(
                        Icons.keyboard_arrow_up_rounded,
                        size: 16,
                        color: AppColors.primary,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        const Divider(height: 1, color: Color(0xFFF1F5F9)),
      ],
    );
  }
}

class _ToggleAddServiceButton extends StatelessWidget {
  final bool isAdded;
  final VoidCallback onTap;

  const _ToggleAddServiceButton({
    required this.isAdded,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AppPressScale(
      pressedScale: 0.97,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        height: 48,
        decoration: BoxDecoration(
          color: isAdded
              ? AppColors.categoryIconBorder.withValues(alpha: 0.7)
              : AppColors.categoryIconBg,
          borderRadius: BorderRadius.circular(100),
          border: Border.all(
            color: isAdded
                ? AppColors.primaryContainer.withValues(alpha: 0.5)
                : AppColors.categoryIconBorder,
            width: 1.2,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(100),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(100),
            splashColor: AppColors.primaryContainer.withValues(alpha: 0.12),
            highlightColor: AppColors.primaryContainer.withValues(alpha: 0.06),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: ScaleTransition(
                        scale: Tween<double>(
                          begin: 0.92,
                          end: 1.0,
                        ).animate(animation),
                        child: child,
                      ),
                    ),
                    child: Row(
                      key: ValueKey(isAdded),
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isAdded ? Icons.check_rounded : Icons.add_rounded,
                          size: 19,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          isAdded ? 'Đã thêm' : 'Thêm dịch vụ',
                          maxLines: 1,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PrimaryBookButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _PrimaryBookButton({
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AppPressScale(
      pressedScale: 0.97,
      child: SizedBox(
        height: 48,
        child: FilledButton(
          onPressed: onTap,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primaryContainer,
            foregroundColor: AppColors.onPrimary,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(100),
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.1,
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(Icons.arrow_forward_rounded, size: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
