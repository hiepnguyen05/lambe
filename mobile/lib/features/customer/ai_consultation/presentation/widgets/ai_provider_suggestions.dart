import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:mobile/core/theme/app_colors.dart';
import 'package:mobile/core/utils/currency_utils.dart';

import '../../domain/entities/ai_consultation_entities.dart';

class AiProviderSuggestions extends StatelessWidget {
  final List<AiSuggestedProviderEntity> providers;
  final ValueChanged<AiSuggestedProviderEntity> onProviderSelected;
  final ValueChanged<AiSuggestedProviderEntity>? onBookProvider;

  const AiProviderSuggestions({
    super.key,
    required this.providers,
    required this.onProviderSelected,
    this.onBookProvider,
  });

  @override
  Widget build(BuildContext context) {
    if (providers.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Chuyên viên phù hợp',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          for (final provider in providers.take(3))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _ProviderCard(
                provider: provider,
                onProfile: () => onProviderSelected(provider),
                onBook:
                    provider.available &&
                        provider.serviceId?.isNotEmpty == true &&
                        onBookProvider != null
                    ? () => onBookProvider!(provider)
                    : null,
              ),
            ),
        ],
      ),
    );
  }
}

class _ProviderCard extends StatelessWidget {
  final AiSuggestedProviderEntity provider;
  final VoidCallback onProfile;
  final VoidCallback? onBook;

  const _ProviderCard({
    required this.provider,
    required this.onProfile,
    required this.onBook,
  });

  String _price(int amount) => '${CurrencyUtils.vndDecimal.format(amount)} đ';

  @override
  Widget build(BuildContext context) {
    final infoStyle = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: AppColors.onSurfaceVariant);
    final rating = provider.rating;
    final distance = provider.distanceKm;
    final facts = [
      if (rating != null && provider.reviewCount > 0)
        '${rating.toStringAsFixed(1)}/5 (${provider.reviewCount})',
      if (provider.experienceYears > 0)
        '${provider.experienceYears} năm kinh nghiệm',
      if (distance != null) '${distance.toStringAsFixed(1)} km',
      if (provider.durationMinutes > 0) '${provider.durationMinutes} phút',
    ];
    final travelFee = provider.estimatedTravelFeeAmount;
    final avatar = provider.avatarUrl;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: AppColors.outlineVariant.withValues(alpha: 0.5)),
    );

    return Material(
      color: AppColors.surface,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: AppColors.categoryIconBg,
                  foregroundImage: avatar == null || avatar.isEmpty
                      ? null
                      : CachedNetworkImageProvider(avatar, maxWidth: 128),
                  onForegroundImageError: avatar == null || avatar.isEmpty
                      ? null
                      : (_, _) {},
                  child: const Icon(
                    Icons.person_outline_rounded,
                    size: 19,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        provider.displayName,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      if (provider.serviceName.isNotEmpty)
                        Text(provider.serviceName, style: infoStyle),
                    ],
                  ),
                ),
              ],
            ),
            if (facts.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(facts.join(' · '), style: infoStyle),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  provider.priceAmount > 0
                      ? _price(provider.priceAmount)
                      : 'Xem giá trong hồ sơ',
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(color: AppColors.primary),
                ),
                Text(
                  travelFee == null
                      ? 'Phí đi lại tính khi đặt'
                      : 'Đi lại dự kiến ${_price(travelFee)}',
                  style: infoStyle,
                ),
              ],
            ),
            if (!provider.available) ...[
              const SizedBox(height: 4),
              Text('Không có lịch ở giờ đã chọn', style: infoStyle),
            ],
            Wrap(
              spacing: 8,
              alignment: WrapAlignment.end,
              children: [
                TextButton(
                  onPressed: onProfile,
                  child: const Text('Xem hồ sơ'),
                ),
                if (onBook != null)
                  FilledButton(
                    onPressed: onBook,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primaryContainer,
                      foregroundColor: AppColors.onPrimary,
                    ),
                    child: const Text('Chọn chuyên viên'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
