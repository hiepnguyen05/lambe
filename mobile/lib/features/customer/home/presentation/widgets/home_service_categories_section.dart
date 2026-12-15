import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mobile/core/theme/app_breakpoints.dart';
import 'package:mobile/core/theme/app_colors.dart';
import 'package:mobile/core/widgets/feedback/app_press_scale.dart';
import 'package:mobile/core/widgets/common/lambe_icon_widget.dart';

import '../providers/home_categories_provider.dart';

class HomeServiceCategoriesSection extends ConsumerWidget {
  final VoidCallback? onSeeAllTap;
  final ValueChanged<HomeCategoryItem>? onCategoryTap;

  const HomeServiceCategoriesSection({
    super.key,
    this.onSeeAllTap,
    this.onCategoryTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categoriesAsync = ref.watch(homeCategoriesProvider);
    final loadedCategories = categoriesAsync.valueOrNull;
    final columns = AppBreakpoints.categoryColumns(
      MediaQuery.sizeOf(context).width,
      largeText: MediaQuery.textScalerOf(context).scale(16) > 21,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Section Header
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 4,
            children: [
              const Text(
                'Dịch vụ tại nhà',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: AppColors.onSurface,
                ),
              ),
              if (loadedCategories != null && loadedCategories.isNotEmpty)
                InkWell(
                  onTap: onSeeAllTap,
                  borderRadius: BorderRadius.circular(6),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    child: Text(
                      'Tất cả ${loadedCategories.length} dịch vụ',
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w600,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          child: categoriesAsync.when(
            loading: () => _buildLoadingPlaceholderGrid(columns),
            error: (_, _) => _buildErrorState(ref),
            data: (allCategories) {
              if (allCategories.isEmpty) {
                return _buildEmptyState();
              }
              final categories = allCategories.take(8).toList();
              return _buildRowsGrid(
                key: ValueKey('categories_${categories.length}_$columns'),
                columns: columns,
                itemCount: categories.length,
                itemBuilder: (index) => _buildCategoryTile(categories[index]),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildRowsGrid({
    required Key key,
    required int columns,
    required int itemCount,
    required Widget Function(int index) itemBuilder,
  }) {
    final rowCount = (itemCount + columns - 1) ~/ columns;
    return Column(
      key: key,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (int row = 0; row < rowCount; row++) ...[
          if (row > 0) const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (int col = 0; col < columns; col++) ...[
                if (col > 0) const SizedBox(width: 8),
                Expanded(
                  child: row * columns + col < itemCount
                      ? itemBuilder(row * columns + col)
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildCategoryTile(HomeCategoryItem cat) {
    return AppPressScale(
      child: InkWell(
        onTap: () => onCategoryTap?.call(cat),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 50,
                height: 50,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: AppColors.categoryIconBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.categoryIconBorder),
                ),
                child: Center(
                  child: LambeIconWidget(
                    iconStr: cat.iconUrl,
                    size: 24,
                    imageSize: 50,
                    imageFit: BoxFit.cover,
                    color: AppColors.categoryIconFg,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                cat.name,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.onSurface,
                  height: 1.25,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingPlaceholderGrid(int columns) {
    return _buildRowsGrid(
      key: ValueKey('categories_loading_$columns'),
      columns: columns,
      itemCount: 4,
      itemBuilder: (_) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            width: 52,
            height: 10,
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Container(
      key: const ValueKey('categories_empty'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      child: const Text(
        'Hiện chưa có danh mục dịch vụ nào.',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 13, color: AppColors.textMuted),
      ),
    );
  }

  Widget _buildErrorState(WidgetRef ref) {
    return Container(
      key: const ValueKey('categories_error'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'Không tải được danh mục dịch vụ.',
              style: TextStyle(fontSize: 13, color: AppColors.textMuted),
            ),
          ),
          TextButton(
            onPressed: () => ref.invalidate(homeCategoriesProvider),
            child: const Text('Thử lại'),
          ),
        ],
      ),
    );
  }
}
