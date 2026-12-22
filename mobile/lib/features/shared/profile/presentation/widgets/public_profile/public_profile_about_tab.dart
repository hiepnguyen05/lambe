import 'package:flutter/material.dart';

import 'package:mobile/core/theme/app_colors.dart';
import 'package:mobile/core/utils/currency_utils.dart';
import 'package:mobile/core/widgets/common/lambe_icon_widget.dart';
import 'package:mobile/features/customer/catalog/presentation/widgets/booking_selection_bottom_bar.dart';
import 'package:mobile/features/shared/profile/domain/entities/partner_public_profile_entity.dart';

class PublicProfileAboutTab extends StatefulWidget {
  final PartnerPublicProfileEntity profile;
  final Set<String> selectedOfferingIds;
  final ValueChanged<PublicServiceItemEntity>? onSelectService;
  final bool asSliver;

  const PublicProfileAboutTab({
    super.key,
    required this.profile,
    this.selectedOfferingIds = const {},
    this.onSelectService,
    this.asSliver = false,
  });

  @override
  State<PublicProfileAboutTab> createState() => _PublicProfileAboutTabState();
}

class _PublicProfileAboutTabState extends State<PublicProfileAboutTab> {
  String _selectedCategory = 'Tất cả';

  @override
  Widget build(BuildContext context) {
    final profile = widget.profile;
    final showCategoryFilter = profile.categories.length > 1;
    final categories = ['Tất cả', ...profile.categories];
    final services = !showCategoryFilter || _selectedCategory == 'Tất cả'
        ? profile.services
        : profile.services
              .where((service) => service.categoryName == _selectedCategory)
              .toList();

    final headerWidgets = <Widget>[
      _AboutCard(profile: profile),
      const SizedBox(height: 18),
      _SectionHeader(
        title: 'Dịch vụ cung cấp',
        count: profile.services.length,
        hint: 'Chọn nhiều dịch vụ của chuyên viên',
      ),
      if (showCategoryFilter) ...[
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: categories.map((category) {
              final isSelected = category == _selectedCategory;
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text(
                    category,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: isSelected
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: isSelected ? Colors.white : AppColors.onSurface,
                    ),
                  ),
                  selected: isSelected,
                  selectedColor: AppColors.primary,
                  backgroundColor: AppColors.surfaceContainerLowest,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(100),
                  ),
                  side: BorderSide(
                    color: isSelected
                        ? AppColors.primary
                        : AppColors.outlineVariant.withValues(alpha: 0.35),
                  ),
                  showCheckmark: false,
                  onSelected: (_) =>
                      setState(() => _selectedCategory = category),
                ),
              );
            }).toList(),
          ),
        ),
      ],
      const SizedBox(height: 10),
    ];

    if (widget.asSliver) {
      return SliverMainAxisGroup(
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: headerWidgets,
            ),
          ),
          if (services.isEmpty)
            const SliverToBoxAdapter(
              child: _EmptyCard('Chuyên viên chưa có dịch vụ nào.'),
            )
          else
            SliverList.separated(
              itemCount: services.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, index) {
                final item = services[index];
                return _ServiceCard(
                  service: item,
                  isSelected: widget.selectedOfferingIds.contains(item.id),
                  onTap: widget.onSelectService,
                );
              },
            ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ...headerWidgets,
        if (services.isEmpty)
          const _EmptyCard('Chuyên viên chưa có dịch vụ nào.')
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: services.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, index) {
              final item = services[index];
              return _ServiceCard(
                service: item,
                isSelected: widget.selectedOfferingIds.contains(item.id),
                onTap: widget.onSelectService,
              );
            },
          ),
      ],
    );
  }
}

class _AboutCard extends StatelessWidget {
  final PartnerPublicProfileEntity profile;

  const _AboutCard({required this.profile});

  @override
  Widget build(BuildContext context) {
    final biography = profile.biography.trim().isNotEmpty
        ? profile.biography.trim()
        : 'Hơn ${profile.experienceYears} năm kinh nghiệm chăm sóc sắc đẹp tại ${profile.serviceAreaName}.';

    return _SurfaceCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Giới thiệu',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            biography,
            style: const TextStyle(
              fontSize: 13,
              height: 1.5,
              color: AppColors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _ServiceCard extends StatelessWidget {
  final PublicServiceItemEntity service;
  final bool isSelected;
  final ValueChanged<PublicServiceItemEntity>? onTap;

  const _ServiceCard({
    required this.service,
    this.isSelected = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final description = service.description?.trim();
    final showDescription =
        description != null &&
        description.isNotEmpty &&
        !description.toLowerCase().contains('cung cấp bởi đối tác lambe');

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      decoration: BoxDecoration(
        color: isSelected
            ? const Color(0xFFF6FEFC)
            : AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isSelected
              ? AppColors.primaryContainer.withValues(alpha: 0.55)
              : AppColors.outlineVariant.withValues(alpha: 0.25),
          width: isSelected ? 1.4 : 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap == null ? null : () => onTap!(service),
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: AppColors.categoryIconBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.categoryIconBorder),
                  ),
                  child: Center(
                    child: LambeIconWidget(
                      iconStr: _serviceIcon(service),
                      size: 22,
                      imageSize: 46,
                      imageFit: BoxFit.cover,
                      color: AppColors.categoryIconFg,
                      fallbackIcon: Icons.auto_awesome_rounded,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        service.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.onSurface,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${service.durationMinutes} phút • ${service.categoryName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.onSurfaceVariant,
                        ),
                      ),
                      if (showDescription) ...[
                        const SizedBox(height: 3),
                        Text(
                          description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.textMuted,
                            height: 1.35,
                          ),
                        ),
                      ],
                      const SizedBox(height: 6),
                      Text(
                        '${CurrencyUtils.vndDecimal.format(service.priceAmount)}đ',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primaryContainer,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                ServiceSelectToggleButton(
                  isSelected: isSelected,
                  onTap: onTap == null ? null : () => onTap!(service),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final int count;
  final String? hint;

  const _SectionHeader({required this.title, required this.count, this.hint});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.onSurface,
                ),
              ),
            ),
            if (count > 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(100),
                ),
                child: Text(
                  '$count',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ),
          ],
        ),
        if (hint != null) ...[
          const SizedBox(height: 2),
          Text(
            hint!,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

class _SurfaceCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const _SurfaceCard({
    required this.child,
    this.padding = const EdgeInsets.all(14),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.25),
        ),
      ),
      child: child,
    );
  }
}

class _EmptyCard extends StatelessWidget {
  final String message;

  const _EmptyCard(this.message);

  @override
  Widget build(BuildContext context) {
    return _SurfaceCard(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 12.5,
          color: AppColors.onSurfaceVariant,
        ),
      ),
    );
  }
}

String _serviceIcon(PublicServiceItemEntity service) {
  final value = service.iconUrl?.trim();
  if (value != null && value.isNotEmpty) return value;

  final text = '${service.name} ${service.categoryName}'.toLowerCase();
  if (text.contains('tóc') || text.contains('cắt')) return 'scissors';
  if (text.contains('nhuộm') || text.contains('màu')) return 'palette';
  if (text.contains('móng') || text.contains('nail')) return 'brush';
  if (text.contains('mi') || text.contains('mắt')) return 'eye';
  if (text.contains('massage') || text.contains('spa')) return 'flower-2';
  if (text.contains('gội') || text.contains('tắm')) return 'droplets';
  return 'sparkles';
}
