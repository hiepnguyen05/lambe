import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:mobile/core/location/user_location_provider.dart';
import 'package:mobile/core/theme/app_breakpoints.dart';
import 'package:mobile/core/theme/app_colors.dart';
import 'package:mobile/core/utils/date_formatters.dart';
import 'package:mobile/core/widgets/feedback/app_dialog.dart';
import 'package:mobile/core/widgets/mascot/lambe_mascot.dart';
import 'package:mobile/features/shared/address/di/address_providers.dart';
import 'package:mobile/features/shared/profile/di/partner_profile_providers.dart';
import 'package:mobile/features/customer/catalog/presentation/providers/catalog_providers.dart';
import 'package:mobile/features/customer/booking/domain/entities/provider_booking_entry.dart';
import 'package:mobile/features/customer/booking/presentation/widgets/config/booking_time_sheet.dart';

import '../../application/ai_consultation_notifier.dart';
import '../../di/ai_consultation_providers.dart';
import '../../domain/entities/ai_consultation_entities.dart';
import '../widgets/ai_chat_composer.dart';
import '../widgets/ai_consultation_welcome.dart';
import '../widgets/ai_message_bubble.dart';
import '../widgets/ai_typing_indicator.dart';

class AiConsultationScreen extends ConsumerStatefulWidget {
  final String? initialPrompt;

  const AiConsultationScreen({super.key, this.initialPrompt});

  @override
  ConsumerState<AiConsultationScreen> createState() =>
      _AiConsultationScreenState();
}

class _AiConsultationScreenState extends ConsumerState<AiConsultationScreen>
    with WidgetsBindingObserver {
  final _textController = TextEditingController();
  final _focusNode = FocusNode();
  final _scrollController = ScrollController();
  bool _sentInitialPrompt = false;
  double? _lastLatitude;
  double? _lastLongitude;
  String? _lastAddressId;
  String? _actionSourceId;
  String? _actionServiceId;
  String? _locationResultId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final prompt = widget.initialPrompt?.trim();
      if (!_sentInitialPrompt && prompt != null && prompt.isNotEmpty) {
        _sentInitialPrompt = true;
        _sendText(prompt);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _textController.dispose();
    _focusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(
        ref
            .read(aiConsultationNotifierProvider.notifier)
            .refreshLoadedRecommendations(),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(aiConsultationNotifierProvider);

    ref.listen<AiConsultationState>(aiConsultationNotifierProvider, (
      previous,
      next,
    ) {
      final countChanged = previous?.messages.length != next.messages.length;
      if (countChanged || previous?.isSending != next.isSending) {
        _scrollToLatest();
      }
    });

    final screenWidth = MediaQuery.sizeOf(context).width;

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        toolbarHeight: 62,
        leading: IconButton(
          tooltip: 'Quay lại',
          onPressed: () => context.pop(),
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 20,
            color: AppColors.onSurface,
          ),
        ),
        titleSpacing: 0,
        title: Row(
          children: [
            const LambeMascot(
              size: 40,
              showShadow: false,
              showSparkles: true,
              isPlaying: false,
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Trợ lý làm đẹp',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.onSurface,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                    ),
                  ),
                  SizedBox(height: 2),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: AppColors.activeEmerald,
                          shape: BoxShape.circle,
                        ),
                        child: SizedBox(width: 7, height: 7),
                      ),
                      SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          'Lambe AI • Sẵn sàng tư vấn',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.primary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Bắt đầu cuộc tư vấn mới',
            icon: const Icon(Icons.add_comment_outlined),
            onPressed: state.isInitializing || state.isSending
                ? null
                : () {
                    _lastLatitude = null;
                    _lastLongitude = null;
                    _lastAddressId = null;
                    unawaited(
                      ref
                          .read(aiConsultationNotifierProvider.notifier)
                          .startNewConversation(),
                    );
                  },
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(
            height: 1,
            color: AppColors.surfaceContainerHighest.withValues(alpha: 0.45),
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
              if (state.isInitializing)
                const LinearProgressIndicator(
                  minHeight: 2,
                  color: AppColors.primary,
                  backgroundColor: Color(0xFFEBF5F4),
                ),
              if (state.errorMessage != null)
                _AiErrorBanner(
                  message: state.errorMessage!,
                  canRetry: state.conversationId == null,
                  onRetry: () => ref
                      .read(aiConsultationNotifierProvider.notifier)
                      .retryInitialization(),
                  onDismiss: () => ref
                      .read(aiConsultationNotifierProvider.notifier)
                      .clearError(),
                ),
              Expanded(
                child: state.messages.isEmpty
                    ? SingleChildScrollView(
                        controller: _scrollController,
                        child: AiConsultationWelcome(
                          onPromptSelected: _sendText,
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollController,
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsets.only(top: 14, bottom: 14),
                        itemCount:
                            state.messages.length + (state.isSending ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index == state.messages.length) {
                            return const AiTypingIndicator();
                          }
                          final message = state.messages[index];
                          return AiMessageBubble(
                            message: message,
                            onRefreshRecommendations: () => ref
                                .read(aiConsultationNotifierProvider.notifier)
                                .refreshRecommendations(message.id),
                            onRetryMessage: (id) => ref
                                .read(aiConsultationNotifierProvider.notifier)
                                .retryMessage(id),
                            onLocationRequested: () => _performAction(
                              message,
                              'SELECT_ADDRESS',
                              _sendWithCurrentLocation,
                            ),
                            onServiceSelected: (service) =>
                                _openService(message, service),
                            onFindProviderForService: (service) =>
                                _findForService(message, service),
                            onProviderSelected: (provider) =>
                                _openProvider(message, provider),
                            onBookProvider: (provider) =>
                                _bookProvider(message, provider),
                            onFeedback: (helpful) async {
                              final result = message.result;
                              if (result == null) return;
                              final saved = await ref
                                  .read(aiConsultationNotifierProvider.notifier)
                                  .recordFeedback(result, helpful);
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    saved ? 'Cảm ơn bạn đã góp ý.' : 'Chưa lưu được góp ý. Bạn thử lại nhé.',
                                  ),
                                ),
                              );
                            },
                            onBookingTimeRequested: () => _performAction(
                              message,
                              'SELECT_BOOKING_TIME',
                              () => _chooseBookingTime(
                                message.result?.scheduledAt,
                              ),
                            ),
                            onSuggestedSlot: (slot) => _performAction(
                              message,
                              'SELECT_BOOKING_TIME',
                              () => _sendBookingTime('SCHEDULED', slot),
                            ),
                            onSavedAddressRequested: () => _performAction(
                              message,
                              'SELECT_ADDRESS',
                              _chooseSavedAddress,
                            ),
                            onFindProviders: () => _performAction(
                              message,
                              'FIND_PROVIDER',
                              () => _sendText(
                                'Tìm chuyên viên phù hợp cho dịch vụ này',
                              ),
                            ),
                          );
                        },
                      ),
              ),
              AiChatComposer(
                controller: _textController,
                focusNode: _focusNode,
                enabled: !state.isInitializing && !state.isSending,
                onSend: () => _sendText(_textController.text),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _useRecommendation(
    AiConsultationMessageEntity message, {
    required bool Function(AiConsultationReplyEntity) isValid,
    required ValueChanged<AiConsultationReplyEntity> onValid,
    String? actionType,
    String? targetId,
  }) async {
    final notifier = ref.read(aiConsultationNotifierProvider.notifier);
    final current = ref
        .read(aiConsultationNotifierProvider)
        .messages
        .where((item) => item.id == message.id)
        .firstOrNull;
    if (current == null ||
        current.isRefreshingRecommendations ||
        current.recommendationsRefreshFailed) {
      return;
    }
    final fresh = await notifier.refreshRecommendations(message.id);
    if (!mounted) return;
    final latest = ref
        .read(aiConsultationNotifierProvider)
        .messages
        .where((item) => item.id == message.id)
        .firstOrNull;
    if (fresh != null &&
        (latest == null ||
            latest.isRefreshingRecommendations ||
            !identical(latest.result, fresh))) {
      return;
    }
    if (fresh == null || !isValid(fresh)) {
      await AppDialog.warning(
        context,
        message: fresh == null
            ? 'Chưa thể kiểm tra gợi ý. Bạn hãy thử lại nhé.'
            : 'Gợi ý này không còn khả dụng. Bạn hãy chọn gợi ý mới nhé.',
      );
      return;
    }
    final action = fresh.nextActions
        .where((item) => item.type == actionType && item.targetId == targetId)
        .firstOrNull;
    if (action != null) {
      unawaited(
        notifier.recordAction(fresh, action.type, targetId: action.targetId),
      );
    }
    onValid(fresh);
  }

  Future<void> _openService(
    AiConsultationMessageEntity message,
    AiSuggestedServiceEntity service,
  ) => _useRecommendation(
    message,
    actionType: 'VIEW_SERVICE',
    targetId: service.id,
    isValid: (fresh) =>
        service.id.isNotEmpty &&
        fresh.suggestedServices.any(
          (item) => item.id == service.id && item.slug.isNotEmpty,
        ),
    onValid: (fresh) {
      final selected = fresh.suggestedServices.firstWhere(
        (item) => item.id == service.id,
      );
      context.push(
        '/services/detail?slug=${Uri.encodeComponent(selected.slug)}',
      );
    },
  );

  Future<void> _findForService(
    AiConsultationMessageEntity message,
    AiSuggestedServiceEntity service,
  ) => _useRecommendation(
    message,
    actionType: 'FIND_PROVIDER',
    targetId: service.id,
    isValid: (fresh) => fresh.nextActions.any(
      (action) =>
          action.type == 'FIND_PROVIDER' && action.targetId == service.id,
    ),
    onValid: (fresh) {
      _lastLatitude = null;
      _lastLongitude = null;
      _lastAddressId = null;
      unawaited(
        ref
            .read(aiConsultationNotifierProvider.notifier)
            .sendMessage(
              'Tìm chuyên viên cho ${service.name}',
              sourceClientMessageId: fresh.clientMessageId,
              selectedServiceId: service.id,
            ),
      );
    },
  );

  Future<void> _chooseSavedAddress() async {
    final addresses = ref.read(addressNotifierProvider).valueOrNull ?? [];
    if (addresses.isEmpty) {
      await context.push('/profile/address');
      return;
    }
    final selected = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('Chọn địa chỉ làm dịch vụ')),
            for (final address in addresses)
              ListTile(
                title: Text(address.label ?? address.addressLine),
                subtitle: address.label == null
                    ? null
                    : Text(address.addressLine),
                onTap: () => Navigator.pop(context, address.id),
              ),
          ],
        ),
      ),
    );
    if (!mounted || selected == null) return;
    _lastAddressId = selected;
    _lastLatitude = null;
    _lastLongitude = null;
    await ref
        .read(aiConsultationNotifierProvider.notifier)
        .sendMessage(
          'Tìm chuyên viên tại địa chỉ đã chọn',
          customerAddressId: selected,
          sourceClientMessageId: _actionSourceId,
          selectedServiceId: _actionServiceId,
        );
  }

  Future<void> _bookProvider(
    AiConsultationMessageEntity message,
    AiSuggestedProviderEntity provider,
  ) async {
    await _useRecommendation(
      message,
      actionType: 'CREATE_QUOTE',
      isValid: (fresh) => fresh.suggestedProviders.any(
        (item) =>
            item.available &&
            item.id == provider.id &&
            item.providerServiceId == provider.providerServiceId &&
            item.serviceId != null,
      ),
      onValid: (fresh) async {
        try {
          final conversationId = ref
              .read(aiConsultationNotifierProvider)
              .conversationId;
          final selected = fresh.suggestedProviders.firstWhere(
            (item) =>
                item.id == provider.id &&
                item.providerServiceId == provider.providerServiceId,
          );
          final service = fresh.suggestedServices.firstWhere(
            (item) => item.id == selected.serviceId,
          );
          final profile = await ref
              .read(partnerProfileRepositoryProvider)
              .getPublicProfile(selected.id);
          final offering = profile.services.firstWhere(
            (item) =>
                item.id == selected.providerServiceId &&
                item.serviceId == service.id,
          );
          final catalogService = await ref
              .read(catalogRepositoryProvider)
              .getServiceBySlug(service.slug);
          if (!mounted || catalogService.id != service.id) return;
          if (fresh.bookingType == 'ASAP' && !profile.isOnline) {
            await AppDialog.warning(
              context,
              message: 'Chuyên viên không còn hoạt động ngay lúc này. Bạn có thể chọn thời gian khác.',
            );
            return;
          }
          await context.push(
            '/booking/config',
            extra: ProviderBookingEntry(
              service: catalogService,
              providerId: profile.id,
              providerServiceId: offering.id,
              providerDisplayName: profile.displayName,
              providerAvatarUrl: profile.avatarUrl,
              priceAmount: offering.priceAmount,
              isOnline: profile.isOnline,
              initialCustomerAddressId: fresh.customerAddressId,
              initialBookingType: fresh.bookingType,
              initialScheduledAt: fresh.scheduledAt,
              aiBookingSource:
                  conversationId == null || fresh.clientMessageId.isEmpty
                  ? null
                  : (
                      conversationId: conversationId,
                      clientMessageId: fresh.clientMessageId,
                    ),
            ),
          );
        } catch (_) {
          if (mounted) {
            await AppDialog.warning(
              context,
              message: 'Chưa thể kiểm tra dịch vụ của chuyên viên. Vui lòng thử lại.',
            );
          }
        }
      },
    );
  }

  Future<void> _openProvider(
    AiConsultationMessageEntity message,
    AiSuggestedProviderEntity provider,
  ) => _useRecommendation(
    message,
    isValid: (fresh) =>
        provider.providerServiceId.isNotEmpty &&
        fresh.suggestedProviders.any(
          (item) =>
              item.providerServiceId == provider.providerServiceId &&
              item.id.isNotEmpty,
        ),
    onValid: (fresh) {
      final selected = fresh.suggestedProviders.firstWhere(
        (item) => item.providerServiceId == provider.providerServiceId,
      );
      // Recommendations are snapshots; booking still checks current availability.
      context.push('/providers/${Uri.encodeComponent(selected.id)}/public');
    },
  );

  Future<void> _performAction(
    AiConsultationMessageEntity message,
    String type,
    VoidCallback onValid,
  ) {
    final original = message.result;
    if (original == null) return Future.value();
    final action = original.nextActions
        .where((item) => item.type == type)
        .firstOrNull;
    return _useRecommendation(
      message,
      actionType: type,
      targetId: action?.targetId,
      isValid: (fresh) => action != null
          ? fresh.nextActions.any(
              (item) => item.type == type && item.targetId == action.targetId,
            )
          : fresh.nextAction == original.nextAction,
      onValid: (fresh) {
        if (type == 'SELECT_ADDRESS' || type == 'SELECT_BOOKING_TIME') {
          final serviceId = fresh.selectedServiceId;
          _actionSourceId = serviceId != null ? fresh.clientMessageId : null;
          _actionServiceId = serviceId;
          if (type == 'SELECT_BOOKING_TIME' && serviceId != null) {
            _lastAddressId = fresh.customerAddressId;
            if (_lastAddressId != null ||
                _locationResultId != fresh.clientMessageId) {
              _lastLatitude = null;
              _lastLongitude = null;
            }
            if (_lastAddressId == null && _lastLatitude == null) {
              unawaited(
                AppDialog.warning(
                  context,
                  message: 'Vị trí của gợi ý này chưa được xác nhận lại. Bạn hãy tìm chuyên viên từ thẻ dịch vụ để chọn địa chỉ mới nhé.',
                ),
              );
              return;
            }
          }
        }
        onValid();
      },
    );
  }

  Future<void> _sendText(String text) async {
    final value = text.trim();
    if (value.isEmpty) return;
    _lastLatitude = null;
    _lastLongitude = null;
    _lastAddressId = null;
    _actionSourceId = null;
    _actionServiceId = null;
    _textController.clear();
    _focusNode.unfocus();
    await ref.read(aiConsultationNotifierProvider.notifier).sendMessage(value);
  }

  Future<void> _sendWithCurrentLocation() async {
    final location = await ref
        .read(userLocationProvider.notifier)
        .fetchLocation();
    if (!mounted) return;
    if (!location.hasPermission || location.error != null) {
      AppDialog.error(
        context,
        message: location.error ?? 'Không thể lấy vị trí hiện tại.',
      );
      return;
    }

    await ref
        .read(aiConsultationNotifierProvider.notifier)
        .sendMessage(
          'Tìm chuyên viên phù hợp gần vị trí hiện tại của tôi',
          latitude: location.latitude,
          longitude: location.longitude,
          sourceClientMessageId: _actionSourceId,
          selectedServiceId: _actionServiceId,
        );
    if (!mounted) return;
    _locationResultId = ref
        .read(aiConsultationNotifierProvider)
        .messages
        .lastOrNull
        ?.result
        ?.clientMessageId;
    _lastLatitude = location.latitude;
    _lastLongitude = location.longitude;
    _lastAddressId = null;
  }

  Future<void> _chooseBookingTime(DateTime? initialTime) async {
    _focusNode.unfocus();
    final selection = await showBookingTimeSheet(
      context,
      initialTime: initialTime,
    );
    if (!mounted || selection == null) return;
    await _sendBookingTime(selection.type.toApiValue(), selection.scheduledAt);
  }

  Future<void> _sendBookingTime(String type, DateTime? scheduledAt) async {
    if (scheduledAt != null &&
        scheduledAt.isBefore(DateTime.now().add(const Duration(hours: 1)))) {
      await AppDialog.warning(
        context,
        message: 'Khung giờ này không còn đủ thời gian đặt trước. Bạn chọn giờ khác nhé.',
      );
      return;
    }
    final timeLabel = scheduledAt == null
        ? 'Làm ngay'
        : 'Đặt trước ${AppDateFormats.hmDotDmy.format(scheduledAt.toLocal())}';
    await ref
        .read(aiConsultationNotifierProvider.notifier)
        .sendMessage(
          'Tìm chuyên viên · $timeLabel',
          latitude: _lastLatitude,
          longitude: _lastLongitude,
          customerAddressId: _lastAddressId,
          sourceClientMessageId: _actionSourceId,
          selectedServiceId: _actionServiceId,
          bookingType: type,
          scheduledAt: scheduledAt,
        );
    if (mounted && _lastLatitude != null) {
      _locationResultId = ref
          .read(aiConsultationNotifierProvider)
          .messages
          .lastOrNull
          ?.result
          ?.clientMessageId;
    }
  }

  void _scrollToLatest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
  }
}

class _AiErrorBanner extends StatelessWidget {
  final String message;
  final bool canRetry;
  final VoidCallback onRetry;
  final VoidCallback onDismiss;

  const _AiErrorBanner({
    required this.message,
    required this.canRetry,
    required this.onRetry,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.errorContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 9, 8, 9),
        child: Row(
          children: [
            const Icon(
              Icons.info_outline_rounded,
              color: AppColors.onErrorContainer,
              size: 19,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                message,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.onErrorContainer,
                  fontSize: 12,
                ),
              ),
            ),
            if (canRetry)
              TextButton(onPressed: onRetry, child: const Text('Thử lại'))
            else
              IconButton(
                tooltip: 'Đóng thông báo',
                onPressed: onDismiss,
                icon: const Icon(Icons.close_rounded, size: 19),
              ),
          ],
        ),
      ),
    );
  }
}
