import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:mobile/core/routing/app_mode.dart';
import 'package:mobile/core/routing/app_mode_provider.dart';
import 'package:mobile/core/storage/secure_storage_service.dart';
import 'package:mobile/core/theme/app_colors.dart';
import 'package:mobile/core/widgets/feedback/app_dialog.dart';
import 'package:mobile/features/customer/recommendations/di/recommendations_providers.dart';
import 'package:mobile/features/provider/income/di/provider_income_providers.dart';
import 'package:mobile/features/provider/location/application/provider_session_logout.dart';
import 'package:mobile/features/provider/workspace/di/provider_workspace_providers.dart';
import 'package:mobile/features/shared/auth/di/auth_providers.dart';
import 'package:mobile/features/shared/notifications/presentation/providers/notifications_providers.dart';

import '../../di/partner_profile_providers.dart';
import '../../domain/entities/partner_profile_entity.dart';
import '../utils/profile_avatar_uploader.dart';
import '../widgets/layout/partner_account_app_bar.dart';
import '../widgets/layout/partner_account_tile.dart';
import '../widgets/layout/partner_logout_footer.dart';
import '../widgets/modals/partner_profile_modals.dart';
import '../widgets/sections/partner_account_security_section.dart';
import '../widgets/sections/partner_customer_utilities_section.dart';
import '../widgets/sections/partner_dispatch_config_section.dart';
import '../widgets/sections/partner_mode_switch_card.dart';
import '../widgets/sections/partner_profile_header_card.dart';
import '../widgets/sections/partner_quick_stats_grid.dart';
import '../widgets/sections/partner_service_management_section.dart';

class PartnerProfileScreen extends ConsumerWidget {
  const PartnerProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authNotifierProvider);
    final user = authState.valueOrNull;

    if (user == null && authState.isLoading) {
      return const Scaffold(
        backgroundColor: AppColors.surface,
        body: Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );
    }

    final isProvider = user?.roles.contains('PROVIDER') ?? false;
    final currentPath = GoRouterState.of(context).uri.path;
    final isProviderRoute = currentPath.startsWith('/provider');
    final appModeAsync = user != null
        ? ref.watch(appModeProvider(user.id))
        : null;
    final isProviderMode =
        isProvider &&
        (isProviderRoute || appModeAsync?.valueOrNull == AppMode.provider);

    final profileAsync = isProvider
        ? ref.watch(partnerProfileNotifierProvider)
        : null;
    final double walletBalance = isProvider && isProviderMode
        ? ref.watch(
            providerWalletNotifierProvider.select(
              (w) => w.wallet?.availableAmount ?? 0.0,
            ),
          )
        : 0.0;
    final dashboardSummary = isProvider && isProviderMode
        ? ref.watch(
            providerDashboardProvider.select(
              (d) => (
                serviceRadius: d.valueOrNull?.serviceRadius,
                isOnline: d.valueOrNull?.isOnline,
              ),
            ),
          )
        : null;
    final baseProfile = profileAsync?.valueOrNull;
    final defaultDisplayName = isProvider
        ? 'Đối tác Lambe'
        : 'Khách hàng Lambe';

    final effectiveProfile =
        (baseProfile ??
                PartnerProfileEntity(
                  id: isProvider ? (user?.id ?? '') : '',
                  displayName: defaultDisplayName,
                ))
            .copyWith(
              displayName:
                  (user?.fullName != null && user!.fullName!.isNotEmpty)
                  ? user.fullName!
                  : (baseProfile?.displayName ?? defaultDisplayName),
              avatarUrl: user?.avatarUrl ?? baseProfile?.avatarUrl,
              serviceRadiusKm:
                  dashboardSummary?.serviceRadius ??
                  baseProfile?.serviceRadiusKm,
              isDispatchEnabled:
                  dashboardSummary?.isOnline ??
                  baseProfile?.isDispatchEnabled,
            );

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async {
          final futures = <Future>[
            ref.read(authNotifierProvider.notifier).refreshSession(force: true),
          ];
          if (isProvider) {
            futures.add(
              ref.read(partnerProfileNotifierProvider.notifier).refresh(),
            );
            if (isProviderMode) {
              futures.add(
                ref
                    .read(providerWalletNotifierProvider.notifier)
                    .loadWalletData(),
              );
              futures.add(ref.refresh(providerDashboardProvider.future));
            }
          }
          await Future.wait(futures);
        },
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // Top App Bar
            PartnerAccountAppBar(
              avatarUrl: effectiveProfile.avatarUrl,
              badgeLabel: isProviderMode ? 'ĐỐI TÁC' : 'TÀI KHOẢN',
              onNotificationTap: () {
                context.push('/notifications');
              },
            ),
            // Profile Content List
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              sliver: SliverList(
                delegate: SliverChildListDelegate.fixed([
                  // 1. Profile Header Card
                  PartnerProfileHeaderCard(
                    profile: effectiveProfile,
                    isProvider: isProvider,
                    customerPhone: user?.phone,
                    onAvatarTap: () => pickAndUploadProfileAvatar(context, ref),
                    onViewPublicProfileTap: isProvider
                        ? () {
                            if (effectiveProfile.id.isNotEmpty) {
                              context.push(
                                '/providers/${effectiveProfile.id}/public',
                              );
                            } else {
                              PartnerProfileModals.showPublicProfileSheet(
                                context,
                                effectiveProfile,
                              );
                            }
                          }
                        : null,
                  ),
                  const SizedBox(height: 12),

                  // Provider Stats (only in Provider mode)
                  if (isProviderMode) ...[
                    PartnerQuickStatsGrid(
                      completedBookings: effectiveProfile.completedBookings,
                      acceptanceRate: effectiveProfile.acceptanceRate,
                      onTimeRate: effectiveProfile.onTimeRate,
                    ),
                    const SizedBox(height: 14),
                  ],

                  // Mode Switch (only near top when already a Partner)
                  if (isProvider) ...[
                    PartnerModeSwitchCard(
                      isProvider: isProvider,
                      isProviderMode: isProviderMode,
                      onSwitchTap: () => _handleModeSwitch(
                        context,
                        ref,
                        isProvider: isProvider,
                        isProviderMode: isProviderMode,
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  PartnerAccountTile(
                    icon: Icons.help_outline_rounded,
                    iconBackgroundColor: AppColors.surfaceContainer,
                    iconColor: AppColors.primary,
                    title: 'Hướng dẫn sử dụng',
                    subtitle: 'Xem lại các bước đặt lịch và thực hiện đơn',
                    onTap: () => context.push('/profile/guidance'),
                  ),
                  const SizedBox(height: 16),
                  // Mode-specific sections:
                  if (isProviderMode) ...[
                    // Provider: Services & Expertise
                    PartnerServiceManagementSection(
                      profile: effectiveProfile,
                      onServicesTap: () {
                        context.push('/provider/services');
                      },
                      onCertificatesTap: () {
                        _showInfoDialog(
                          context,
                          title: 'Chứng chỉ nghề',
                          message: effectiveProfile.certificatesCount == null
                              ? 'Chưa có dữ liệu chứng chỉ.'
                              : 'Đã xác thực ${effectiveProfile.certificatesCount} chứng chỉ.',
                        );
                      },
                    ),
                    const SizedBox(height: 16),

                    PartnerDispatchConfigSection(
                      profile: effectiveProfile,
                      onToggleDispatch: (enabled) =>
                          _toggleDispatch(context, ref, enabled),
                      onRadiusTap: () async {
                        final saved = await context.push<bool>(
                          '/provider/service-area',
                        );
                        if (saved == true && context.mounted) {
                          AppDialog.success(
                            context,
                            message: 'Đã lưu khu vực phục vụ.',
                          );
                        }
                      },
                      onScheduleTap: () {
                        context.push('/provider/schedule');
                      },
                    ),
                    const SizedBox(height: 16),
                    PartnerAccountSecuritySection(
                      walletBalance: walletBalance,
                      onWalletTap: () {
                        context.push('/provider/income');
                      },
                      onIdentityTap: () {
                        context.push('/profile/edit');
                      },
                      onSafetyStandardsTap: () {
                        _showInfoDialog(
                          context,
                          title: 'Quy chuẩn an toàn Lambe 5 sao',
                          message: '1. Khử khuẩn bộ dụng cụ trước và sau khi làm dịch vụ.\n2. Tác phong lịch sự, đeo khẩu trang chuyên dụng.\n3. Đúng giờ hẹn và tư vấn tận tâm.',
                        );
                      },
                      onSupportCenterTap: () {
                        _showInfoDialog(
                          context,
                          title: 'Trung tâm hỗ trợ đối tác',
                          message: 'Vui lòng liên hệ đội ngũ hỗ trợ đối tác qua email partner@lambe.vn.',
                        );
                      },
                    ),
                  ] else ...[
                    // Customer: Utilities & Settings
                    PartnerCustomerUtilitiesSection(
                      onEditProfileTap: () {
                        context.push('/profile/edit');
                      },
                      onPreferencesTap: () async {
                        await context.push('/profile/preferences');
                        if (!context.mounted) return;
                        ref.invalidate(serviceRecommendationsProvider);
                      },
                      onAddressTap: () {
                        context.push('/profile/address');
                      },
                      onNotificationSettingsTap: () =>
                          _handleNotificationSettings(context, ref),
                      onSupportCenterTap: () {
                        _showInfoDialog(
                          context,
                          title: 'Trung tâm trợ giúp Lambe',
                          message: 'Hỗ trợ khách hàng (8:00 - 22:00 hàng ngày) qua email cs@lambe.vn.',
                        );
                      },
                      onTermsTap: () {
                        _showInfoDialog(
                          context,
                          title: 'Điều khoản & Chính sách',
                          message: 'Lambe cam kết bảo mật tuyệt đối thông tin khách hàng và đảm bảo trải nghiệm làm đẹp 5 sao chuẩn mực.',
                        );
                      },
                    ),
                  ],

                  const SizedBox(height: 20),

                  // Partner Registration at bottom of Account screen for Customers
                  if (!isProvider) ...[
                    PartnerModeSwitchCard(
                      isProvider: isProvider,
                      isProviderMode: isProviderMode,
                      onSwitchTap: () => _handleModeSwitch(
                        context,
                        ref,
                        isProvider: isProvider,
                        isProviderMode: isProviderMode,
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Logout & Version Footer
                  PartnerLogoutFooter(
                    onLogoutTap: () => _handleLogout(context, ref),
                  ),

                  // Extra space for bottom nav bar
                  const SizedBox(height: 100),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleModeSwitch(
    BuildContext context,
    WidgetRef ref, {
    required bool isProvider,
    required bool isProviderMode,
  }) async {
    if (!isProvider) {
      context.push('/partner/intro');
      return;
    }

    if (isProviderMode) {
      try {
        await ref.read(appModeControllerProvider).switchMode(AppMode.customer);
        if (context.mounted) context.go('/home');
      } catch (_) {
        if (context.mounted) {
          AppDialog.info(
            context,
            message:
                'Chưa thể chuyển sang chế độ Khách hàng. Vui lòng thử lại.',
          );
        }
      }
    } else {
      try {
        await ref.read(appModeControllerProvider).switchMode(AppMode.provider);
        if (context.mounted) context.go('/provider/home');
      } catch (_) {
        if (context.mounted) {
          AppDialog.info(
            context,
            message: 'Chưa thể chuyển sang chế độ Đối tác. Vui lòng thử lại.',
          );
        }
      }
    }
  }

  Future<void> _handleNotificationSettings(
    BuildContext context,
    WidgetRef ref,
  ) async {
    if (Firebase.apps.isEmpty) {
      if (context.mounted) {
        AppDialog.showMessageDialog(
          context,
          title: 'Cài đặt thông báo',
          message: 'Tính năng thông báo chỉ khả dụng trên thiết bị di động có cấu hình dịch vụ Firebase.',
        );
      }
      return;
    }
    final storage = ref.read(secureStorageProvider);
    final service = ref.read(pushDeviceServiceProvider);
    try {
      await storage.markPushPermissionExplained();
      await service.register();
      final status = await service.authorizationStatus();
      if (!context.mounted) return;
      final granted =
          status == AuthorizationStatus.authorized ||
          status == AuthorizationStatus.provisional;
      await AppDialog.info(
        context,
        title: 'Cài đặt thông báo',
        message: granted
            ? 'Đã bật thông báo cho lịch hẹn và tin nhắn.'
            : 'Hãy bật thông báo cho Lambe trong cài đặt của điện thoại.',
      );
    } catch (_) {
      if (!context.mounted) return;
      await AppDialog.error(
        context,
        message: 'Chưa thể bật thông báo. Vui lòng thử lại.',
      );
    }
  }

  Future<void> _toggleDispatch(
    BuildContext context,
    WidgetRef ref,
    bool enabled,
  ) async {
    final error = await ref
        .read(providerDashboardProvider.notifier)
        .toggleOnlineStatus(enabled);
    if (error != null && context.mounted) {
      await AppDialog.showErrorDialog(context, message: error);
    }
  }

  void _showInfoDialog(
    BuildContext context, {
    required String title,
    required String message,
  }) {
    AppDialog.showMessageDialog(context, title: title, message: message);
  }

  Future<void> _handleLogout(BuildContext context, WidgetRef ref) async {
    final confirm = await AppDialog.showConfirmDialog(
      context,
      title: 'Đăng xuất tài khoản',
      message: 'Bạn có chắc chắn muốn đăng xuất khỏi ứng dụng Lambe?',
      confirmText: 'Đăng xuất',
    );

    if (confirm == true && context.mounted) {
      await logoutWithProviderCleanup(ref);
      if (context.mounted) {
        context.go('/auth');
      }
    }
  }
}
