import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:mobile/core/theme/app_colors.dart';
import 'package:mobile/core/widgets/feedback/app_dialog.dart';
import 'package:mobile/features/customer/catalog/presentation/providers/catalog_providers.dart';
import 'package:mobile/features/customer/booking/domain/entities/provider_booking_entry.dart';

import '../../di/partner_profile_providers.dart';
import '../../domain/entities/partner_public_profile_entity.dart';
import '../widgets/public_profile/public_profile_about_tab.dart';
import '../widgets/public_profile/public_profile_hero_card.dart';
import '../widgets/public_profile/public_profile_reviews_tab.dart';
import '../widgets/public_profile/public_profile_tabs.dart';

import 'package:mobile/features/shared/chat/domain/entities/chat_peer_entity.dart';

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
  Future<void> _handleSelectService(
    PartnerPublicProfileEntity profile,
    PublicServiceItemEntity service,
  ) async {
    if (_startingBooking) return;
    setState(() => _startingBooking = true);
    try {
      final catalogService = await ref
          .read(catalogRepositoryProvider)
          .getServiceBySlug(service.slug);
      if (!mounted) return;
      await context.push(
        '/booking/config',
        extra: ProviderBookingEntry(
          service: catalogService,
          providerId: profile.id,
          providerServiceId: service.id,
          providerDisplayName: profile.displayName,
          providerAvatarUrl: profile.avatarUrl,
          priceAmount: service.priceAmount,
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
      if (mounted) setState(() => _startingBooking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final publicProfileAsync = ref.watch(
      publicPartnerProfileProvider(widget.providerId),
    );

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

  Widget _buildContent(PartnerPublicProfileEntity profile) {

    final screenWidth = MediaQuery.sizeOf(context).width;
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: screenWidth >= 600 ? 760 : 640,
        ),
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
            onSelectService: (service) =>
                _handleSelectService(profile, service),
            onViewAllReviews: () {
              setState(() {
                _selectedTabIndex = 1; // Chuyển sang Tab Đánh giá
              });
            },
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
