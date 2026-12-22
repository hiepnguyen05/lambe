import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:mobile/core/theme/app_colors.dart';

import '../../domain/entities/ai_consultation_entities.dart';
import 'ai_provider_suggestions.dart';
import 'ai_service_suggestions.dart';

class AiMessageBubble extends StatelessWidget {
  final AiConsultationMessageEntity message;
  final ValueChanged<String> onRetryMessage;
  final VoidCallback onRefreshRecommendations;
  final VoidCallback onLocationRequested;
  final ValueChanged<AiSuggestedServiceEntity> onServiceSelected;
  final VoidCallback onBookingTimeRequested;
  final VoidCallback onSavedAddressRequested;
  final VoidCallback onFindProviders;
  final ValueChanged<AiSuggestedProviderEntity> onProviderSelected;
  final ValueChanged<AiSuggestedServiceEntity>? onFindProviderForService;
  final ValueChanged<AiSuggestedProviderEntity>? onBookProvider;
  final ValueChanged<bool>? onFeedback;
  final ValueChanged<DateTime>? onSuggestedSlot;

  const AiMessageBubble({
    super.key,
    required this.message,
    required this.onRetryMessage,
    required this.onRefreshRecommendations,
    required this.onLocationRequested,
    required this.onServiceSelected,
    required this.onBookingTimeRequested,
    required this.onSavedAddressRequested,
    required this.onFindProviders,
    required this.onProviderSelected,
    this.onFindProviderForService,
    this.onBookProvider,
    this.onFeedback,
    this.onSuggestedSlot,
  });

  @override
  Widget build(BuildContext context) {
    return AbsorbPointer(
      absorbing: message.isRefreshingRecommendations,
      child: message.isUser ? _buildUserTurn(context) : _buildAssistantTurn(),
    );
  }

  Widget _buildUserTurn(BuildContext context) {
    final maxBubbleWidth = MediaQuery.sizeOf(context).width * 0.78;
    return Padding(
      padding: const EdgeInsets.fromLTRB(48, 6, 16, 6),
      child: Align(
        alignment: Alignment.centerRight,
        child: Container(
          constraints: BoxConstraints(maxWidth: maxBubbleWidth),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [AppColors.primary, AppColors.primaryContainer],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(20),
              topRight: Radius.circular(20),
              bottomLeft: Radius.circular(20),
              bottomRight: Radius.circular(6),
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.16),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                message.text,
                style: const TextStyle(
                  color: AppColors.onPrimary,
                  fontSize: 14,
                  height: 1.48,
                ),
              ),
              if (message.isPending) ...[
                const SizedBox(height: 5),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 10,
                      height: 10,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.5,
                        color: AppColors.onPrimary.withValues(alpha: 0.8),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'Đang gửi',
                      style: TextStyle(
                        color: AppColors.onPrimary.withValues(alpha: 0.78),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ],
              if (message.hasError) ...[
                const SizedBox(height: 6),
                TextButton.icon(
                  onPressed: () => onRetryMessage(message.id),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.onPrimary,
                    backgroundColor: Colors.white.withValues(alpha: 0.14),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    minimumSize: const Size(0, 30),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 15),
                  label: const Text(
                    'Thử lại',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAssistantTurn() {
    final result = message.result;
    final reply = message.text.trimRight();
    final followUp = result?.followUpQuestion?.trim() ?? '';
    final advice = followUp.isEmpty || reply.endsWith(followUp)
        ? reply
        : [if (reply.isNotEmpty) reply, followUp].join('\n');
    final showServiceCards =
        result != null &&
        result.suggestedServices.isNotEmpty &&
        result.nextAction != 'SHOW_PROVIDERS' &&
        !(result.selectedServiceId != null &&
            (result.nextAction == 'REQUEST_LOCATION' ||
                result.nextAction == 'REQUEST_BOOKING_TIME'));
    final hasStructuredCards =
        result?.suggestedServices.any(
          (item) => item.relationship != null || item.fitReason != null,
        ) ??
        false;
    final interleavedBlocks = showServiceCards && !hasStructuredCards
        ? buildInterleavedConsultationBlocks(advice, result.suggestedServices)
        : null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.categoryIconBg,
                  border: Border.all(color: AppColors.categoryIconBorder),
                ),
                child: const Icon(
                  Icons.auto_awesome_rounded,
                  size: 13.5,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 7),
              const Text(
                'Trợ lý Lambe',
                style: TextStyle(
                  color: AppColors.primary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.1,
                ),
              ),
              if (result?.degradedMode == true) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceContainer,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'Phản hồi dự phòng',
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLowest,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(6),
                topRight: Radius.circular(20),
                bottomLeft: Radius.circular(20),
                bottomRight: Radius.circular(20),
              ),
              border: Border.all(
                color: AppColors.outlineVariant.withValues(alpha: 0.28),
              ),
              boxShadow: [
                BoxShadow(
                  color: AppColors.onSurface.withValues(alpha: 0.035),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (result != null) ...[
                  if (message.isRefreshingRecommendations)
                    const _RefreshingPill(),
                  if (message.recommendationsRefreshFailed)
                    _RefreshFailedBanner(onRetry: onRefreshRecommendations),
                  if (result.suggestionsExpired)
                    const _ExpiredSuggestionsNote(),
                ],
                if (interleavedBlocks != null)
                  _buildInterleavedBody(interleavedBlocks)
                else ...[
                  _AdviceText(text: advice),
                  if (showServiceCards)
                    AbsorbPointer(
                      absorbing: message.recommendationsRefreshFailed,
                      child: AiServiceSuggestions(
                        services: result.suggestedServices,
                        onServiceSelected: onServiceSelected,
                        actionableIds: result.nextActions
                            .where((a) => a.type == 'FIND_PROVIDER')
                            .map((a) => a.targetId)
                            .whereType<String>()
                            .toSet(),
                        onFindProvider:
                            hasStructuredCards &&
                                result.nextAction == 'OFFER_PROVIDER_SEARCH'
                            ? onFindProviderForService
                            : null,
                      ),
                    ),
                ],
                if (result != null) ...[
                  AbsorbPointer(
                    absorbing: message.recommendationsRefreshFailed,
                    child: AiProviderSuggestions(
                      providers: result.suggestedProviders,
                      onProviderSelected: onProviderSelected,
                      onBookProvider: onBookProvider,
                    ),
                  ),
                  if (result.nextAction == 'REQUEST_LOCATION')
                    _LocationActionPanel(
                      disabled: message.recommendationsRefreshFailed,
                      onCurrentLocation: onLocationRequested,
                      onSavedAddress: onSavedAddressRequested,
                      onDefaultAddress: onFindProviders,
                    ),
                  if (result.nextAction == 'REQUEST_BOOKING_TIME')
                    _BookingTimeActionPanel(
                      disabled: message.recommendationsRefreshFailed,
                      retry: result.bookingType != null,
                      onChooseTime: onBookingTimeRequested,
                    ),
                  if (result.nextAction == 'REQUEST_BOOKING_TIME' &&
                      result.suggestedBookingSlots.isNotEmpty &&
                      onSuggestedSlot != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Khung giờ có thể thử lại (cần xác nhận)',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.textMuted,
                            ),
                          ),
                          Wrap(
                            spacing: 6,
                            children: [
                              for (final slot in result.suggestedBookingSlots)
                                if (slot.isAfter(DateTime.now()))
                                  ActionChip(
                                    label: Text(
                                      '${slot.day}/${slot.month} · ${slot.hour.toString().padLeft(2, '0')}:${slot.minute.toString().padLeft(2, '0')}',
                                    ),
                                    onPressed:
                                        message.recommendationsRefreshFailed
                                        ? null
                                        : () => onSuggestedSlot!(slot),
                                  ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  if (result.nextAction == 'OFFER_PROVIDER_SEARCH' &&
                      result.conversionPrompt?.trim().isNotEmpty == true &&
                      !(hasStructuredCards &&
                          result.nextActions.any(
                            (a) =>
                                a.type == 'FIND_PROVIDER' && a.targetId != null,
                          )))
                    _ConversionOfferCard(
                      prompt: result.conversionPrompt!.trim(),
                      disabled: message.recommendationsRefreshFailed,
                      onFindProviders: onFindProviders,
                    ),
                  if (result.citations.isNotEmpty)
                    _CitationsStrip(
                      citations: result.citations,
                      onOpen: _openCitation,
                    ),
                  if (onFeedback != null && result.clientMessageId.isNotEmpty)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        IconButton(
                          tooltip: 'Tư vấn hữu ích',
                          onPressed: () => onFeedback!(true),
                          icon: const Icon(Icons.thumb_up_outlined, size: 17),
                        ),
                        IconButton(
                          tooltip: 'Tư vấn chưa phù hợp',
                          onPressed: () => onFeedback!(false),
                          icon: const Icon(Icons.thumb_down_outlined, size: 17),
                        ),
                      ],
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInterleavedBody(List<AiConsultationContentBlock> blocks) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < blocks.length; i++)
          switch (blocks[i]) {
            AiTextContentBlock(:final text) => Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 12),
              child: _AdviceText(text: text),
            ),
            AiServiceContentBlock(:final service, :final order) => Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 2),
              child: AbsorbPointer(
                absorbing: message.recommendationsRefreshFailed,
                child: AiServiceCard(
                  service: service,
                  orderBadge: order,
                  onTap: () => onServiceSelected(service),
                ),
              ),
            ),
          },
      ],
    );
  }

  Future<void> _openCitation(String value) async {
    final uri = Uri.tryParse(value.trim());
    if (uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}

class _AdviceText extends StatelessWidget {
  final String text;

  const _AdviceText({required this.text});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: AppColors.onSurface,
        fontSize: 14.2,
        height: 1.56,
        letterSpacing: -0.05,
      ),
    );
  }
}

class _RefreshingPill extends StatelessWidget {
  const _RefreshingPill();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: AppColors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(999),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(
                strokeWidth: 1.8,
                color: AppColors.primary,
              ),
            ),
            SizedBox(width: 8),
            Text(
              'Đang cập nhật gợi ý…',
              style: TextStyle(
                fontSize: 11.5,
                color: AppColors.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RefreshFailedBanner extends StatelessWidget {
  final VoidCallback onRetry;

  const _RefreshFailedBanner({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 8),
        decoration: BoxDecoration(
          color: AppColors.errorContainer.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.error.withValues(alpha: 0.28)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(
                  Icons.sync_problem_rounded,
                  size: 16,
                  color: AppColors.error,
                ),
                SizedBox(width: 7),
                Expanded(
                  child: Text(
                    'Chưa thể kiểm tra gợi ý. Bạn hãy thử lại nhé.',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.onErrorContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            TextButton.icon(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.primary,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: const Size(0, 30),
              ),
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text(
                'Kiểm tra lại gợi ý',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExpiredSuggestionsNote extends StatelessWidget {
  const _ExpiredSuggestionsNote();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.hotBadgeBg.withValues(alpha: 0.78),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: AppColors.starAmber.withValues(alpha: 0.35),
          ),
        ),
        child: const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.info_outline_rounded,
              size: 15,
              color: AppColors.hotBadgeText,
            ),
            SizedBox(width: 7),
            Expanded(
              child: Text(
                'Một số gợi ý hoặc mức giá đã thay đổi. Bạn xem lại lựa chọn mới nhé.',
                style: TextStyle(
                  fontSize: 11.5,
                  color: AppColors.hotBadgeText,
                  height: 1.38,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ConversionOfferCard extends StatelessWidget {
  final String prompt;
  final bool disabled;
  final VoidCallback onFindProviders;

  const _ConversionOfferCard({
    required this.prompt,
    required this.disabled,
    required this.onFindProviders,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: AppColors.outlineVariant.withValues(alpha: 0.35),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              prompt,
              style: const TextStyle(
                color: AppColors.onSurfaceVariant,
                fontSize: 12.5,
                height: 1.44,
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                onPressed: disabled ? null : onFindProviders,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primaryFixed.withValues(
                    alpha: 0.42,
                  ),
                  foregroundColor: AppColors.primary,
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.person_search_rounded, size: 18),
                label: const Text(
                  'Tìm chuyên viên phù hợp',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LocationActionPanel extends StatelessWidget {
  final bool disabled;
  final VoidCallback onCurrentLocation;
  final VoidCallback onSavedAddress;
  final VoidCallback onDefaultAddress;

  const _LocationActionPanel({
    required this.disabled,
    required this.onCurrentLocation,
    required this.onSavedAddress,
    required this.onDefaultAddress,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton.icon(
            onPressed: disabled ? null : onCurrentLocation,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.onPrimary,
              padding: const EdgeInsets.symmetric(vertical: 11),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.my_location_rounded, size: 18),
            label: const Text(
              'Dùng vị trí hiện tại',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              OutlinedButton.icon(
                onPressed: disabled ? null : onSavedAddress,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: BorderSide(
                    color: AppColors.primary.withValues(alpha: 0.28),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 7,
                  ),
                  minimumSize: const Size(0, 34),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: const Icon(Icons.bookmark_outline_rounded, size: 15),
                label: const Text(
                  'Chọn địa chỉ đã lưu',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
              OutlinedButton(
                onPressed: disabled ? null : onDefaultAddress,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.onSurfaceVariant,
                  side: BorderSide(
                    color: AppColors.outlineVariant.withValues(alpha: 0.55),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 7,
                  ),
                  minimumSize: const Size(0, 34),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Text(
                  'Tôi đã chọn địa chỉ mặc định',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BookingTimeActionPanel extends StatelessWidget {
  final bool disabled;
  final bool retry;
  final VoidCallback onChooseTime;

  const _BookingTimeActionPanel({
    required this.disabled,
    required this.retry,
    required this.onChooseTime,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: disabled ? null : onChooseTime,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primaryContainer,
            foregroundColor: AppColors.onPrimary,
            padding: const EdgeInsets.symmetric(vertical: 11),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          icon: const Icon(Icons.schedule_outlined, size: 18),
          label: Text(
            retry ? 'Thử khung giờ khác' : 'Chọn thời gian làm dịch vụ',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
  }
}

class _CitationsStrip extends StatelessWidget {
  final List<AiCitationEntity> citations;
  final ValueChanged<String> onOpen;

  const _CitationsStrip({required this.citations, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: citations
            .take(3)
            .map(
              (citation) => InkWell(
                onTap: () => onOpen(citation.url),
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 210),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4.5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: AppColors.outlineVariant.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.link_rounded,
                        size: 12.5,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          citation.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.primary,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
            .toList(growable: false),
      ),
    );
  }
}
