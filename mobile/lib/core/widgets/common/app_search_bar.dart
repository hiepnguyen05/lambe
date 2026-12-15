import 'package:flutter/material.dart';
import 'package:mobile/core/theme/app_colors.dart';

/// Thanh tìm kiếm chuẩn dùng chung toàn ứng dụng (chuẩn theo màn hình Trang chủ khách hàng).
class AppSearchBar extends StatelessWidget {
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final bool autofocus;
  final bool readOnly;
  final String hintText;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onTap;
  final VoidCallback? onClear;
  final VoidCallback? onFilterTap;
  final VoidCallback? onSubmitted;
  final bool hasActiveFilter;
  final TextInputAction textInputAction;
  final EdgeInsetsGeometry? margin;

  const AppSearchBar({
    super.key,
    this.controller,
    this.focusNode,
    this.autofocus = false,
    this.readOnly = false,
    this.hintText = 'Tìm dịch vụ, chuyên gia làm đẹp gần bạn...',
    this.onChanged,
    this.onTap,
    this.onClear,
    this.onFilterTap,
    this.onSubmitted,
    this.hasActiveFilter = false,
    this.textInputAction = TextInputAction.search,
    this.margin,
  });

  @override
  Widget build(BuildContext context) {
    final hasFilter = onFilterTap != null;
    final currentController = controller;

    return Container(
      height: 48,
      margin: margin,
      clipBehavior: Clip.antiAlias,
      padding: EdgeInsets.only(left: 16, right: hasFilter ? 6 : 12),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(9999),
        border: Border.all(
          color: AppColors.surfaceContainerHighest.withValues(alpha: 0.35),
          width: 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A0F766E),
            blurRadius: 12,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const Icon(
            Icons.search_rounded,
            color: AppColors.outline,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: currentController,
              focusNode: focusNode,
              autofocus: autofocus,
              readOnly: readOnly,
              onChanged: onChanged,
              onTap: onTap,
              onSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
              textInputAction: textInputAction,
              style: const TextStyle(
                fontSize: 13.5,
                color: AppColors.onSurface,
              ),
              decoration: InputDecoration(
                isDense: true,
                filled: false,
                fillColor: Colors.transparent,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                focusedErrorBorder: InputBorder.none,
                hintText: hintText,
                hintStyle: TextStyle(
                  color: AppColors.outline.withValues(alpha: 0.7),
                  fontSize: 13,
                ),
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          if (currentController != null)
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: currentController,
              builder: (context, value, _) {
                if (value.text.isEmpty) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: EdgeInsets.only(right: hasFilter ? 4 : 0),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () {
                        if (onClear != null) {
                          onClear!();
                        } else {
                          currentController.clear();
                          onChanged?.call('');
                        }
                      },
                      borderRadius: BorderRadius.circular(9999),
                      child: const Padding(
                        padding: EdgeInsets.all(6),
                        child: Icon(
                          Icons.cancel_rounded,
                          size: 18,
                          color: AppColors.outline,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          if (hasFilter)
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onFilterTap,
                borderRadius: BorderRadius.circular(9999),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: hasActiveFilter
                            ? AppColors.categoryIconBg
                            : AppColors.surfaceContainer,
                        shape: BoxShape.circle,
                        border: hasActiveFilter
                            ? Border.all(color: AppColors.categoryIconBorder)
                            : null,
                      ),
                      child: Icon(
                        Icons.tune_rounded,
                        color: hasActiveFilter
                            ? AppColors.categoryIconFg
                            : AppColors.onSurfaceVariant,
                        size: 18,
                      ),
                    ),
                    if (hasActiveFilter)
                      Positioned(
                        top: 0,
                        right: 0,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: AppColors.primaryContainer,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
