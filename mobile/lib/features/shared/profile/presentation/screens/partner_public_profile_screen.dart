import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:mobile/core/theme/app_colors.dart';
import 'package:mobile/core/widgets/feedback/app_dialog.dart';
import 'package:mobile/features/customer/booking/domain/entities/provider_booking_entry.dart';
import 'package:mobile/features/customer/catalog/domain/entities/service_item_entity.dart';
import 'package:mobile/features/customer/catalog/presentation/providers/catalog_providers.dart';
import 'package:mobile/features/customer/catalog/presentation/providers/selected_services_provider.dart';
import 'package:mobile/features/customer/catalog/presentation/widgets/booking_selection_bottom_bar.dart';
import 'package:mobile/features/shared/chat/domain/entities/chat_peer_entity.dart';

import '../../di/partner_profile_providers.dart';
import '../../domain/entities/partner_public_profile_entity.dart';
import '../widgets/public_profile/public_profile_about_tab.dart';
import '../widgets/public_profile/public_profile_hero_card.dart';
import '../widgets/public_profile/public_profile_reviews_tab.dart';
import '../widgets/public_profile/public_profile_tabs.dart';

class PartnerPublicProfileScreen extends ConsumerStatefulWidget {
  final String providerId;

  const PartnerPublicProfileScreen({super.key, required this.providerId});

  @override
  ConsumerState<PartnerPublicProfileScreen> createState() =>
      _PartnerPublicProfileScreenState();
}

class _PartnerPublicProfileScreenState
    extends ConsumerState<PartnerPublicProfileScreen> {
  int _selectedTabIndex = 0;
  bool _startingBooking = false;
  final List<PublicServiceItemEntity> _selectedOfferings = [];

  @override
  void didUpdateWidget(covariant PartnerPublicProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.providerId != widget.providerId) {
      _selectedOfferings.clear();
      _startingBooking = false;
    }
  }

  void _handleToggleOffering(PublicServiceItemEntity offering) {
    final existingIndex = _selectedOfferings.indexWhere(
      (item) => item.id == offering.id,
    );
    if (existingIndex != -1) {
      setState(() => _selectedOfferings.removeAt(existingIndex));
      return;
    }

    if (_selectedOfferings.length >= kMaxSelectedServices) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                'Tối đa $kMaxSelectedServices dịch vụ cho mỗi lần đặt lịch.',
              ),
              behavior: SnackBarBehavior.floating,
              duration: Duration(seconds: 2),
            ),
          );
      }
      return;
    }

    setState(() => _selectedOfferings.add(offering));
  }

  Future<void> _handleStartBooking(PartnerPublicProfileEntity profile) async {
    if (_startingBooking || _selectedOfferings.isEmpty) return;
    setState(() => _startingBooking = true);
    try {
      final repo = ref.read(catalogRepositoryProvider);
      final currentOfferings = {
        for (final item in profile.services) item.id: item,
      };
      final selectedSnapshot = _selectedOfferings
          .map((item) => currentOfferings[item.id])
          .whereType<PublicServiceItemEntity>()
          .toList();
      if (selectedSnapshot.length != _selectedOfferings.length) {
        throw StateError('Selected services are no longer available');
      }
      final catalogServices = await Future.wait(
        selectedSnapshot.map((item) => repo.getServiceBySlug(item.slug)),
      );
      if (!mounted || widget.providerId != profile.id) return;

      final availableOfferings = profile.services.where(
        (item) => item.serviceId.isNotEmpty,
      );
      final availableServices = availableOfferings
          .map(
            (item) => ServiceItemEntity(
              id: item.serviceId,
              code: item.serviceId,
              name: item.name,
              slug: item.slug,
              description: item.description,
              coverImageUrl: item.coverImageUrl,
              iconUrl: item.iconUrl,
              minPriceAmount: item.priceAmount,
              maxPriceAmount: item.priceAmount,
              defaultDurationMinutes: item.durationMinutes,
              category: ServiceCategorySummaryEntity(
                id: item.categorySlug,
                code: item.categorySlug,
                name: item.categoryName,
                slug: item.categorySlug,
              ),
            ),
          )
          .toList();
      final offeringIdsByService = <String, String>{
        for (final item in availableOfferings)
          if (item.serviceId.isNotEmpty) item.serviceId: item.id,
      };
      final offeringPricesByService = <String, int>{
        for (final item in availableOfferings)
          if (item.serviceId.isNotEmpty) item.serviceId: item.priceAmount,
      };
      final offeringDurationsByService = <String, int>{
        for (final item in availableOfferings)
          if (item.serviceId.isNotEmpty) item.serviceId: item.durationMinutes,
      };

      final totalPrice = selectedSnapshot.fold<int>(
        0,
        (sum, item) => sum + item.priceAmount,
      );

      await context.push(
        '/booking/config',
        extra: ProviderBookingEntry(
          service: catalogServices.first,
          additionalServices: catalogServices.length > 1
              ? catalogServices.sublist(1)
              : const [],
          providerId: profile.id,
          providerServiceId: selectedSnapshot.first.id,
          providerServiceIds: selectedSnapshot.map((e) => e.id).toList(),
          providerDisplayName: profile.displayName,
          providerAvatarUrl: profile.avatarUrl,
          priceAmount: totalPrice,
          isOnline: profile.isOnline,
          availableServices: availableServices,
          offeringIdsByService: offeringIdsByService,
          offeringPricesByService: offeringPricesByService,
          offeringDurationsByService: offeringDurationsByService,
        ),
      );
    } catch (_) {
      if (mounted) {
        AppDialog.error(
          context,
          message: 'Không thể mở dịch vụ này. Vui lòng tải lại hồ sơ.',
        );
      }
    } finally {
      if (mounted && widget.providerId == profile.id) {
        setState(() => _startingBooking = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final publicProfileAsync = ref.watch(
      publicPartnerProfileProvider(widget.providerId),
    );
    final loadedProfile = publicProfileAsync.valueOrNull;

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface.withValues(alpha: 0.95),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_rounded,
            color: AppColors.onSurface,
          ),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/home');
            }
          },
          tooltip: 'Quay lại',
        ),
        title: const Text(
          'Hồ sơ chuyên gia',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: AppColors.onSurface,
          ),
        ),
      ),
      bottomNavigationBar: loadedProfile != null
          ? BookingSelectionBottomBar(
              items: _selectedOfferings
                  .map(
                    (o) => SelectedBookingPreviewItem(
                      id: o.id,
                      name: o.name,
                      priceAmount: o.priceAmount,
                      durationMinutes: o.durationMinutes,
                      categoryName: o.categoryName,
                    ),
                  )
                  .toList(),
              pricePrefix: '',
              ctaLabel: 'Đặt lịch',
              isLoading: _startingBooking,
              onContinue: () => _handleStartBooking(loadedProfile),
              onRemoveItem: (id) {
                setState(() {
                  _selectedOfferings.removeWhere((item) => item.id == id);
                });
              },
              onClearAll: () {
                setState(() => _selectedOfferings.clear());
              },
            )
          : null,
      body: publicProfileAsync.when(
        loading: () => const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
              ),
              SizedBox(height: 16),
              Text(
                'Đang tải hồ sơ chuyên gia...',
                style: TextStyle(
                  fontSize: 13,
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  size: 48,
                  color: AppColors.error,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Không thể tải hồ sơ đối tác',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  error.toString(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 20),
                ElevatedButton.icon(
                  onPressed: () {
                    ref.invalidate(
                      publicPartnerProfileProvider(widget.providerId),
                    );
                  },
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Thử lại'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        data: (profile) => _buildContent(profile),
      ),
    );
  }

  void _handleToggleFavorite(PartnerPublicProfileEntity profile) {
    final isNowFavorite = ref
        .read(favoriteProvidersProvider.notifier)
        .toggle(profile.id);
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          isNowFavorite
              ? 'Đã thêm ${profile.displayName} vào danh sách yêu thích'
              : 'Đã bỏ ${profile.displayName} khỏi danh sách yêu thích',
        ),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Widget _buildContent(PartnerPublicProfileEntity profile) {
    final isFavorite = ref.watch(
      favoriteProvidersProvider.select((ids) => ids.contains(profile.id)),
    );
    final screenWidth = MediaQuery.sizeOf(context).width;
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: screenWidth >= 600 ? 760 : 640),
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. Profile Header Hero Card
                    PublicProfileHeroCard(
                      profile: profile,
                      isFavorite: isFavorite,
                      onFavoriteTap: () => _handleToggleFavorite(profile),
                      onChatTap: () {
                        context.push(
                          '/chat/room',
                          extra: {
                            'providerId': profile.id,
                            'peer': ChatPeerEntity(
                              id: profile.id,
                              displayName: profile.displayName,
                              avatarUrl: profile.avatarUrl,
                            ),
                          },
                        );
                      },
                    ),

                    const SizedBox(height: 14),

                    PublicProfileTabs(
                      selectedIndex: _selectedTabIndex,
                      servicesCount: profile.services.length,
                      reviewsCount: profile.reviewCount,
                      onTabSelected: (index) {
                        setState(() => _selectedTabIndex = index);
                      },
                    ),

                    const SizedBox(height: 14),
                  ],
                ),
              ),
            ),

            // 3. Tab Body (virtualized SliverList/SliverGrid)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 44),
              sliver: _buildSelectedTabSliver(profile),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSelectedTabSliver(PartnerPublicProfileEntity profile) {
    switch (_selectedTabIndex) {
      case 0:
        return KeyedSubtree(
          key: const ValueKey('tab_about'),
          child: PublicProfileAboutTab(
            profile: profile,
            asSliver: true,
            selectedOfferingIds: _selectedOfferings.map((e) => e.id).toSet(),
            onSelectService: _handleToggleOffering,
          ),
        );
      case 1:
        return KeyedSubtree(
          key: const ValueKey('tab_reviews'),
          child: PublicProfileReviewsTab(profile: profile, asSliver: true),
        );
      default:
        return const SizedBox.shrink();
    }
  }
}
