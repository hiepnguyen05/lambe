import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/theme/app_colors.dart';
import 'package:mobile/features/customer/ai_consultation/di/ai_consultation_providers.dart';
import 'package:mobile/features/customer/ai_consultation/domain/entities/ai_consultation_entities.dart';
import 'package:mobile/features/customer/ai_consultation/domain/repositories/ai_consultation_repository.dart';
import 'package:mobile/features/customer/ai_consultation/presentation/screens/ai_consultation_screen.dart';
import 'package:mobile/features/customer/ai_consultation/presentation/widgets/ai_message_bubble.dart';
import 'package:mobile/features/customer/ai_consultation/presentation/widgets/ai_provider_suggestions.dart';
import 'package:mobile/features/customer/ai_consultation/presentation/widgets/ai_service_suggestions.dart';

void main() {
  testWidgets('compact provider card keeps both actions usable at 320 px', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 560);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    String? opened;
    String? selected;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AiProviderSuggestions(
            providers: const [
              AiSuggestedProviderEntity(
                id: 'provider',
                displayName: 'Chuyên viên có tên dài để kiểm tra bố cục',
                serviceName: 'Trang điểm tự nhiên',
                distanceKm: 3.5,
                providerServiceId: 'offering',
                serviceId: 'service',
                priceAmount: 600000,
                estimatedTravelFeeAmount: 14000,
                durationMinutes: 60,
                rating: 4,
                reviewCount: 4,
                experienceYears: 5,
                available: true,
              ),
            ],
            onProviderSelected: (provider) => opened = provider.id,
            onBookProvider: (provider) => selected = provider.providerServiceId,
          ),
        ),
      ),
    );

    expect(find.textContaining('60 phút'), findsOneWidget);
    final selectButton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Chọn chuyên viên'),
    );
    expect(
      selectButton.style?.backgroundColor?.resolve({}),
      AppColors.primaryContainer,
    );
    expect(
      selectButton.style?.foregroundColor?.resolve({}),
      AppColors.onPrimary,
    );
    await tester.tap(find.text('Xem hồ sơ'));
    await tester.tap(find.text('Chọn chuyên viên'));
    expect(opened, 'provider');
    expect(selected, 'offering');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'structured recommendations show individual reasons and choose the correct service',
    (tester) async {
      String? selected;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AiServiceSuggestions(
                services: const [
                  AiSuggestedServiceEntity(
                    id: 'first',
                    name: 'Cắt tóc',
                    minPriceAmount: 100000,
                    maxPriceAmount: 150000,
                    relationship: 'EXACT',
                    fitReason: 'Giữ kiểu tóc gọn.',
                  ),
                  AiSuggestedServiceEntity(
                    id: 'second',
                    name: 'Tạo kiểu tóc',
                    minPriceAmount: 120000,
                    maxPriceAmount: 180000,
                    relationship: 'ALTERNATIVE',
                    fitReason: 'Tạo sóng phù hợp buổi tiệc.',
                    tradeoff: 'Không thay thế uốn lâu dài.',
                  ),
                ],
                actionableIds: const {'first', 'second'},
                onServiceSelected: (_) {},
                onFindProvider: (service) => selected = service.id,
              ),
            ),
          ),
        ),
      );
      expect(find.text('Giữ kiểu tóc gọn.'), findsOneWidget);
      expect(find.text('Tạo sóng phù hợp buổi tiệc.'), findsOneWidget);
      expect(find.text('Phương án thay thế'), findsOneWidget);
      expect(find.text('Không thay thế uốn lâu dài.'), findsOneWidget);
      await tester.ensureVisible(find.text('Tìm chuyên viên').last);
      await tester.tap(find.text('Tìm chuyên viên').last);
      expect(selected, 'second');
    },
  );
  testWidgets('service cards show only the supplied recommendations', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AiServiceSuggestions(
            services: const [
              AiSuggestedServiceEntity(
                id: 'haircut',
                name: 'Cắt tóc nam',
                slug: 'cat-toc-nam',
                minPriceAmount: 100000,
                maxPriceAmount: 200000,
              ),
            ],
            onServiceSelected: (_) {},
          ),
        ),
      ),
    );
    expect(find.text('Dịch vụ phù hợp'), findsOneWidget);
    expect(find.text('Cắt tóc nam'), findsOneWidget);
    expect(find.text('Xem danh sách dịch vụ'), findsNothing);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AiServiceSuggestions(
            services: const [],
            onServiceSelected: (_) {},
          ),
        ),
      ),
    );
    expect(find.text('Dịch vụ phù hợp'), findsNothing);
    expect(find.text('Xem danh sách dịch vụ'), findsNothing);
  });

  testWidgets('shows an optimistic message while Gemini is replying', (
    tester,
  ) async {
    final repository = _ScreenFakeRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          aiConsultationRepositoryProvider.overrideWithValue(repository),
        ],
        child: const MaterialApp(home: AiConsultationScreen()),
      ),
    );
    await tester.pump();

    expect(find.text('Bạn đang muốn thay đổi điều gì?'), findsOneWidget);

    await tester.tap(find.text('Gợi ý kiểu tóc đi hẹn hò'));
    await tester.pump();

    expect(find.text('Gợi ý kiểu tóc đi hẹn hò'), findsWidgets);
    expect(find.byKey(const Key('ai-typing-indicator')), findsOneWidget);

    repository.reply.complete(
      const AiConsultationReplyEntity(
        reply: 'Side Part 6/4 là một lựa chọn gọn gàng và tự nhiên.',
        intent: 'CONSULTATION',
        nextAction: 'OFFER_PROVIDER_SEARCH',
        followUpQuestion: 'Tóc hiện tại của bạn dài khoảng bao nhiêu?',
        conversionPrompt: 'Mình có thể tìm chuyên viên phù hợp gần bạn.',
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(
      find.text(
        'Side Part 6/4 là một lựa chọn gọn gàng và tự nhiên.\n'
        'Tóc hiện tại của bạn dài khoảng bao nhiêu?',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('ai-typing-indicator')), findsNothing);
    expect(find.text('Để tư vấn sát hơn'), findsNothing);
    expect(
      find.widgetWithText(
        ActionChip,
        'Tóc hiện tại của bạn dài khoảng bao nhiêu?',
      ),
      findsNothing,
    );
    expect(find.text('Tìm chuyên viên phù hợp'), findsOneWidget);
  });

  testWidgets(
    'interleaves service cards between matching advice segments when multiple services are suggested',
    (tester) async {
      AiSuggestedServiceEntity? tapped;
      const cutService = AiSuggestedServiceEntity(
        id: 'cut-women',
        name: 'Cắt Tóc Nữ Tạo Kiểu',
        slug: 'cat-toc-nu-tao-kieu',
        minPriceAmount: 100000,
        maxPriceAmount: 800000,
      );
      const repairService = AiSuggestedServiceEntity(
        id: 'hair-repair',
        name: 'Phục Hồi Tóc Chuyên Sâu',
        slug: 'phuc-hoi-toc-chuyen-sau',
        minPriceAmount: 200000,
        maxPriceAmount: 1500000,
      );
      final message = AiConsultationMessageEntity(
        id: 'assistant-1',
        role: 'assistant',
        text: 'Với tóc dày và khô xơ, bạn có thể bắt đầu bằng cắt tóc nữ tạo kiểu để tỉa layer nhẹ nhàng. Sau đó kết hợp phục hồi tóc chuyên sâu sẽ giúp sợi tóc mềm mượt hơn.',
        createdAt: DateTime(2026, 12, 19),
        result: const AiConsultationReplyEntity(
          clientMessageId: 'msg-1',
          reply: 'Với tóc dày và khô xơ, bạn có thể bắt đầu bằng cắt tóc nữ tạo kiểu để tỉa layer nhẹ nhàng. Sau đó kết hợp phục hồi tóc chuyên sâu sẽ giúp sợi tóc mềm mượt hơn.',
          intent: 'CONSULTATION',
          nextAction: 'OFFER_PROVIDER_SEARCH',
          suggestedServices: [cutService, repairService],
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AiMessageBubble(
                message: message,
                onRetryMessage: (_) {},
                onRefreshRecommendations: () {},
                onLocationRequested: () {},
                onServiceSelected: (service) => tapped = service,
                onBookingTimeRequested: () {},
                onSavedAddressRequested: () {},
                onFindProviders: () {},
                onProviderSelected: (_) {},
              ),
            ),
          ),
        ),
      );

      final firstTextFinder = find.textContaining('tỉa layer nhẹ nhàng.');
      final secondTextFinder = find.textContaining(
        'giúp sợi tóc mềm mượt hơn.',
      );
      final cutCardFinder = find.text('Cắt Tóc Nữ Tạo Kiểu');
      final repairCardFinder = find.text('Phục Hồi Tóc Chuyên Sâu');

      expect(firstTextFinder, findsOneWidget);
      expect(secondTextFinder, findsOneWidget);
      expect(cutCardFinder, findsOneWidget);
      expect(repairCardFinder, findsOneWidget);

      final firstTextY = tester.getTopLeft(firstTextFinder).dy;
      final cutCardY = tester.getTopLeft(cutCardFinder).dy;
      final secondTextY = tester.getTopLeft(secondTextFinder).dy;
      final repairCardY = tester.getTopLeft(repairCardFinder).dy;

      expect(firstTextY, lessThan(cutCardY));
      expect(cutCardY, lessThan(secondTextY));
      expect(secondTextY, lessThan(repairCardY));

      await tester.tap(repairCardFinder);
      await tester.pump();
      expect(tapped, repairService);
    },
  );

  test('buildInterleavedConsultationBlocks only interleaves cards under paragraphs matching their topic', () {
    const makeupParty = AiSuggestedServiceEntity(
      id: 'makeup-party',
      name: 'Trang Điểm Đi Tiệc',
      minPriceAmount: 60000,
      maxPriceAmount: 600000,
    );
    const nailArt = AiSuggestedServiceEntity(
      id: 'nail-art',
      name: 'Vẽ Nail Nghệ Thuật',
      minPriceAmount: 150000,
      maxPriceAmount: 500000,
    );
    const makeupPhoto = AiSuggestedServiceEntity(
      id: 'makeup-photo',
      name: 'Trang Điểm Chụp Ảnh',
      minPriceAmount: 300000,
      maxPriceAmount: 900000,
    );

    // Makeup paragraph + nail paragraph -> each gets its exact matching card!
    final matchedBlocks = buildInterleavedConsultationBlocks(
      'Bạn có thể chọn lối makeup tone cam đất nhẹ nhàng để gương mặt sắc sảo hơn. Ngoài ra, một bộ nail màu nude đính đá sẽ giúp bàn tay nổi bật.',
      const [makeupParty, nailArt],
    );
    expect(matchedBlocks, isNotNull);
    expect(matchedBlocks!.length, 4);
    expect(
      (matchedBlocks[1] as AiServiceContentBlock).service.id,
      'makeup-party',
    );
    expect((matchedBlocks[3] as AiServiceContentBlock).service.id, 'nail-art');

    // Hair paragraph + nail paragraph with ONLY makeup cards -> do NOT misplace makeup under hair/nail!
    final mismatchedBlocks = buildInterleavedConsultationBlocks(
      'Về tóc, kiểu xoăn sóng lơi bồng bềnh sẽ giúp gương mặt mềm mại hơn. Cuối cùng, hãy chọn bộ nail màu nude đính đá thanh lịch.',
      const [makeupParty, makeupPhoto],
    );
    expect(mismatchedBlocks, isNull);

    expect(
      buildInterleavedConsultationBlocks('Một câu ngắn gọn.', const [
        makeupParty,
        nailArt,
      ]),
      isNull,
    );
    expect(
      buildInterleavedConsultationBlocks('Câu thứ nhất. Câu thứ hai.', const [
        makeupParty,
      ]),
      isNull,
    );
  });
}

class _ScreenFakeRepository implements AiConsultationRepository {
  @override
  Future<AiConsultationReplyEntity> refreshRecommendations({
    required String conversationId,
    required String clientMessageId,
  }) async => throw UnimplementedError();

  final reply = Completer<AiConsultationReplyEntity>();

  @override
  Future<String> createConversation() async => 'conversation-1';

  @override
  Future<void> deleteConversation(String conversationId) async {}

  @override
  Future<void> recordAction({
    required String conversationId,
    required String clientMessageId,
    required String type,
    String? targetId,
  }) async {}

  @override
  Future<List<AiConsultationMessageEntity>> getMessages(
    String conversationId,
  ) async => const [];

  @override
  Future<AiConsultationReplyEntity> sendMessage({
    required String conversationId,
    required String clientMessageId,
    required String text,
    double? latitude,
    double? longitude,
    String? bookingType,
    DateTime? scheduledAt,
    String? customerAddressId,
    String? sourceClientMessageId,
    String? selectedServiceId,
  }) => reply.future;
}
