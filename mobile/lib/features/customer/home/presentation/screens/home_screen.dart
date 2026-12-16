import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:mobile/core/location/user_location_provider.dart';
import 'package:mobile/core/theme/app_breakpoints.dart';
import 'package:mobile/features/customer/discovery/presentation/nearby_providers_section.dart';
import 'package:mobile/features/shared/address/di/address_providers.dart';
import 'package:mobile/features/shared/address/domain/entities/address_entity.dart';
import 'package:mobile/features/shared/auth/di/auth_providers.dart';
import 'package:mobile/features/shared/guidance/presentation/guidance_trigger.dart';

import '../providers/home_categories_provider.dart';
import '../widgets/home_chatbot_mascot_fab.dart';
import '../widgets/home_header_app_bar.dart';
import '../widgets/home_location_selector_sheet.dart';
import '../widgets/home_personalization_section.dart';
import '../widgets/home_service_categories_section.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final ScrollController _scrollController = ScrollController();
  String? _selectedLocationMode;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final loc = ref.read(userLocationProvider);
      if (!loc.isLoaded) {
        ref.read(userLocationProvider.notifier).fetchLocation();
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onCategorySelected(HomeCategoryItem category) {
    final encodedName = Uri.encodeComponent(category.name);
    context.push(
      '/services?categorySlug=${category.slug}&categoryName=$encodedName',
    );
  }

  void _showLocationSelector() {
    HomeLocationSelectorSheet.show(
      context,
      selectedLocationMode: _selectedLocationMode,
      onModeChanged: (mode) => setState(() => _selectedLocationMode = mode),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final horizontalPadding = AppBreakpoints.horizontalPadding(screenWidth);

    return GuidanceTrigger(
      tourId: 'customer_home',
      child: Scaffold(
        backgroundColor: const Color(0xFFF8F9FF),
        body: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: AppBreakpoints.maxContentWidth(screenWidth),
            ),
            child: RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(homeCategoriesProvider);
                await ref
                    .read(homeCategoriesProvider.future)
                    .catchError((_) => const <HomeCategoryItem>[]);
              },
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                controller: _scrollController,
                slivers: [
                  // 1. Fixed Header isolated so GPS updates only rebuild the header.
                  _HomeLocationHeaderSliver(
                    selectedLocationMode: _selectedLocationMode,
                    onLocationTap: _showLocationSelector,
                    onNotificationTap: () => context.push('/notifications'),
                  ),

                  // 2. Main Content Container
                  SliverPadding(
                    padding: EdgeInsets.symmetric(
                      horizontal: horizontalPadding,
                    ),
                    sliver: SliverList.list(
                      children: [
                        const SizedBox(height: 12),

                        // Section 1: Greeting + Search & Tune Filter Pill
                        GuidanceAnchor(
                          id: 'customer_search',
                          child: _HomeGreetingSection(
                            onFilterTap: () => context.push('/services'),
                            onSearchTap: () => context.push('/search'),
                          ),
                        ),
                        const SizedBox(height: 20),

                        // Section 2: Core Services (8 items in responsive grid)
                        GuidanceAnchor(
                          id: 'customer_services',
                          child: HomeServiceCategoriesSection(
                            onCategoryTap: _onCategorySelected,
                            onSeeAllTap: () => context.push('/services'),
                          ),
                        ),
                        const SizedBox(height: 20),

                        // Section 3: Nearby Specialists isolated to selected address changes.
                        _HomeNearbySection(
                          selectedLocationMode: _selectedLocationMode,
                        ),
                        const SizedBox(height: 88),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        floatingActionButton: const HomeChatbotMascotFab(),
      ),
    );
  }
}

AddressEntity? _resolveSelectedAddress(
  List<AddressEntity>? addresses,
  UserLocationModel userLocation,
  String? selectedLocationMode,
) {
  final defaultAddress = (addresses != null && addresses.isNotEmpty)
      ? addresses.firstWhere(
          (a) => a.isDefault,
          orElse: () => addresses.first,
        )
      : null;

  final hasValidGps =
      userLocation.isLoaded &&
      userLocation.hasPermission &&
      userLocation.serviceEnabled &&
      userLocation.error == null;

  final isExplicitGps = selectedLocationMode == 'GPS';
  final isExplicitAddress =
      selectedLocationMode != null && selectedLocationMode != 'GPS';

  final shouldUseGps =
      isExplicitGps ||
      (selectedLocationMode == null && (hasValidGps || defaultAddress == null));

  if (isExplicitAddress) {
    if (defaultAddress == null) return null;
    return addresses!.firstWhere(
      (a) => a.id == selectedLocationMode,
      orElse: () => defaultAddress,
    );
  }

  return shouldUseGps ? null : defaultAddress;
}

class _HomeLocationHeaderSliver extends ConsumerWidget {
  final String? selectedLocationMode;
  final VoidCallback onLocationTap;
  final VoidCallback onNotificationTap;

  const _HomeLocationHeaderSliver({
    required this.selectedLocationMode,
    required this.onLocationTap,
    required this.onNotificationTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final addresses = ref.watch(
      addressNotifierProvider.select((state) => state.valueOrNull),
    );
    final userLocation = ref.watch(userLocationProvider);
    final selectedAddress = _resolveSelectedAddress(
      addresses,
      userLocation,
      selectedLocationMode,
    );

    final isUsingGps = selectedAddress == null;
    final locationName = isUsingGps
        ? 'Vị trí hiện tại'
        : (selectedAddress.label ?? 'Địa chỉ đã lưu');
    final addressLine = isUsingGps
        ? (userLocation.isLoaded
              ? (userLocation.addressLine.isNotEmpty
                    ? userLocation.addressLine
                    : (userLocation.district ?? 'Chưa xác định địa chỉ'))
              : 'Đang định vị...')
        : selectedAddress.addressLine;

    return HomeHeaderAppBar(
      locationName: locationName,
      addressLine: addressLine,
      onLocationTap: onLocationTap,
      onNotificationTap: onNotificationTap,
    );
  }
}

class _HomeGreetingSection extends ConsumerWidget {
  final VoidCallback onFilterTap;
  final VoidCallback onSearchTap;

  const _HomeGreetingSection({
    required this.onFilterTap,
    required this.onSearchTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rawName = ref
        .watch(authNotifierProvider.select((state) => state.valueOrNull?.fullName))
        ?.trim();
    final displayName = (rawName != null && rawName.isNotEmpty)
        ? rawName
        : 'Quý khách';

    return HomePersonalizationSection(
      userName: displayName,
      onFilterTap: onFilterTap,
      onSearchTap: onSearchTap,
    );
  }
}

class _HomeNearbySection extends ConsumerWidget {
  final String? selectedLocationMode;

  const _HomeNearbySection({required this.selectedLocationMode});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final addresses = ref.watch(
      addressNotifierProvider.select((state) => state.valueOrNull),
    );
    final hasValidGps = selectedLocationMode == null
        ? ref.watch(
            userLocationProvider.select(
              (loc) =>
                  loc.isLoaded &&
                  loc.hasPermission &&
                  loc.serviceEnabled &&
                  loc.error == null,
            ),
          )
        : false;

    final defaultAddress = (addresses != null && addresses.isNotEmpty)
        ? addresses.firstWhere(
            (a) => a.isDefault,
            orElse: () => addresses.first,
          )
        : null;

    AddressEntity? selectedAddress;
    if (selectedLocationMode == 'GPS') {
      selectedAddress = null;
    } else if (selectedLocationMode != null) {
      selectedAddress = defaultAddress == null
          ? null
          : addresses!.firstWhere(
              (a) => a.id == selectedLocationMode,
              orElse: () => defaultAddress,
            );
    } else {
      selectedAddress = hasValidGps ? null : defaultAddress;
    }

    return NearbyProvidersSection(customerAddressId: selectedAddress?.id);
  }
}
