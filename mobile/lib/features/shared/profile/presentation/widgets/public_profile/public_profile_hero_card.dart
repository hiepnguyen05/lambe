import 'package:flutter/material.dart';

import 'package:mobile/core/theme/app_colors.dart';
import 'package:mobile/core/utils/share_utils.dart';
import 'package:mobile/core/widgets/common/app_cached_image.dart';
import 'package:mobile/core/widgets/feedback/app_dialog.dart';
import 'package:mobile/features/shared/profile/domain/entities/partner_public_profile_entity.dart';

class PublicProfileHeroCard extends StatelessWidget {
  final PartnerPublicProfileEntity profile;
  final bool isFavorite;
  final VoidCallback? onChatTap;
  final VoidCallback? onFavoriteTap;

  const PublicProfileHeroCard({
    super.key,
    required this.profile,
    this.isFavorite = false,
    this.onChatTap,
    this.onFavoriteTap,
  });

  Future<void> _handleShare(BuildContext context) async {
    await shareAppLink(
      context,
      title: 'Hồ sơ chuyên viên ${profile.displayName} trên Lambe',
      link: 'lambe://app/providers/${profile.id}/public',
      copiedMessage: 'Đã sao chép liên kết hồ sơ!',
    );
  }

  @override
  Widget build(BuildContext context) {
    final specialtyText = profile.categories.isNotEmpty
        ? '${profile.categories.join(' • ')} • ${profile.experienceYears} năm kinh nghiệm'
        : '${profile.experienceYears} năm kinh nghiệm';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.25),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.025),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Identity row: Avatar + Name, Specialty, Service Area
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.surfaceContainer,
                      border: Border.all(
                        color: AppColors.outlineVariant.withValues(alpha: 0.3),
                      ),
                    ),
                    child: ClipOval(
                      child:
                          profile.avatarUrl != null &&
                              profile.avatarUrl!.isNotEmpty
                          ? AppCachedImage.avatar(
                              imageUrl: profile.avatarUrl,
                              size: 72,
                              errorWidget: _buildAvatarFallback(
                                profile.displayName,
                              ),
                            )
                          : _buildAvatarFallback(profile.displayName),
                    ),
                  ),
                  if (profile.isVerified)
                    Positioned(
                      bottom: -1,
                      right: -1,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.surfaceContainerLowest,
                            width: 2,
                          ),
                        ),
                        child: const Icon(
                          Icons.verified_rounded,
                          color: Colors.white,
                          size: 13,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.displayName,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: AppColors.onSurface,
                        letterSpacing: -0.3,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      specialtyText,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.onSurfaceVariant,
                        height: 1.3,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        const Icon(
                          Icons.location_on_outlined,
                          size: 14,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 3),
                        Expanded(
                          child: Text(
                            '${profile.serviceAreaName} (${profile.serviceRadiusKm} km)',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          // Compact Performance Stats Strip (4 columns)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _buildStatItem(
                    label: 'Đánh giá',
                    value: profile.rating != null
                        ? profile.rating!.toStringAsFixed(1)
                        : '--',
                    unit: profile.rating != null ? '★' : null,
                    subText: profile.reviewCount > 0
                        ? '(${profile.reviewCount})'
                        : null,
                    valueColor: const Color(0xFFD97706),
                  ),
                ),
                _buildStatDivider(),
                Expanded(
                  child: _buildStatItem(
                    label: 'Đơn xong',
                    value: profile.completedOrdersCount > 0
                        ? '${profile.completedOrdersCount}+'
                        : '0',
                  ),
                ),
                _buildStatDivider(),
                Expanded(
                  child: _buildStatItem(
                    label: 'Nhận đơn',
                    value: profile.acceptanceRate != null
                        ? '${profile.acceptanceRate!.toStringAsFixed(0)}%'
                        : '--',
                  ),
                ),
                _buildStatDivider(),
                Expanded(
                  child: _buildStatItem(
                    label: 'Đúng giờ',
                    value: profile.onTimeRate != null
                        ? '${profile.onTimeRate!.toStringAsFixed(0)}%'
                        : '--',
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Quick Actions Row: Nhắn tin | Yêu thích | Chia sẻ
          Row(
            children: [
              Expanded(
                child: _ActionPillButton(
                  icon: Icons.chat_bubble_outline_rounded,
                  label: 'Nhắn tin',
                  tooltip: 'Nhắn tin tư vấn',
                  backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                  foregroundColor: AppColors.primary,
                  onTap:
                      onChatTap ??
                      () {
                        AppDialog.info(
                          context,
                          title: 'Nhắn tin tư vấn',
                          message:
                              'Tính năng trò chuyện trực tiếp với chuyên viên ${profile.displayName} đang được kết nối với phiên đặt hẹn.',
                          buttonText: 'Đã rõ',
                        );
                      },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ActionPillButton(
                  icon: isFavorite
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  label: isFavorite ? 'Đã thích' : 'Yêu thích',
                  tooltip: isFavorite ? 'Bỏ yêu thích' : 'Thêm vào yêu thích',
                  backgroundColor: isFavorite
                      ? const Color(0xFFFEF2F2)
                      : AppColors.surfaceContainerLow,
                  foregroundColor: isFavorite
                      ? const Color(0xFFDC2626)
                      : AppColors.onSurface,
                  borderColor: isFavorite ? const Color(0xFFFECACA) : null,
                  onTap: onFavoriteTap,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ActionPillButton(
                  icon: Icons.ios_share_rounded,
                  label: 'Chia sẻ',
                  tooltip: 'Chia sẻ hồ sơ',
                  backgroundColor: AppColors.surfaceContainerLow,
                  foregroundColor: AppColors.onSurface,
                  onTap: () => _handleShare(context),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAvatarFallback(String name) {
    final initial = name.isNotEmpty ? name[0].toUpperCase() : 'L';
    return Container(
      color: AppColors.primary.withValues(alpha: 0.1),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: const TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w700,
          color: AppColors.primary,
        ),
      ),
    );
  }

  Widget _buildStatItem({
    required String label,
    required String value,
    String? unit,
    String? subText,
    Color? valueColor,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: valueColor ?? AppColors.onSurface,
              ),
            ),
            if (unit != null) ...[
              const SizedBox(width: 1),
              Text(
                unit,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: valueColor ?? AppColors.onSurface,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            subText != null ? '$label $subText' : label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: AppColors.onSurfaceVariant,
            ),
            maxLines: 1,
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }

  Widget _buildStatDivider() {
    return Container(
      height: 24,
      width: 1,
      color: AppColors.outlineVariant.withValues(alpha: 0.4),
      margin: const EdgeInsets.symmetric(horizontal: 4),
    );
  }
}

class _ActionPillButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final String tooltip;
  final Color backgroundColor;
  final Color foregroundColor;
  final Color? borderColor;
  final VoidCallback? onTap;

  const _ActionPillButton({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.backgroundColor,
    required this.foregroundColor,
    this.borderColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: backgroundColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: borderColor != null
              ? BorderSide(color: borderColor!)
              : BorderSide.none,
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            height: 40,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 17, color: foregroundColor),
                    const SizedBox(width: 6),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: foregroundColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
