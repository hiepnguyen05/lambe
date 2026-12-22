import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mobile/core/theme/app_colors.dart';
import 'package:mobile/core/widgets/common/lambe_icon_widget.dart';

import '../../../domain/entities/service_item_entity.dart';
import '../../providers/selected_services_provider.dart';

/// Mở bottom sheet xem và chỉnh sửa danh sách dịch vụ đã chọn ngay từ trang Chi tiết dịch vụ.
/// Tự động cập nhật theo thời gian thực khi người dùng thêm hoặc gỡ dịch vụ.
Future<void> showServiceDetailBasketSheet(
  BuildContext context, {
  required ServiceItemEntity currentService,
  required Future<void> Function() onAddCurrentService,
  required ValueChanged<List<ServiceItemEntity>> onProceedBooking,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surfaceContainerLowest,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _ServiceDetailBasketSheet(
      currentService: currentService,
      onAddCurrentService: onAddCurrentService,
      onProceedBooking: onProceedBooking,
    ),
  );
}

class _ServiceDetailBasketSheet extends ConsumerWidget {
  final ServiceItemEntity currentService;
  final Future<void> Function() onAddCurrentService;
  final ValueChanged<List<ServiceItemEntity>> onProceedBooking;

  const _ServiceDetailBasketSheet({
    required this.currentService,
    required this.onAddCurrentService,
    required this.onProceedBooking,
  });

  int _durationOf(ServiceItemEntity item) =>
      item.defaultDurationMinutes > 0 ? item.defaultDurationMinutes : 45;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(selectedServicesProvider);
    final notifier = ref.read(selectedServicesProvider.notifier);

    final totalDuration = selected.fold<int>(
      0,
      (sum, item) => sum + _durationOf(item),
    );
    final categories = selected
        .map((s) => s.category.name)
        .where((name) => name.isNotEmpty)
        .toSet();
    final categoryLabel = categories.length > 1
        ? 'Nhiều danh mục'
        : (categories.firstOrNull ?? '');

    final isCurrentSelected = selected.any((s) => s.id == currentService.id);
    final canQuickAddCurrent =
        selected.isNotEmpty &&
        !isCurrentSelected &&
        notifier.isSameCategory(currentService) &&
        selected.length < kMaxSelectedServices;

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.72,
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
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          selected.isEmpty
                              ? 'Danh sách đặt lịch'
                              : 'Dịch vụ đã chọn (${selected.length}/$kMaxSelectedServices)',
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.onSurface,
                          ),
                        ),
                        if (selected.isNotEmpty &&
                            categoryLabel.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            'Danh mục: $categoryLabel • ~$totalDuration phút',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppColors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (selected.isNotEmpty)
                    TextButton(
                      onPressed: () => notifier.clear(),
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
                    )
                  else
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: AppColors.onSurfaceVariant,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ),
            const Divider(height: 1, color: Color(0xFFE2E8F0)),
            if (selected.isEmpty)
              _EmptySelectionBody(onAddCurrentService: onAddCurrentService)
            else ...[
              if (canQuickAddCurrent)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: _QuickAddCurrentBanner(
                    service: currentService,
                    onTap: onAddCurrentService,
                  ),
                ),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(20, 12, 16, 12),
                  itemCount: selected.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, index) {
                    final item = selected[index];
                    final isCurrent = item.id == currentService.id;
                    return _SelectedServiceSheetRow(
                      item: item,
                      durationMinutes: _durationOf(item),
                      isCurrentService: isCurrent,
                      onRemove: () => notifier.deselectById(item.id),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: SizedBox(
                  height: 48,
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () {
                      final snapshot = List<ServiceItemEntity>.from(selected);
                      Navigator.of(context).pop();
                      onProceedBooking(snapshot);
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primaryContainer,
                      foregroundColor: AppColors.onPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(100),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: Text(
                            selected.length > 1
                                ? 'Đặt lịch (${selected.length})'
                                : 'Đặt lịch ngay',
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
          ],
        ),
      ),
    );
  }
}

class _EmptySelectionBody extends StatelessWidget {
  final Future<void> Function() onAddCurrentService;

  const _EmptySelectionBody({required this.onAddCurrentService});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: AppColors.categoryIconBg,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.categoryIconBorder),
            ),
            child: const Icon(
              Icons.spa_outlined,
              size: 26,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Chưa có dịch vụ nào được chọn',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: AppColors.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Thêm nhiều dịch vụ cùng danh mục để đặt chung trong một lịch hẹn tiện lợi.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              height: 1.45,
              color: AppColors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 46,
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => onAddCurrentService(),
              icon: const Icon(Icons.add_rounded, size: 19),
              label: const Text(
                'Thêm dịch vụ này',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primaryContainer,
                foregroundColor: AppColors.onPrimary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(100),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickAddCurrentBanner extends StatelessWidget {
  final ServiceItemEntity service;
  final Future<void> Function() onTap;

  const _QuickAddCurrentBanner({required this.service, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.categoryIconBg,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: AppColors.primaryContainer.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.add_circle_rounded,
                size: 20,
                color: AppColors.primaryContainer,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Thêm "${service.name}" vào danh sách này',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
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

class _SelectedServiceSheetRow extends StatelessWidget {
  final ServiceItemEntity item;
  final int durationMinutes;
  final bool isCurrentService;
  final VoidCallback onRemove;

  const _SelectedServiceSheetRow({
    required this.item,
    required this.durationMinutes,
    required this.isCurrentService,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isCurrentService
            ? const Color(0xFFF6FEFC)
            : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isCurrentService
              ? AppColors.categoryIconBorder
              : const Color(0xFFE2E8F0),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: AppColors.categoryIconBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.categoryIconBorder),
            ),
            child: Center(
              child: LambeIconWidget(
                iconStr: item.iconUrl?.isNotEmpty == true
                    ? item.iconUrl
                    : item.category.code,
                size: 19,
                imageSize: 40,
                imageFit: BoxFit.cover,
                color: AppColors.categoryIconFg,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.onSurface,
                        ),
                      ),
                    ),
                    if (isCurrentService) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.categoryIconBorder,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'Đang xem',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  '~$durationMinutes phút',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          IconButton(
            onPressed: onRemove,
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
  }
}
