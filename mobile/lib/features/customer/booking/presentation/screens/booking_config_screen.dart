import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:mobile/core/theme/app_colors.dart';
import 'package:mobile/core/utils/currency_utils.dart';
import 'package:mobile/features/customer/catalog/domain/entities/service_filter_params.dart';
import 'package:mobile/features/customer/catalog/domain/entities/service_item_entity.dart';
import 'package:mobile/features/customer/catalog/presentation/providers/catalog_providers.dart';
import 'package:mobile/features/customer/catalog/presentation/providers/selected_services_provider.dart';
import 'package:mobile/features/customer/catalog/presentation/widgets/booking_selection_bottom_bar.dart';
import 'package:mobile/features/shared/address/di/address_providers.dart';
import 'package:mobile/features/shared/auth/di/auth_providers.dart';
import 'package:mobile/features/shared/guidance/presentation/guidance_trigger.dart';
import 'package:mobile/features/shared/profile/di/partner_profile_providers.dart';

import '../../domain/entities/booking_draft_entity.dart';
import '../../domain/entities/provider_booking_entry.dart';
import '../providers/booking_draft_provider.dart';
import '../widgets/booking_step_progress_bar.dart';
import '../widgets/config/booking_config_address_section.dart';
import '../widgets/config/booking_config_bottom_bar.dart';
import '../widgets/config/booking_config_contact_section.dart';
import '../widgets/config/booking_config_note_section.dart';
import '../widgets/config/booking_config_service_card.dart';
import '../widgets/config/booking_config_time_section.dart';

final _bookingCategoryServicesProvider = FutureProvider.autoDispose
    .family<List<ServiceItemEntity>, String>((ref, slug) {
      return ref
          .watch(catalogRepositoryProvider)
          .getServices(ServiceFilterParams(categorySlug: slug));
    });

class BookingConfigScreen extends ConsumerStatefulWidget {
  final ServiceItemEntity service;
  final List<ServiceItemEntity> initialAdditionalServices;
  final ProviderBookingEntry? initialProvider;

  const BookingConfigScreen({
    super.key,
    required this.service,
    this.initialAdditionalServices = const [],
    this.initialProvider,
  });

  @override
  ConsumerState<BookingConfigScreen> createState() =>
      _BookingConfigScreenState();
}

class _BookingConfigScreenState extends ConsumerState<BookingConfigScreen>
    with WidgetsBindingObserver {
  bool _showMoreServices = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _initDraftIfNeeded();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.initialProvider != null) {
      ref.invalidate(
        publicPartnerProfileProvider(widget.initialProvider!.providerId),
      );
    }
  }

  void _initDraftIfNeeded() {
    final addressesAsync = ref.read(addressNotifierProvider);
    final user = ref.read(authNotifierProvider).valueOrNull;

    final addresses = addressesAsync.valueOrNull ?? [];
    final requestedAddress = widget.initialProvider?.initialCustomerAddressId;
    final defaultAddr = requestedAddress != null
        ? addresses.where((a) => a.id == requestedAddress).firstOrNull
        : widget.initialProvider?.initialBookingType != null
        ? null
        : addresses.isNotEmpty
        ? addresses.firstWhere(
            (a) => a.isDefault,
            orElse: () => addresses.first,
          )
        : null;

    final provider = widget.initialProvider;
    ref
        .read(bookingDraftProvider.notifier)
        .initialize(
          service: widget.service,
          additionalServices: widget.initialAdditionalServices,
          defaultAddress: defaultAddr,
          defaultContactName: user?.fullName,
          defaultContactPhone: user?.phone,
          forceReset: provider != null,
          allowMixedCategories: provider != null,
          aiBookingSource: provider?.aiBookingSource,
        );
    if (provider != null) {
      ref
          .read(bookingDraftProvider.notifier)
          .setDirectProviderOnline(provider.isOnline, initial: true);
      if (provider.initialScheduledAt != null &&
          provider.initialBookingType == 'SCHEDULED') {
        ref
            .read(bookingDraftProvider.notifier)
            .setScheduledAt(provider.initialScheduledAt!);
      }
      ref
          .read(bookingDraftProvider.notifier)
          .selectProvider(
            providerId: provider.providerId,
            providerServiceId: provider.providerServiceId,
            providerServiceIds: provider.resolvedProviderServiceIds,
            providerDisplayName: provider.providerDisplayName,
            providerAvatarUrl: provider.providerAvatarUrl,
            providerPriceAmount: provider.priceAmount,
            assignedMemberId: provider.assignedMemberId,
            assignedMemberName: provider.assignedMemberName,
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Lắng nghe cập nhật danh sách địa chỉ để tự điền nếu vừa tải xong
    ref.listen(addressNotifierProvider, (_, next) {
      final addresses = next.valueOrNull ?? [];
      final currentDraft = ref.read(bookingDraftProvider);
      if (currentDraft != null &&
          currentDraft.customerAddressId == null &&
          addresses.isNotEmpty) {
        final requested = widget.initialProvider?.initialCustomerAddressId;
        if (requested == null &&
            widget.initialProvider?.initialBookingType != null) {
          return;
        }
        final defaultAddr = requested != null
            ? addresses.where((a) => a.id == requested).firstOrNull
            : addresses.firstWhere(
                (a) => a.isDefault,
                orElse: () => addresses.first,
              );
        if (defaultAddr != null) {
          ref
              .read(bookingDraftProvider.notifier)
              .selectSavedAddress(defaultAddr);
        }
      }
    });

    final directProvider = widget.initialProvider;
    if (directProvider != null) {
      ref.listen(publicPartnerProfileProvider(directProvider.providerId), (
        _,
        next,
      ) {
        final current = ref.read(bookingDraftProvider);
        if (current?.providerId != directProvider.providerId) return;
        ref
            .read(bookingDraftProvider.notifier)
            .setDirectProviderOnline(next.valueOrNull?.isOnline ?? false);
      });
    }
    final draft = ref.watch(bookingDraftProvider);

    if (draft == null) {
      return const Scaffold(
        backgroundColor: Color(0xFFF8FAFC),
        body: Center(
          child: CircularProgressIndicator(color: Color(0xFF0F766E)),
        ),
      );
    }

    return GuidanceTrigger(
      tourId: 'customer_booking',
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        appBar: AppBar(
          title: const Text(
            'Cấu hình đặt lịch',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: Color(0xFF0B1C30),
            ),
          ),
          centerTitle: true,
          backgroundColor: Colors.white,
          elevation: 0,
          surfaceTintColor: Colors.transparent,
          leading: IconButton(
            icon: const Icon(
              Icons.arrow_back_ios_new_rounded,
              size: 19,
              color: Color(0xFF0B1C30),
            ),
            onPressed: () => context.pop(),
          ),
          bottom: const BookingStepProgressBar(currentStep: 1),
        ),
        body: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Card danh sách các dịch vụ đã chọn
              BookingConfigServiceCard(
                services: draft.selectedServices,
                priceOverrides:
                    directProvider?.offeringPricesByService ?? const {},
                durationOverrides:
                    directProvider?.offeringDurationsByService ?? const {},
                onRemoveService: draft.selectedServices.length > 1
                    ? (serviceId) {
                        ref
                            .read(bookingDraftProvider.notifier)
                            .removeSelectedService(
                              serviceId,
                              offeringIdsByService:
                                  directProvider?.offeringIdsByService ??
                                  const {},
                              offeringPricesByService:
                                  directProvider?.offeringPricesByService ??
                                  const {},
                            );
                        if (directProvider == null) {
                          ref
                              .read(selectedServicesProvider.notifier)
                              .deselectById(serviceId);
                        }
                      }
                    : null,
              ),
              if (directProvider != null ||
                  draft.service.category.slug.isNotEmpty)
                _buildAdditionalServices(draft),
              const SizedBox(height: 12),

              // Khối thông tin người nhận (Họ tên & Số điện thoại)
              BookingConfigContactSection(draft: draft),
              const SizedBox(height: 12),

              // Khối địa chỉ đón chuyên viên
              GuidanceAnchor(
                id: 'booking_address',
                child: BookingConfigAddressSection(draft: draft),
              ),
              const SizedBox(height: 12),

              // Khối thời gian (Đặt ngay ASAP hoặc Đặt lịch hẹn SCHEDULED)
              GuidanceAnchor(
                id: 'booking_time',
                child: BookingConfigTimeSection(draft: draft),
              ),
              const SizedBox(height: 12),

              // Khối ghi chú cho chuyên viên
              BookingConfigNoteSection(draft: draft),
              const SizedBox(height: 20),
            ],
          ),
        ),
        bottomNavigationBar: BookingConfigBottomBar(
          draft: draft,
          continueToQuote: widget.initialProvider != null,
          durationOverrides:
              directProvider?.offeringDurationsByService ?? const {},
          onContinue: () {
            context.push(
              widget.initialProvider != null
                  ? '/booking/confirm'
                  : '/booking/providers',
            );
          },
        ),
      ),
    );
  }

  Widget _buildAdditionalServices(BookingDraftEntity draft) {
    final direct = widget.initialProvider;
    final options = direct != null
        ? AsyncData(direct.availableServices)
        : ref.watch(
            _bookingCategoryServicesProvider(draft.service.category.slug),
          );
    return options.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => ref.invalidate(
            _bookingCategoryServicesProvider(draft.service.category.slug),
          ),
          icon: const Icon(Icons.refresh_rounded, size: 16),
          label: const Text('Tải thêm dịch vụ cùng danh mục'),
        ),
      ),
      data: (services) {
        final selectedIds = draft.selectedServices.map((s) => s.id).toSet();
        final available = services
            .where(
              (item) =>
                  !selectedIds.contains(item.id) &&
                  (direct == null
                      ? item.category.id == draft.service.category.id
                      : direct.offeringIdsByService.containsKey(item.id)),
            )
            .toList();
        if (available.isEmpty) return const SizedBox.shrink();

        final reachedLimit =
            draft.selectedServices.length >= kMaxSelectedServices;

        return Container(
          margin: const EdgeInsets.only(top: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                onTap: () =>
                    setState(() => _showMoreServices = !_showMoreServices),
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: AppColors.categoryIconBg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          Icons.add_circle_outline_rounded,
                          size: 17,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Thêm dịch vụ ${direct == null ? 'cùng danh mục' : 'của thợ này'} (${draft.selectedServices.length}/$kMaxSelectedServices)',
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF0B1C30),
                              ),
                            ),
                            Text(
                              'Còn ${available.length} dịch vụ có thể thêm',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        _showMoreServices
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        color: const Color(0xFF64748B),
                      ),
                    ],
                  ),
                ),
              ),
              if (_showMoreServices) ...[
                const Divider(height: 1, color: Color(0xFFF1F5F9)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
                  child: Column(
                    children: [
                      for (var i = 0; i < available.length; i++) ...[
                        if (i > 0)
                          const Divider(height: 1, color: Color(0xFFF1F5F9)),
                        _AddableServiceRow(
                          service: available[i],
                          priceAmount:
                              direct?.offeringPricesByService[available[i]
                                  .id] ??
                              available[i].minPriceAmount,
                          durationMinutes:
                              direct?.offeringDurationsByService[available[i]
                                  .id] ??
                              available[i].defaultDurationMinutes,
                          isExactPrice: direct != null,
                          disabled: reachedLimit,
                          onAdd: () {
                            ref
                                .read(bookingDraftProvider.notifier)
                                .toggleAdditionalService(
                                  available[i],
                                  directOfferingId: direct
                                      ?.offeringIdsByService[available[i].id],
                                  offeringPricesByService:
                                      direct?.offeringPricesByService ??
                                      const {},
                                );
                            if (direct == null) {
                              ref
                                  .read(selectedServicesProvider.notifier)
                                  .select(available[i]);
                            }
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _AddableServiceRow extends StatelessWidget {
  final ServiceItemEntity service;
  final int priceAmount;
  final int durationMinutes;
  final bool isExactPrice;
  final bool disabled;
  final VoidCallback onAdd;

  const _AddableServiceRow({
    required this.service,
    required this.priceAmount,
    required this.durationMinutes,
    required this.isExactPrice,
    required this.disabled,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  service.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF0B1C30),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${isExactPrice ? '' : 'từ '}${CurrencyUtils.vndDecimal.format(priceAmount)}đ • ~$durationMinutes phút',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          ServiceSelectToggleButton(
            isSelected: false,
            onTap: disabled ? null : onAdd,
            tooltip: 'Thêm dịch vụ này',
          ),
        ],
      ),
    );
  }
}
