import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:mobile/core/widgets/feedback/app_dialog.dart';
import 'package:mobile/core/widgets/common/lambe_icon_widget.dart';

import '../../domain/entities/booking_draft_entity.dart';
import '../../domain/entities/booking_provider_candidate_entity.dart';
import '../providers/booking_candidates_provider.dart';
import '../providers/booking_draft_provider.dart';
import '../widgets/booking_step_progress_bar.dart';
import '../widgets/provider/booking_provider_card.dart';
import '../widgets/provider/provider_pre_chat_sheet.dart';
import '../widgets/provider/select_provider_bottom_bar.dart';
import '../widgets/provider/select_provider_filter_bar.dart';

import 'package:mobile/core/utils/date_formatters.dart';
import 'package:mobile/features/shared/orders/domain/order_service_item.dart';
import 'package:mobile/features/shared/orders/presentation/widgets/order_services_list.dart';

class SelectProviderScreen extends ConsumerStatefulWidget {
  const SelectProviderScreen({super.key});

  @override
  ConsumerState<SelectProviderScreen> createState() =>
      _SelectProviderScreenState();
}

class _SelectProviderScreenState extends ConsumerState<SelectProviderScreen> {
  static final _slotFormat = AppDateFormats.hmDashDmy;

  BookingProviderCandidateEntity? _selectedCandidate;

  @override
  Widget build(BuildContext context) {
    final draft = ref.watch(bookingDraftProvider);

    if (draft == null) {
      return Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        appBar: AppBar(
          title: const Text('Chọn chuyên viên'),
          centerTitle: true,
          elevation: 0,
          backgroundColor: Colors.white,
        ),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Chưa có thông tin dịch vụ đặt lịch.'),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: () => context.pop(),
                child: const Text('Quay lại'),
              ),
            ],
          ),
        ),
      );
    }

    final candidatesAsync = ref.watch(filteredBookingCandidatesProvider);
    final filterState = ref.watch(candidateFilterProvider);

    final allCandidates = candidatesAsync.valueOrNull ?? [];
    final refreshedSelected = _selectedCandidate == null
        ? null
        : allCandidates
              .where((c) => c.id == _selectedCandidate!.id && c.available)
              .firstOrNull;
    final activeCandidate =
        refreshedSelected ??
        allCandidates.where((c) => c.available).firstOrNull;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text(
          'Chọn chuyên viên',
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
        bottom: const BookingStepProgressBar(currentStep: 2),
      ),
      body: Column(
        children: [
          // Tóm tắt dịch vụ & địa chỉ đang chọn
          _buildServiceSummaryCard(context, draft),

          // Thanh bộ lọc chuyên viên (Gần nhất, Đánh giá cao, Giá thấp, Giá cao)
          const SelectProviderFilterBar(),

          // Danh sách chuyên viên
          Expanded(
            child: candidatesAsync.when(
              loading: () => const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: Color(0xFF0F766E)),
                    SizedBox(height: 14),
                    Text(
                      'Đang tìm chuyên viên phù hợp quanh bạn...',
                      style: TextStyle(
                        fontSize: 13.5,
                        color: Color(0xFF64748B),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              error: (err, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.wifi_off_rounded,
                        size: 48,
                        color: Color(0xFF94A3B8),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Không thể tải danh sách chuyên viên',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF0B1C30),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '$err',
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF64748B),
                        ),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: () =>
                            ref.invalidate(bookingCandidatesProvider),
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('Thử lại'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0F766E),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(100),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              data: (candidates) {
                if (candidates.isEmpty) {
                  return _buildEmptyState(
                    context,
                    filterState.hasActiveFilters,
                    draft.rematchSourceOrderId != null,
                    draft.selectedServices.length,
                  );
                }

                return RefreshIndicator(
                  color: const Color(0xFF0F766E),
                  onRefresh: () => ref
                      .refresh(bookingCandidatesProvider.future)
                      .then<void>((_) {}, onError: (_) {}),
                  child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(
                      parent: BouncingScrollPhysics(),
                    ),
                    slivers: [
                      // Tiêu đề số lượng chuyên viên & nút Xem tất cả
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                        sliver: SliverToBoxAdapter(
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${candidates.length} chuyên viên phù hợp quanh bạn',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF1E293B),
                                  ),
                                ),
                              ),
                              if (filterState.hasActiveFilters)
                                TextButton.icon(
                                  onPressed: () => ref
                                      .read(candidateFilterProvider.notifier)
                                      .reset(),
                                  icon: const Icon(
                                    Icons.refresh_rounded,
                                    size: 14,
                                    color: Color(0xFF0F766E),
                                  ),
                                  label: const Text(
                                    'Xem tất cả',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF0F766E),
                                    ),
                                  ),
                                  style: TextButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),

                      // Danh sách thẻ chuyên viên ảo hóa
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(14, 0, 14, 20),
                        sliver: SliverList.separated(
                          itemCount: candidates.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final candidate = candidates[index];
                            final isSelected =
                                activeCandidate?.id == candidate.id;

                            return BookingProviderCard(
                              key: ValueKey(candidate.id),
                              candidate: candidate,
                              isSelected: isSelected,
                              onSelect: candidate.available
                                  ? () {
                                      setState(() {
                                        _selectedCandidate = candidate;
                                      });
                                    }
                                  : null,
                              onChat: () =>
                                  ProviderPreChatSheet.show(context, candidate),
                              onSelectSlot: draft.rematchSourceOrderId != null
                                  ? null
                                  : (slot) {
                                      ref
                                          .read(bookingDraftProvider.notifier)
                                          .setScheduledAt(slot);
                                      ref.invalidate(bookingCandidatesProvider);
                                      AppDialog.info(
                                        context,
                                        title: 'Đã đổi khung giờ',
                                        message:
                                            'Đã chọn giờ gợi ý: ${_slotFormat.format(slot)}',
                                      );
                                    },
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
      bottomNavigationBar: SelectProviderBottomBar(
        selectedCandidate: activeCandidate,
        servicesCount: draft.selectedServices.length,
        onContinue: () {
          if (activeCandidate != null) {
            _handleProceedToConfirmation(draft, activeCandidate);
          }
        },
      ),
    );
  }

  Widget _buildEmptyState(
    BuildContext context,
    bool hasActiveFilters,
    bool isRematch,
    int servicesCount,
  ) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6F5),
                shape: BoxShape.circle,
                border: Border.all(
                  color: const Color(0xFF0F766E).withValues(alpha: 0.15),
                ),
              ),
              child: const Icon(
                Icons.person_search_rounded,
                size: 36,
                color: Color(0xFF0F766E),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              hasActiveFilters
                  ? 'Không có chuyên viên khớp bộ lọc'
                  : 'Chưa có chuyên viên khả dụng',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: Color(0xFF0B1C30),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              hasActiveFilters
                  ? 'Hãy thử nới lỏng hoặc bỏ bớt các tiêu chí lọc để xem thêm nhiều chuyên viên khác.'
                  : isRematch
                  ? 'Chưa có chuyên viên khác phù hợp với địa chỉ và thời gian của đơn này.'
                  : servicesCount > 1
                  ? 'Hiện chưa có chuyên viên nào cung cấp đồng thời cả $servicesCount dịch vụ bạn đã chọn trong khu vực này. Bạn có thể quay lại điều chỉnh bớt dịch vụ hoặc đổi khung giờ.'
                  : 'Hiện chưa có chuyên viên nào nhận dịch vụ trong bán kính này hoặc các chuyên viên đang bận lịch. Bạn có thể thử thay đổi thời gian hoặc địa chỉ khác.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: Color(0xFF64748B),
                height: 1.45,
              ),
            ),
            const SizedBox(height: 18),
            if (hasActiveFilters)
              ElevatedButton.icon(
                onPressed: () =>
                    ref.read(candidateFilterProvider.notifier).reset(),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Bỏ lọc & Xem tất cả'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F766E),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(100),
                  ),
                ),
              )
            else if (!isRematch)
              ElevatedButton.icon(
                onPressed: () => context.pop(),
                icon: const Icon(Icons.tune_rounded, size: 18),
                label: Text(
                  servicesCount > 1
                      ? 'Điều chỉnh dịch vụ & lịch'
                      : 'Thay đổi cấu hình lịch',
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F766E),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(100),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _handleProceedToConfirmation(
    BookingDraftEntity draft,
    BookingProviderCandidateEntity candidate,
  ) {
    if (!candidate.available ||
        (draft.selectedServices.length > 1 &&
            candidate.providerServiceIds.toSet().length !=
                draft.selectedServices.length)) {
      AppDialog.warning(
        context,
        message: 'Chuyên viên không còn đáp ứng đầy đủ các dịch vụ. Vui lòng tìm lại.',
      );
      ref.invalidate(bookingCandidatesProvider);
      return;
    }
    ref
        .read(bookingDraftProvider.notifier)
        .selectProvider(
          providerId: candidate.id,
          providerServiceId: candidate.providerServiceId,
          providerServiceIds: candidate.providerServiceIds,
          providerDisplayName: candidate.displayName,
          providerAvatarUrl: candidate.avatarUrl,
          providerPriceAmount: candidate.priceAmount,
          providerDistanceKm: candidate.distanceKm,
        );

    context.push('/booking/confirm');
  }

  Widget _buildServiceSummaryCard(
    BuildContext context,
    BookingDraftEntity draft,
  ) {
    final address =
        draft.selectedAddress?.addressLine ??
        draft.inlineAddress?.addressLine ??
        'Tại địa chỉ của bạn';

    final isAsap = draft.bookingType == BookingType.asap;
    final timeText = isAsap
        ? 'Phục vụ ngay'
        : (draft.scheduledAt != null
              ? _slotFormat.format(draft.scheduledAt!)
              : 'Hẹn trước');

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 8, 14, 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: const Color(0xFFF0FDFA),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFCCFBF1)),
            ),
            child: Center(
              child: LambeIconWidget(
                iconStr: draft.service.iconUrl?.isNotEmpty == true
                    ? draft.service.iconUrl
                    : draft.service.category.code,
                size: 20,
                imageSize: 38,
                imageFit: BoxFit.cover,
                color: const Color(0xFF0F766E),
                fallbackIcon: Icons.auto_awesome_rounded,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (draft.selectedServices.length > 1) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    margin: const EdgeInsets.only(bottom: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6F5),
                      borderRadius: BorderRadius.circular(100),
                    ),
                    child: Text(
                      '${draft.selectedServices.length} dịch vụ • ~${draft.estimatedDuration} phút',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0F766E),
                      ),
                    ),
                  ),
                ],
                OrderServicesList(
                  items: draft.selectedServices
                      .map(
                        (s) => OrderServiceItem(
                          s.name,
                          s.minPriceAmount,
                          s.defaultDurationMinutes,
                        ),
                      )
                      .toList(),
                  fallbackServiceName: draft.service.name,
                  compact: true,
                  maxVisible: 3,
                  singleTitleStyle: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0B1C30),
                  ),
                  itemTextStyle: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0B1C30),
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      isAsap ? Icons.bolt_rounded : Icons.access_time_rounded,
                      size: 13,
                      color: isAsap
                          ? const Color(0xFF475569)
                          : const Color(0xFF0F766E),
                    ),
                    const SizedBox(width: 3),
                    Flexible(
                      child: Text(
                        timeText,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: isAsap
                              ? const Color(0xFF475569)
                              : const Color(0xFF0F766E),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const Text(
                      ' • ',
                      style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 11),
                    ),
                    const Icon(
                      Icons.location_on_outlined,
                      size: 12,
                      color: Color(0xFF64748B),
                    ),
                    const SizedBox(width: 2),
                    Expanded(
                      child: Text(
                        address,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF64748B),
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
          const SizedBox(width: 6),
          if (draft.rematchSourceOrderId == null)
            InkWell(
              onTap: () => context.pop(),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Đổi',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0F766E),
                      ),
                    ),
                    SizedBox(width: 2),
                    Icon(
                      Icons.edit_outlined,
                      size: 12,
                      color: Color(0xFF0F766E),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
