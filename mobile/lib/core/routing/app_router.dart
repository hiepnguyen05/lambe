import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:mobile/core/error/app_failure.dart';
import 'package:mobile/features/shared/auth/domain/entities/user_entity.dart';

import 'app_route_observer.dart';

import 'package:mobile/features/customer/ai_consultation/presentation/screens/ai_consultation_screen.dart';

import 'package:mobile/features/shared/address/domain/entities/address_entity.dart';
import 'package:mobile/features/shared/address/presentation/screens/address_list_screen.dart';
import 'package:mobile/features/shared/address/presentation/screens/edit_address_screen.dart';
import 'package:mobile/features/shared/auth/di/auth_providers.dart';
import 'package:mobile/features/provider/location/di/provider_location_providers.dart';
import 'package:mobile/features/shared/auth/presentation/screens/auth_screen.dart';
import 'package:mobile/features/shared/auth/presentation/screens/complete_registration_screen.dart';
import 'package:mobile/features/shared/auth/presentation/screens/link_phone_screen.dart';
import 'package:mobile/features/shared/auth/presentation/screens/otp_screen.dart';
import 'package:mobile/features/customer/booking/presentation/screens/booking_config_screen.dart';
import 'package:mobile/features/customer/booking/domain/entities/provider_booking_entry.dart';
import 'package:mobile/features/customer/booking/presentation/screens/booking_confirmation_screen.dart';
import 'package:mobile/features/customer/booking/presentation/screens/select_provider_screen.dart';
import 'package:mobile/features/customer/catalog/domain/entities/service_item_entity.dart';
import 'package:mobile/features/customer/catalog/presentation/screens/service_detail_screen.dart';
import 'package:mobile/features/customer/catalog/presentation/screens/category_services_screen.dart';
import 'package:mobile/features/customer/catalog/presentation/screens/customer_search_screen.dart';
import 'package:mobile/features/customer/home/presentation/screens/customer_main_screen.dart';
import 'package:mobile/features/customer/home/presentation/screens/home_screen.dart';
import 'package:mobile/features/customer/onboarding/presentation/screens/onboarding_screen.dart';
import 'package:mobile/features/shared/notifications/presentation/screens/notifications_screen.dart';
import 'package:mobile/features/provider/registration/presentation/screens/partner_expertise_screen.dart';
import 'package:mobile/features/provider/registration/presentation/screens/partner_identity_screen.dart';
import 'package:mobile/features/provider/registration/presentation/screens/partner_info_screen.dart';
import 'package:mobile/features/provider/registration/presentation/screens/partner_intro_screen.dart';
import 'package:mobile/features/provider/registration/presentation/screens/partner_services_screen.dart';
import 'package:mobile/features/provider/registration/presentation/screens/partner_status_screen.dart';
import 'package:mobile/features/provider/registration/presentation/screens/partner_submit_screen.dart';
import 'package:mobile/features/shared/profile/presentation/screens/edit_profile_screen.dart';
import 'package:mobile/features/shared/orders/presentation/screens/shared_orders_history_screen.dart';
import 'package:mobile/features/customer/orders/presentation/screens/customer_order_detail_screen.dart';
import 'package:mobile/features/customer/orders/presentation/screens/customer_order_tracking_screen.dart';
import 'package:mobile/features/provider/workspace/presentation/screens/provider_order_execution_screen.dart';
import 'package:mobile/features/provider/workspace/presentation/screens/provider_home_screen.dart';
import 'package:mobile/features/provider/workspace/presentation/screens/provider_main_screen.dart';
import 'package:mobile/features/provider/income/presentation/screens/provider_income_screen.dart';
import 'package:mobile/features/provider/schedule/presentation/screens/provider_schedule_screen.dart';
import 'package:mobile/features/provider/schedule/presentation/screens/provider_service_area_screen.dart';
import 'package:mobile/features/shared/guidance/presentation/guidance_help_screen.dart';
import 'package:mobile/features/provider/workspace/presentation/screens/provider_vouchers_screen.dart';
import 'package:mobile/features/provider/workspace/presentation/screens/provider_reviews_screen.dart';
import 'package:mobile/features/shared/profile/presentation/screens/partner_profile_screen.dart';
import 'package:mobile/features/shared/profile/presentation/screens/partner_public_profile_screen.dart';
import 'package:mobile/features/shared/splash/presentation/screens/splash_screen.dart';
import 'package:mobile/features/shared/chat/domain/entities/chat_peer_entity.dart';
import 'package:mobile/features/shared/chat/presentation/screens/chat_inbox_screen.dart';
import 'package:mobile/features/shared/chat/presentation/screens/chat_room_screen.dart';
import 'package:mobile/core/network/dio_client.dart';
import 'package:mobile/features/provider/services/presentation/screens/provider_services_screen.dart';
import 'package:mobile/features/provider/services/presentation/screens/provider_service_detail_screen.dart';
import 'package:mobile/features/provider/services/presentation/screens/service_change_editor_screen.dart';
import 'package:mobile/features/provider/services/presentation/screens/service_change_detail_screen.dart';
import 'package:mobile/core/routing/page_transitions.dart';

import 'app_mode.dart';
import 'app_mode_provider.dart';


final rootNavigatorKey = GlobalKey<NavigatorState>();

class GoRouterAuthRefreshNotifier extends ChangeNotifier {
  GoRouterAuthRefreshNotifier(Ref ref) {
    ref.listen(authNotifierProvider, (previous, next) {
      if (previous?.valueOrNull != next.valueOrNull ||
          previous?.isLoading != next.isLoading ||
          previous?.hasError != next.hasError) {
        notifyListeners();
      }
    });
    ref.listen<int>(sessionExpiredSignalProvider, (previous, next) {
      if (next > 0) {
        if (ref
                .read(authNotifierProvider)
                .valueOrNull
                ?.roles
                .contains('PROVIDER') ==
            true) {
          unawaited(ref.read(providerLocationCoordinatorProvider).stopAll());
        }
        ref.read(authNotifierProvider.notifier).expireSession();
        notifyListeners();
      }
    });
  }
}

String? authGuardRedirect(AsyncValue<UserEntity?> auth, String location) {
  if (location == '/splash') {
    return null;
  }

  final isAuthRoute = location == '/auth' || location.startsWith('/auth/');
  final user = auth.valueOrNull;

  if (auth.isLoading && user == null) {
    return isAuthRoute ? null : '/splash';
  }

  if (auth.hasError && user == null) {
    final isOfflineHome =
        auth.error is NetworkFailure &&
        (location == '/home' || location == '/provider/home');
    return (isAuthRoute || isOfflineHome) ? null : '/auth';
  }

  if (user == null) {
    return isAuthRoute ? null : '/auth';
  }

  return null;
}

final goRouterProvider = Provider<GoRouter>((ref) {
  final refreshListenable = GoRouterAuthRefreshNotifier(ref);
  ref.onDispose(refreshListenable.dispose);

  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    observers: [appRouteObserver],
    initialLocation: '/splash',
    refreshListenable: refreshListenable,
    redirect: (context, state) async {
      final location = state.matchedLocation;
      final auth = ref.read(authNotifierProvider);
      final guard = authGuardRedirect(auth, location);
      if (guard != null || location == '/splash') {
        return guard;
      }

      final user = auth.valueOrNull;
      if (user == null) {
        return null;
      }

      final mode = await ref.read(appModeProvider(user.id).future);
      if (ref.read(authNotifierProvider).valueOrNull?.id != user.id) {
        return '/auth';
      }
      return signedInRedirect(user, mode, location);
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/auth',
        pageBuilder: (context, state) => PageTransitions.fadeTransition(
          key: state.pageKey,
          child: const AuthScreen(),
        ),
      ),
      GoRoute(
        path: '/auth/otp',
        pageBuilder: (context, state) {
          final extra = state.extra;
          var phone = '';
          var isLinking = false;

          if (extra is String) {
            phone = extra;
          } else if (extra is Map<String, dynamic>) {
            phone = extra['phone'] as String? ?? '';
            isLinking = extra['isLinking'] as bool? ?? false;
          }

          return PageTransitions.slideRightToLeft(
            key: state.pageKey,
            child: OtpScreen(phone: phone, isLinking: isLinking),
          );
        },
      ),
      GoRoute(
        path: '/auth/link-phone',
        pageBuilder: (context, state) => PageTransitions.slideRightToLeft(
          key: state.pageKey,
          child: const LinkPhoneScreen(),
        ),
      ),
      GoRoute(
        path: '/auth/complete-registration',
        pageBuilder: (context, state) => PageTransitions.fadeTransition(
          key: state.pageKey,
          child: CompleteRegistrationScreen(
            registrationToken: state.extra is String
                ? state.extra! as String
                : '',
          ),
        ),
      ),
      GoRoute(
        path: '/onboarding',
        pageBuilder: (context, state) => PageTransitions.fadeTransition(
          key: state.pageKey,
          child: const OnboardingScreen(),
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return CustomerMainScreen(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                pageBuilder: (context, state) => PageTransitions.fadeTransition(
                  key: state.pageKey,
                  child: const HomeScreen(),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/appointments',
                pageBuilder: (context, state) => PageTransitions.fadeTransition(
                  key: state.pageKey,
                  child: const SharedOrdersHistoryScreen(
                    role: OrdersHistoryRole.customer,
                  ),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/messages',
                pageBuilder: (context, state) => PageTransitions.fadeTransition(
                  key: state.pageKey,
                  child: const ChatInboxScreen(view: 'customer'),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
                pageBuilder: (context, state) => PageTransitions.fadeTransition(
                  key: state.pageKey,
                  child: const PartnerProfileScreen(),
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/ai-consultation',
        pageBuilder: (context, state) => PageTransitions.slideRightToLeft(
          key: state.pageKey,
          child: AiConsultationScreen(
            initialPrompt: state.extra is String
                ? state.extra! as String
                : null,
          ),
        ),
      ),
      for (final legacyPath in const [
        '/explore', '/feed', '/feed/compose', '/feed/posts/:id',
        '/feed/posts/:id/edit', '/feed/posts/:id/comments',
        '/feed/posts/:id/media/:mediaId', '/inspiration/posts/:id',
      ])
        GoRoute(path: legacyPath, redirect: (_, _) => '/services'),
      GoRoute(
        path: '/search',
        pageBuilder: (context, state) {
          final openFilter = state.uri.queryParameters['filter'] == '1';
          return PageTransitions.slideRightToLeft(
            key: state.pageKey,
            child: CustomerSearchScreen(openFilterOnStart: openFilter),
          );
        },
      ),
      GoRoute(
        path: '/services',
        pageBuilder: (context, state) {
          final categorySlug = state.uri.queryParameters['categorySlug'];
          final categoryName = state.uri.queryParameters['categoryName'];
          return PageTransitions.slideRightToLeft(
            key: state.pageKey,
            child: CategoryServicesScreen(
              initialCategorySlug: categorySlug,
              initialCategoryName: categoryName,
            ),
          );
        },
      ),
      GoRoute(
        path: '/services/detail',
        pageBuilder: (context, state) {
          final service = state.extra is ServiceItemEntity
              ? state.extra! as ServiceItemEntity
              : null;
          final slug = state.uri.queryParameters['slug'] ?? service?.slug ?? '';
          return PageTransitions.slideRightToLeft(
            key: state.pageKey,
            child: ServiceDetailScreen(
              initialService: service,
              serviceSlug: slug,
            ),
          );
        },
      ),
      GoRoute(
        path: '/booking/config',
        pageBuilder: (context, state) {
          final entry = state.extra;
          final providerEntry = entry is ProviderBookingEntry ? entry : null;
          final configEntry = entry is BookingConfigEntry ? entry : null;
          final service = entry is ServiceItemEntity
              ? entry
              : configEntry != null && configEntry.services.isNotEmpty
              ? configEntry.primaryService
              : providerEntry?.service;
          final initialAdditionalServices = configEntry != null
              ? configEntry.additionalServices
              : providerEntry?.additionalServices ?? const <ServiceItemEntity>[];
          if (service == null) {
            return PageTransitions.slideRightToLeft(
              key: state.pageKey,
              child: const Scaffold(
                body: Center(child: Text('Không tìm thấy thông tin dịch vụ')),
              ),
            );
          }
          return PageTransitions.slideRightToLeft(
            key: state.pageKey,
            child: BookingConfigScreen(
              service: service,
              initialAdditionalServices: initialAdditionalServices,
              initialProvider: providerEntry,
            ),
          );
        },
      ),
      GoRoute(
        path: '/booking/providers',
        pageBuilder: (context, state) => PageTransitions.slideRightToLeft(
          key: state.pageKey,
          child: const SelectProviderScreen(),
        ),
      ),
      GoRoute(
        path: '/booking/confirm',
        pageBuilder: (context, state) => PageTransitions.slideRightToLeft(
          key: state.pageKey,
          child: const BookingConfirmationScreen(),
        ),
      ),
      GoRoute(
        path: '/booking/waiting/:id',
        redirect: (_, state) =>
            '/appointments/${state.pathParameters['id'] ?? ''}',
      ),
      GoRoute(
        path: '/notifications',
        pageBuilder: (context, state) => PageTransitions.slideRightToLeft(
          key: state.pageKey,
          child: const NotificationsScreen(),
        ),
      ),
      GoRoute(
        path: '/appointments/:id',
        pageBuilder: (context, state) {
          final orderId = state.pathParameters['id'] ?? '';
          return PageTransitions.slideRightToLeft(
            key: state.pageKey,
            child: CustomerOrderDetailScreen(orderId: orderId),
          );
        },
      ),
      GoRoute(
        path: '/appointments/:id/tracking',
        pageBuilder: (context, state) {
          final orderId = state.pathParameters['id'] ?? '';
          return PageTransitions.slideRightToLeft(
            key: state.pageKey,
            child: CustomerOrderTrackingScreen(orderId: orderId),
          );
        },
      ),
      GoRoute(
        path: '/provider/orders/:id',
        pageBuilder: (context, state) {
          final orderId = state.pathParameters['id'] ?? '';
          return PageTransitions.slideRightToLeft(
            key: state.pageKey,
            child: ProviderOrderExecutionScreen(orderId: orderId),
          );
        },
      ),
      GoRoute(
        path: '/provider/vouchers',
        pageBuilder: (context, state) => PageTransitions.slideRightToLeft(
          key: state.pageKey,
          child: const ProviderVouchersScreen(),
        ),
      ),
      GoRoute(
        path: '/provider/services',
        builder: (_, state) => ProviderServicesScreen(
          initialTab: state.uri.queryParameters['tab'] == 'changes' ? 1 : 0,
        ),
      ),
      GoRoute(
        path: '/provider/services/:id',
        builder: (_, state) =>
            ProviderServiceDetailScreen(id: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/provider/service-changes/new',
        builder: (_, state) => ServiceChangeEditorScreen(
          offeringId: state.uri.queryParameters['offeringId'],
        ),
      ),
      GoRoute(
        path: '/provider/service-changes/:id/edit',
        builder: (_, state) =>
            ServiceChangeEditorScreen(requestId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/provider/service-changes/:id',
        builder: (_, state) =>
            ServiceChangeDetailScreen(id: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/chat/room',
        pageBuilder: (context, state) {
          final extra = state.extra;
          String? conversationId = state.uri.queryParameters['conversationId'];
          String? providerId = state.uri.queryParameters['providerId'];
          String? initialText;
          ChatPeerEntity? peer;

          if (extra is Map<String, dynamic>) {
            conversationId =
                extra['conversationId'] as String? ?? conversationId;
            providerId = extra['providerId'] as String? ?? providerId;
            initialText = extra['initialText'] as String?;
            peer = extra['peer'] as ChatPeerEntity?;
          } else if (extra is ChatPeerEntity) {
            peer = extra;
          }

          return PageTransitions.slideRightToLeft(
            key: state.pageKey,
            child: ChatRoomScreen(
              conversationId: conversationId,
              providerId: providerId,
              peer: peer,
              initialText: initialText,
            ),
          );
        },
      ),
      GoRoute(
        path: '/provider/messages',
        pageBuilder: (context, state) => PageTransitions.slideRightToLeft(
          key: state.pageKey,
          child: const ChatInboxScreen(view: 'provider'),
        ),
      ),
      GoRoute(
        path: '/provider',
        redirect: (context, state) => '/provider/home',
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return ProviderMainScreen(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/provider/home',
                pageBuilder: (context, state) => PageTransitions.fadeTransition(
                  key: state.pageKey,
                  child: const ProviderHomeScreen(),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/provider/orders',
                pageBuilder: (context, state) => PageTransitions.fadeTransition(
                  key: state.pageKey,
                  child: const SharedOrdersHistoryScreen(
                    role: OrdersHistoryRole.provider,
                  ),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/provider/income',
                pageBuilder: (context, state) => PageTransitions.fadeTransition(
                  key: state.pageKey,
                  child: const ProviderIncomeScreen(),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/provider/account',
                pageBuilder: (context, state) => PageTransitions.fadeTransition(
                  key: state.pageKey,
                  child: const PartnerProfileScreen(),
                ),
              ),
            ],
          ),
        ],
      ),
      for (final legacyPath in const ['/provider/explore', '/provider/feed', '/provider/feed-review'])
        GoRoute(path: legacyPath, redirect: (_, _) => '/provider/home'),
      GoRoute(
        path: '/provider/profile',
        redirect: (context, state) => '/provider/account',
      ),
      GoRoute(
        path: '/partner/profile',
        redirect: (context, state) => '/provider/account',
      ),
      GoRoute(
        path: '/providers/:id/public',
        pageBuilder: (context, state) {
          final id = state.pathParameters['id'] ?? '';
          return PageTransitions.slideRightToLeft(
            key: state.pageKey,
            child: PartnerPublicProfileScreen(providerId: id),
          );
        },
      ),
      GoRoute(
        path: '/partner/public/:id',
        redirect: (context, state) =>
            '/providers/${state.pathParameters['id']}/public',
      ),
      GoRoute(
        path: '/provider/schedule',
        pageBuilder: (context, state) => PageTransitions.slideRightToLeft(
          key: state.pageKey,
          child: const ProviderScheduleScreen(),
        ),
      ),
      GoRoute(
        path: '/provider/service-area',
        pageBuilder: (context, state) => PageTransitions.slideRightToLeft(
          key: state.pageKey,
          child: const ProviderServiceAreaScreen(),
        ),
      ),
      GoRoute(
        path: '/profile/guidance',
        builder: (context, state) => const GuidanceHelpScreen(),
      ),
      GoRoute(
        path: '/provider/reviews',
        pageBuilder: (context, state) => PageTransitions.slideRightToLeft(
          key: state.pageKey,
          child: const ProviderReviewsScreen(),
        ),
      ),
      GoRoute(
        path: '/profile/edit',
        pageBuilder: (context, state) => PageTransitions.slideRightToLeft(
          key: state.pageKey,
          child: const EditProfileScreen(),
        ),
      ),
      GoRoute(
        path: '/profile/preferences',
        pageBuilder: (context, state) => PageTransitions.slideRightToLeft(
          key: state.pageKey,
          child: const OnboardingScreen(isEditingPreferences: true),
        ),
      ),
      GoRoute(
        path: '/profile/address',
        pageBuilder: (context, state) => PageTransitions.slideRightToLeft(
          key: state.pageKey,
          child: const AddressListScreen(),
        ),
      ),
      GoRoute(
        path: '/profile/address/create',
        pageBuilder: (context, state) => PageTransitions.slideRightToLeft(
          key: state.pageKey,
          child: const EditAddressScreen(),
        ),
      ),
      GoRoute(
        path: '/profile/address/edit',
        redirect: (context, state) =>
            state.extra is AddressEntity ? null : '/profile/address',
        pageBuilder: (context, state) => PageTransitions.slideRightToLeft(
          key: state.pageKey,
          child: EditAddressScreen(address: state.extra! as AddressEntity),
        ),
      ),
      GoRoute(
        path: '/partner/intro',
        pageBuilder: (context, state) => PageTransitions.slideRightToLeft(
          key: state.pageKey,
          child: const PartnerIntroScreen(),
        ),
      ),
      GoRoute(
        path: '/partner/type',
        redirect: (context, state) => '/partner/intro',
      ),
      GoRoute(
        path: '/partner/info',
        pageBuilder: (context, state) => PageTransitions.slideRightToLeft(
          key: state.pageKey,
          child: const PartnerInfoScreen(),
        ),
      ),
      GoRoute(
        path: '/partner/services',
        pageBuilder: (context, state) => PageTransitions.slideRightToLeft(
          key: state.pageKey,
          child: const PartnerServicesScreen(),
        ),
      ),
      GoRoute(
        path: '/partner/identity',
        pageBuilder: (context, state) => PageTransitions.slideRightToLeft(
          key: state.pageKey,
          child: const PartnerIdentityScreen(),
        ),
      ),
      GoRoute(
        path: '/partner/expertise',
        pageBuilder: (context, state) => PageTransitions.slideRightToLeft(
          key: state.pageKey,
          child: const PartnerExpertiseScreen(),
        ),
      ),
      GoRoute(
        path: '/partner/documents',
        redirect: (context, state) => '/partner/identity',
      ),
      GoRoute(
        path: '/partner/submit',
        pageBuilder: (context, state) => PageTransitions.slideRightToLeft(
          key: state.pageKey,
          child: const PartnerSubmitScreen(),
        ),
      ),
      GoRoute(
        path: '/partner/status',
        pageBuilder: (context, state) => PageTransitions.slideRightToLeft(
          key: state.pageKey,
          child: const PartnerStatusScreen(),
        ),
      ),
      for (final retiredPath in const [
        '/provider/members',
        '/provider/members/:id',
        '/provider/members/:id/services',
        '/provider/members/:id/schedule',
        '/provider/worker/schedule',
        '/provider/worker/collections',
        '/provider/invitations',
        '/provider/memberships/:memberId/verification/:step',
      ])
        GoRoute(path: retiredPath, redirect: (_, _) => '/provider/account'),
      for (final retiredPath in const ['/profile/invitations', '/invitations/:id'])
        GoRoute(path: retiredPath, redirect: (_, _) => '/profile'),
    ],
  );

  ref.onDispose(router.dispose);
  return router;
});
