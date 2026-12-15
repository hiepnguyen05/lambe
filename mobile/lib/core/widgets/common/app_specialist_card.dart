import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'package:mobile/core/theme/app_colors.dart';
import 'package:mobile/core/utils/currency_utils.dart';
import 'package:mobile/core/utils/date_formatters.dart';

class AppSpecialistCard extends StatelessWidget {
  static final _currency = CurrencyUtils.vndDecimal;

  final String id;
  final String name;
  final String specialty;
  final String avatarUrl;
  final double? rating;
  final String distance;
  final int startingPrice;
  final String? priceSuffix;
  final bool isOnline;
  final bool isSelected;
  final String actionText;
  final bool isActionSelected;
  final bool isActionDisabled;
  final String? disabledActionText;
  final VoidCallback? onBookTap;
  final VoidCallback? onCardTap;
  final VoidCallback? onChatTap;
  final Widget? bottomContent;
  final EdgeInsetsGeometry? margin;

  const AppSpecialistCard({
    super.key,
    required this.id,
    required this.name,
    required this.specialty,
    required this.avatarUrl,
    required this.rating,
    this.distance = '',
    this.startingPrice = 0,
    this.priceSuffix,
    this.isOnline = true,
    this.isSelected = false,
    this.actionText = 'Đặt lịch',
    this.isActionSelected = false,
    this.isActionDisabled = false,
    this.disabledActionText,
    this.onBookTap,
    this.onCardTap,
    this.onChatTap,
    this.bottomContent,
    this.margin,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isSelected
              ? AppColors.primaryContainer
              : AppColors.outlineVariant.withValues(alpha: 0.35),
          width: isSelected ? 1.8 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.onSurface.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onCardTap ?? (isActionDisabled ? null : onBookTap),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: _content(),
          ),
        ),
      ),
    );
  }

  Widget _content() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _Avatar(name: name, url: avatarUrl, isOnline: isOnline),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _NameAndRatingRow(
                    name: name,
                    rating: rating,
                  ),
                  if (specialty.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      specialty,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 4),
                  _priceAndDistanceRow(),
                ],
              ),
            ),
            const SizedBox(width: 10),
            _stackedActions(),
          ],
        ),
        if (bottomContent != null) ...[
          const SizedBox(height: 8),
          bottomContent!,
        ],
      ],
    );
  }

  Widget _stackedActions() {
    final buttonStyle = FilledButton.styleFrom(
      backgroundColor: isActionSelected
          ? AppColors.primaryContainer
          : AppColors.primary,
      foregroundColor: AppColors.onPrimary,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      minimumSize: Size.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(100),
      ),
    );

    final action = SizedBox(
      height: 30,
      child: isActionDisabled
          ? Container(
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: AppColors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(100),
                border: Border.all(
                  color: AppColors.outlineVariant.withValues(alpha: 0.4),
                ),
              ),
              child: Text(
                disabledActionText ?? 'Bận lịch',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            )
          : isActionSelected
          ? FilledButton.icon(
              onPressed: onBookTap ?? onCardTap,
              icon: const Icon(Icons.check_rounded, size: 13),
              label: Text(
                actionText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: buttonStyle,
            )
          : FilledButton(
              onPressed: onBookTap ?? onCardTap,
              style: buttonStyle,
              child: Text(
                actionText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
    );

    return SizedBox(
      width: 86,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          action,
          if (onChatTap != null) ...[
            const SizedBox(height: 6),
            SizedBox(
              height: 28,
              child: OutlinedButton.icon(
                onPressed: onChatTap,
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 13),
                label: const Text(
                  'Chat',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.categoryIconFg,
                  backgroundColor: AppColors.categoryIconBg,
                  side: const BorderSide(color: AppColors.categoryIconBorder),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(100),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _priceAndDistanceRow() {
    return Wrap(
      spacing: 6,
      runSpacing: 2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _priceOrStatus(),
        if (distance.isNotEmpty)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.location_on_outlined,
                size: 12.5,
                color: AppColors.onSurfaceVariant,
              ),
              const SizedBox(width: 2),
              Flexible(
                child: Text(
                  distance,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _priceOrStatus() {
    if (startingPrice > 0) {
      return Wrap(
        spacing: 3,
        runSpacing: 2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            'Giá từ ${_currency.format(startingPrice)} đ',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: AppColors.primary,
            ),
          ),
          if (priceSuffix != null)
            Text(
              priceSuffix!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w500,
                color: AppColors.onSurfaceVariant,
              ),
            ),
        ],
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isOnline ? AppColors.activeEmerald : AppColors.outline,
          ),
        ),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            isOnline ? 'Đang sẵn sàng' : 'Tạm ngoại tuyến',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: isOnline
                  ? AppColors.activeEmerald
                  : AppColors.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }

  static String formatSpecialty(String badge, int years, String yearLabel) {
    final parts = [
      if (badge.isNotEmpty) badge,
      if (years > 0) '$years $yearLabel',
    ];
    return parts.isEmpty ? 'Chuyên viên làm đẹp' : parts.join(' • ');
  }
}

class _Avatar extends StatelessWidget {
  final String name;
  final String url;
  final bool isOnline;

  const _Avatar({
    required this.name,
    required this.url,
    required this.isOnline,
  });

  @override
  Widget build(BuildContext context) {
    final fallback = Center(
      child: Text(
        name.isEmpty ? '?' : name[0].toUpperCase(),
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
          color: AppColors.primary,
        ),
      ),
    );
    return Stack(
      children: [
        Container(
          width: 54,
          height: 54,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.surfaceContainerLow,
            border: Border.all(
              color: AppColors.outlineVariant.withValues(alpha: 0.35),
            ),
          ),
          child: ClipOval(
            child: url.isEmpty
                ? fallback
                : CachedNetworkImage(
                    imageUrl: url,
                    width: 54,
                    height: 54,
                    memCacheWidth: 162,
                    fit: BoxFit.cover,
                    alignment: Alignment.topCenter,
                    errorWidget: (_, _, _) => fallback,
                  ),
          ),
        ),
        Positioned(
          right: 1,
          bottom: 1,
          child: Container(
            width: 13,
            height: 13,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isOnline
                  ? AppColors.activeEmerald
                  : AppColors.outlineVariant,
              border: Border.all(
                color: AppColors.surfaceContainerLowest,
                width: 2,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _NameAndRatingRow extends StatelessWidget {
  final String name;
  final double? rating;

  const _NameAndRatingRow({
    required this.name,
    required this.rating,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Flexible(
          flex: 3,
          fit: FlexFit.loose,
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 14.5,
              color: AppColors.onSurface,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          flex: 2,
          fit: FlexFit.loose,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.star_rounded,
                size: 14,
                color: Color(0xFFEAB308),
              ),
              const SizedBox(width: 2),
              Flexible(
                child: Text(
                  rating?.toStringAsFixed(1) ?? 'Chưa có đánh giá',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: rating != null
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: rating != null
                        ? AppColors.onSurface
                        : AppColors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class SpecialistSuggestedSlots extends StatelessWidget {
  final List<DateTime> slots;
  final ValueChanged<DateTime> onSelect;

  const SpecialistSuggestedSlots({
    super.key,
    required this.slots,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Giờ trống gợi ý (bấm để chọn lại):',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 3),
            Wrap(
              spacing: 6,
              children: slots
                  .take(3)
                  .map(
                    (slot) => ActionChip(
                      label: Text(AppDateFormats.hmSpaceDm.format(slot)),
                      onPressed: () => onSelect(slot),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  )
                  .toList(),
            ),
          ],
        ),
      ),
    );
  }
}
