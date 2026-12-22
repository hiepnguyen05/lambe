import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:mobile/core/theme/app_breakpoints.dart';
import 'package:mobile/core/theme/app_colors.dart';
import 'package:mobile/core/utils/vietnamese_search_utils.dart';
import 'package:mobile/features/customer/booking/domain/entities/provider_booking_entry.dart';
import '../../../home/presentation/providers/home_categories_provider.dart';
import '../../domain/entities/service_item_entity.dart';
import '../providers/recent_searches_provider.dart';
import '../providers/selected_services_provider.dart';
import '../providers/services_list_provider.dart';
import '../widgets/booking_selection_bottom_bar.dart';
import '../widgets/cards/service_shimmer_skeleton.dart';
import '../widgets/category_service_card.dart';
import '../widgets/explore_recent_searches_card.dart';
import '../widgets/explore_search_bar.dart';
import '../widgets/filters/service_price_filter_modal.dart';

class CustomerSearchScreen extends ConsumerStatefulWidget {
  final bool openFilterOnStart;

  const CustomerSearchScreen({
    super.key,
    this.openFilterOnStart = false,
  });

  @override
  ConsumerState<CustomerSearchScreen> createState() =>
      _CustomerSearchScreenState();
}

class _CustomerSearchScreenState extends ConsumerState<CustomerSearchScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  String _searchQuery = '';
  int? _maxPriceAmount;
  Timer? _debounceTimer;

  @override
  void initState() {
    super.initState();
    if (widget.openFilterOnStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openPriceFilter();
      });
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 220), () {
      if (!mounted) return;
      setState(() => _searchQuery = value.trim());
    });
  }

  void _onSubmitted() {
    final trimmed = _searchCtrl.text.trim();
    if (trimmed.isEmpty) return;
    _debounceTimer?.cancel();
    ref.read(recentSearchesProvider.notifier).addSearch(trimmed);
    setState(() => _searchQuery = trimmed);
  }

  void _selectRecentSearch(String query) {
    _debounceTimer?.cancel();
    _searchCtrl.text = query;
    _searchCtrl.selection = TextSelection.collapsed(offset: query.length);
    ref.read(recentSearchesProvider.notifier).addSearch(query);
    setState(() => _searchQuery = query.trim());
    _searchFocus.unfocus();
  }

  void _clearSearch() {
    _debounceTimer?.cancel();
    _searchCtrl.clear();
    setState(() => _searchQuery = '');
    _searchFocus.requestFocus();
  }

  void _openPriceFilter() {
    ServicePriceFilterModal.show(
      context,
      currentMaxPrice: _maxPriceAmount,
      onApply: (price) => setState(() => _maxPriceAmount = price),
    );
  }

  List<ServiceItemEntity> _filterServices(List<ServiceItemEntity> all) {
    final normalizedQuery = VietnameseSearchUtils.normalize(_searchQuery.trim());
    final queryWords = VietnameseSearchUtils.tokenizeNormalized(normalizedQuery);
    return all.where((service) {
      if (_maxPriceAmount != null &&
          _maxPriceAmount! > 0 &&
          service.minPriceAmount > _maxPriceAmount!) {
        return false;
      }
      if (normalizedQuery.isNotEmpty) {
        if (!VietnameseSearchUtils.matchesNormalized(
          service.normalizedSearchIndex,
          normalizedQuery,
          queryWords,
        )) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  void _recordSearchIfNeeded() {
    if (_searchQuery.isNotEmpty) {
      ref.read(recentSearchesProvider.notifier).addSearch(_searchQuery);
    }
  }

  Future<void> _handleToggleService(ServiceItemEntity service) async {
    _recordSearchIfNeeded();
    final notifier = ref.read(selectedServicesProvider.notifier);
    final outcome = notifier.toggle(service);
    if (outcome == ServiceSelectionOutcome.categoryConflict) {
      final currentCategory = notifier.activeCategoryName ?? 'danh mục hiện tại';
      final shouldReplace = await showCategoryConflictDialog(
        context,
        currentCategoryName: currentCategory,
        nextCategoryName: service.category.name,
      );
      if (shouldReplace && mounted) {
        notifier.replaceWith(service);
      }
    } else if (outcome == ServiceSelectionOutcome.maxLimitReached && mounted) {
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
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final horizontalPadding = AppBreakpoints.horizontalPadding(screenWidth);
    final allServicesAsync = ref.watch(allCatalogServicesProvider);
    final categories =
        ref.watch(homeCategoriesProvider).valueOrNull ??
        const <HomeCategoryItem>[];
    final selectedServices = ref.watch(selectedServicesProvider);
    final selectedIds = selectedServices.map((s) => s.id).toSet();
    final hasActiveQueryOrFilter =
        _searchQuery.isNotEmpty || _maxPriceAmount != null;

    return Scaffold(
      backgroundColor: AppColors.surface,
      bottomNavigationBar: BookingSelectionBottomBar(
        items: selectedServices
            .map(
              (s) => SelectedBookingPreviewItem(
                id: s.id,
                name: s.name,
                priceAmount: s.minPriceAmount,
                durationMinutes:
                    s.defaultDurationMinutes > 0 ? s.defaultDurationMinutes : 45,
                categoryName: s.category.name,
              ),
            )
            .toList(),
        showPrice: false,
        ctaLabel: 'Đặt lịch',
        onContinue: () {
          if (selectedServices.isEmpty) return;
          context.push(
            '/booking/config',
            extra: BookingConfigEntry(services: selectedServices),
          );
        },
        onRemoveItem: (id) =>
            ref.read(selectedServicesProvider.notifier).deselectById(id),
        onClearAll: () => ref.read(selectedServicesProvider.notifier).clear(),
      ),
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 20,
            color: AppColors.onSurface,
          ),
          onPressed: () => context.pop(),
        ),
        titleSpacing: 0,
        title: const Text(
          'Tìm kiếm dịch vụ',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: AppColors.onSurface,
          ),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: AppBreakpoints.maxContentWidth(screenWidth),
          ),
          child: Column(
            children: [
              const SizedBox(height: 4),
              ExploreSearchBar(
                controller: _searchCtrl,
                focusNode: _searchFocus,
                autofocus: !widget.openFilterOnStart,
                hasActiveFilter: _maxPriceAmount != null,
                onChanged: _onSearchChanged,
                onClear: _clearSearch,
                onFilterTap: _openPriceFilter,
                onSubmitted: _onSubmitted,
              ),
              const SizedBox(height: 12),
              Expanded(
                child: !hasActiveQueryOrFilter
                    ? _buildSuggestionsView(categories, horizontalPadding)
                    : allServicesAsync.when(
                        loading: () => const SingleChildScrollView(
                          child: ServiceShimmerSkeleton(),
                        ),
                        error: (error, _) => const Center(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Text(
                              'Không thể tải danh sách dịch vụ. Vui lòng thử lại.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: AppColors.textMuted),
                            ),
                          ),
                        ),
                        data: (services) {
                          final filtered = _filterServices(services);
                          if (filtered.isEmpty) {
                            return Center(
                              child: Padding(
                                padding: const EdgeInsets.all(32),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.search_off_rounded,
                                      size: 48,
                                      color: AppColors.outline,
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      'Không tìm thấy dịch vụ phù hợp${_searchQuery.isNotEmpty ? ' cho "$_searchQuery"' : ''}.',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }
                          return CustomScrollView(
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.onDrag,
                            slivers: [
                              SliverPadding(
                                padding: EdgeInsets.fromLTRB(
                                  horizontalPadding,
                                  0,
                                  horizontalPadding,
                                  10,
                                ),
                                sliver: SliverToBoxAdapter(
                                  child: Text(
                                    'Tìm thấy ${filtered.length} dịch vụ',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                ),
                              ),
                              SliverPadding(
                                padding: EdgeInsets.fromLTRB(
                                  horizontalPadding,
                                  0,
                                  horizontalPadding,
                                  24,
                                ),
                                sliver: SliverList.builder(
                                  itemCount: filtered.length,
                                  itemBuilder: (context, index) {
                                    final service = filtered[index];
                                    return CategoryServiceCard(
                                      service: service,
                                      isSelected: selectedIds.contains(
                                        service.id,
                                      ),
                                      onTap: () {
                                        _recordSearchIfNeeded();
                                        context.push(
                                          '/services/detail?slug=${service.slug}',
                                          extra: service,
                                        );
                                      },
                                      onToggleSelect: () =>
                                          _handleToggleService(service),
                                    );
                                  },
                                ),
                              ),
                            ],
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSuggestionsView(
    List<HomeCategoryItem> categories,
    double horizontalPadding,
  ) {
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        ExploreRecentSearchesCard(onSelect: _selectRecentSearch),
        if (categories.isNotEmpty) ...[
          const SizedBox(height: 16),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
            child: const Text(
              'Gợi ý danh mục',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.onSurface,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: categories.take(8).map((category) {
                return ActionChip(
                  label: Text(
                    category.name,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                  backgroundColor: AppColors.surfaceContainerLowest,
                  side: BorderSide(
                    color: AppColors.outlineVariant.withValues(alpha: 0.35),
                  ),
                  onPressed: () => _selectRecentSearch(category.name),
                );
              }).toList(),
            ),
          ),
        ],
      ],
    );
  }
}
