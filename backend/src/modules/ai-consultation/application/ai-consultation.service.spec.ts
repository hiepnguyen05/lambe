import { NotFoundException, ServiceUnavailableException } from '@nestjs/common';
import { BookingType } from '@prisma/client';
import { AiConsultationService } from './ai-consultation.service';
import { AiMessageProcessingService } from './ai-message-processing.service';
import { AiRecommendationsService } from './ai-recommendations.service';
import type { ConsultationAnalysis } from '../infrastructure/gemini-consultation.service';

const messageId = '11111111-1111-4111-8111-111111111111';

function fixture(
  reply:
    | (Omit<ConsultationAnalysis, 'followUpQuestion'> &
        Partial<Pick<ConsultationAnalysis, 'followUpQuestion'>>)
    | null,
) {
  const prisma = {
    aiConversation: {
      findFirst: jest.fn().mockResolvedValue({ id: 'conversation' }),
      update: jest.fn().mockReturnValue(Promise.resolve()),
    },
    aiMessage: {
      findUnique: jest.fn().mockResolvedValue(null),
      findFirst: jest.fn().mockResolvedValue(null),
      count: jest.fn().mockResolvedValue(0),
      create: jest.fn().mockResolvedValue({ id: 'message' }),
      updateMany: jest.fn().mockResolvedValue({ count: 1 }),
      findMany: jest
        .fn()
        .mockResolvedValue([{ role: 'user', text: 'Tư vấn kiểu tóc đi date' }]),
      update: jest.fn().mockReturnValue(Promise.resolve()),
    },
    service: {
      findMany: jest.fn().mockResolvedValue([
        {
          id: 'service',
          name: 'Cắt tóc nam',
          description: null,
          minPriceAmount: 100000,
          maxPriceAmount: 200000,
          currencyCode: 'VND',
        },
      ]),
    },
    serviceCategory: {
      findMany: jest.fn().mockResolvedValue([]),
    },
    customerAddress: {
      findFirst: jest.fn().mockResolvedValue(null),
    },
    aiActionEvent: {
      create: jest.fn().mockResolvedValue({}),
      findFirst: jest.fn().mockResolvedValue(null),
    },
    aiUsageEntry: {
      count: jest.fn().mockResolvedValue(0),
      create: jest.fn().mockResolvedValue({}),
    },
    $queryRaw: jest.fn().mockResolvedValue([]),
    $transaction: jest.fn(),
  };
  prisma.$transaction.mockImplementation(
    (action: (transaction: unknown) => Promise<unknown>) => action(prisma),
  );
  const gemini = { analyze: jest.fn().mockResolvedValue(reply) };
  const discovery = {
    search: jest
      .fn()
      .mockResolvedValue({ data: [{ id: 'provider', available: true }] }),
  };
  const recommendations = {
    services: jest.fn().mockResolvedValue([
      {
        id: 'service',
        name: 'Cắt tóc nam',
        minPriceAmount: 100000,
        maxPriceAmount: 200000,
        currencyCode: 'VND',
      },
    ]),
    posts: jest.fn().mockResolvedValue([]),
  };
  const service = new AiConsultationService(
    prisma as never,
    gemini as never,
    discovery as never,
    recommendations as never,
    {
      refresh: jest.fn((r: unknown) => Promise.resolve(r)),
      refreshMany: jest.fn((r: unknown[]) => Promise.resolve(r)),
    } as never,
    new AiMessageProcessingService(prisma as never),
  );
  return { service, prisma, gemini, discovery, recommendations };
}

describe('AiConsultationService', () => {
  describe('when makeup is ruined and the customer needs help now', () => {
    const firstTurn = 'Mình bị nước xịt vào mặt, bay hết trang điểm rồi';
    const noKit =
      'Có cách nào lấy lại lớp make không, mình không mang đồ vào đây';
    const makeup = {
      id: 'makeup',
      name: 'Trang điểm đi tiệc',
      slug: 'trang-diem-di-tiec',
      minPriceAmount: 150000,
      maxPriceAmount: 300000,
      currencyCode: 'VND',
    };

    it('offers one real booking option after giving a practical step without cosmetics', async () => {
      const { service, prisma, gemini, discovery, recommendations } =
        fixture(null);
      prisma.aiMessage.findMany.mockResolvedValue([
        { role: 'user', text: noKit },
        { role: 'user', text: firstTurn },
      ]);
      recommendations.services.mockResolvedValue([makeup]);

      const { data } = await service.send('customer', 'conversation', {
        clientMessageId: messageId,
        text: noKit,
      });

      expect(data.reply).toContain('khăn giấy sạch');
      expect(data.reply).toContain('chưa thể dặm lại');
      expect(data.suggestedServices).toEqual([
        expect.objectContaining({ id: makeup.id }),
      ]);
      expect(data.nextAction).toBe('OFFER_PROVIDER_SEARCH');
      expect(data.nextActions).toContainEqual(
        expect.objectContaining({ type: 'FIND_PROVIDER', targetId: makeup.id }),
      );
      expect(data.conversionPrompt).toContain('làm lại makeup');
      expect(gemini.analyze).not.toHaveBeenCalled();
      expect(discovery.search).not.toHaveBeenCalled();
    });

    it('keeps the situation on a short follow-up without repeating an offer already shown', async () => {
      const { service, prisma, recommendations } = fixture(null);
      prisma.aiMessage.findMany.mockResolvedValue([
        { role: 'user', text: 'Gợi ý cách đi' },
        { role: 'user', text: noKit },
        { role: 'user', text: firstTurn },
      ]);
      prisma.aiMessage.findFirst.mockResolvedValue({
        result: {
          suggestedServices: [makeup],
          nextAction: 'OFFER_PROVIDER_SEARCH',
        },
      });
      recommendations.services.mockResolvedValue([makeup]);

      const { data } = await service.send('customer', 'conversation', {
        clientMessageId: messageId,
        text: 'Gợi ý cách đi',
      });

      expect(data.reply).toContain('khăn giấy sạch');
      expect(data.suggestedServices).toEqual([]);
      expect(data.nextActions).toEqual([]);
      expect(data.conversionPrompt).toBeNull();
    });

    it('routes the request for a Lambe professional to the right service without the model', async () => {
      const { service, prisma, gemini, discovery, recommendations } =
        fixture(null);
      const text = 'Sao mày ko gợi ý đặt chuyên viên từ Lambe đến cứu';
      prisma.aiMessage.findMany.mockResolvedValue([
        { role: 'user', text },
        { role: 'user', text: noKit },
        { role: 'user', text: firstTurn },
      ]);
      recommendations.services.mockResolvedValue([makeup]);

      const { data } = await service.send('customer', 'conversation', {
        clientMessageId: messageId,
        text,
      });

      expect(data.intent).toBe('PROVIDER_SEARCH');
      expect(data.nextAction).toBe('REQUEST_LOCATION');
      expect(data.selectedServiceId).toBe(makeup.id);
      expect(data.reply).toContain('địa chỉ');
      expect(data.degradedMode).toBe(false);
      expect(gemini.analyze).not.toHaveBeenCalled();
      expect(discovery.search).not.toHaveBeenCalled();
    });

    it('keeps the offered service when an eligible catalog contains another makeup package', async () => {
      const { service, prisma, recommendations } = fixture(null);
      const text = 'Có ai qua giúp làm lại makeup không?';
      prisma.aiMessage.findMany.mockResolvedValue([
        { role: 'user', text },
        { role: 'user', text: noKit },
        { role: 'user', text: firstTurn },
      ]);
      prisma.aiMessage.findFirst.mockResolvedValue({
        result: {
          suggestedServices: [makeup],
          nextAction: 'OFFER_PROVIDER_SEARCH',
        },
      });
      recommendations.services.mockResolvedValue([
        { ...makeup, id: 'other-makeup' },
        makeup,
      ]);

      const { data } = await service.send('customer', 'conversation', {
        clientMessageId: messageId,
        text,
      });

      expect(data.selectedServiceId).toBe(makeup.id);
      expect(data.nextAction).toBe('REQUEST_LOCATION');
    });

    it('continues giving useful advice when the customer declines and the model is unavailable', async () => {
      const { service, prisma, recommendations } = fixture(null);
      const text = 'Mình không cần đặt chuyên viên, chỉ gợi ý cách xử lý thôi';
      prisma.aiMessage.findMany.mockResolvedValue([
        { role: 'user', text },
        { role: 'user', text: noKit },
        { role: 'user', text: firstTurn },
      ]);

      const { data } = await service.send('customer', 'conversation', {
        clientMessageId: messageId,
        text,
      });

      expect(data.reply).toContain('khăn giấy sạch');
      expect(data.nextActions).toEqual([]);
      expect(data.conversionPrompt).toBeNull();
      expect(recommendations.services).not.toHaveBeenCalled();
    });
  });

  it('chooses the clicked second card, not the newest first recommendation', async () => {
    const { service, prisma, discovery, recommendations } = fixture(null);
    prisma.aiMessage.findUnique
      .mockResolvedValueOnce(null)
      .mockResolvedValueOnce({
        result: {
          suggestedServices: [
            { id: 'a', name: 'Cắt tóc nam' },
            { id: 'b', name: 'Tạo kiểu tóc' },
          ],
          nextActions: [{ type: 'FIND_PROVIDER', targetId: 'b' }],
        },
      });
    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Tìm chuyên viên cho Tạo kiểu tóc',
      sourceClientMessageId: 'old',
      selectedServiceId: 'b',
      latitude: 21,
      longitude: 105,
      bookingType: BookingType.ASAP,
    });
    expect(data.selectedServiceId).toBe('b');
    expect(recommendations.services).not.toHaveBeenCalled();
    expect(discovery.search).toHaveBeenCalledWith(
      'customer',
      expect.objectContaining({ serviceId: 'b' }),
    );
  });
  it('rejects a forged target that was not offered in the source message', async () => {
    const { service, prisma, discovery } = fixture(null);
    prisma.aiMessage.findUnique
      .mockResolvedValueOnce(null)
      .mockResolvedValueOnce({
        result: {
          suggestedServices: [{ id: 'a', name: 'Cắt tóc nam' }],
          nextActions: [{ type: 'FIND_PROVIDER', targetId: 'a' }],
        },
      });
    await expect(
      service.send('customer', 'conversation', {
        clientMessageId: messageId,
        text: 'Tìm chuyên viên',
        sourceClientMessageId: 'old',
        selectedServiceId: 'forged',
      }),
    ).rejects.toThrow('không còn khả dụng');
    expect(discovery.search).not.toHaveBeenCalled();
  });
  it('answers a missing service and introduces a clearly labelled alternative before searching', async () => {
    const { service, recommendations, discovery } = fixture({
      intent: 'CONSULTATION',
      searchTerms: ['Tạo kiểu tóc'],
      reply:
        'Uốn tóc lâu dài và tạo kiểu sóng tạm thời khác nhau về thời gian duy trì.',
      followUpQuestion: null,
    });
    recommendations.services.mockResolvedValueOnce([]).mockResolvedValueOnce([
      {
        id: 'style',
        name: 'Tạo kiểu tóc',
        relationship: 'ALTERNATIVE',
        fitReason: 'Tạo sóng cho buổi tiệc.',
        tradeoff: 'Không thay thế uốn lâu dài.',
      },
    ]);
    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Tôi muốn uốn tóc đi tiệc tối nay',
    });
    expect(data.reply).toContain('khác nhau');
    expect(data.reply).toContain('chưa tìm được dịch vụ đúng');
    expect(data.suggestedServices[0]).toEqual(
      expect.objectContaining({
        id: 'style',
        relationship: 'ALTERNATIVE',
        tradeoff: expect.any(String) as unknown,
      }),
    );
    expect(data.nextActions).toEqual(
      expect.arrayContaining([
        expect.objectContaining({ type: 'FIND_PROVIDER', targetId: 'style' }),
      ]),
    );
    expect(discovery.search).not.toHaveBeenCalled();
  });
  it('does not hide a validated alternative merely because the model asks a styling question', async () => {
    const { service, recommendations } = fixture({
      intent: 'CONSULTATION',
      searchTerms: ['Tạo kiểu tóc'],
      reply: 'Tạo kiểu sóng tạm thời phù hợp với buổi tiệc.',
      followUpQuestion: 'Tóc bạn dài ngang vai hay ngang lưng?',
      recommendations: [
        {
          serviceName: 'Tạo kiểu tóc',
          relationship: 'EXACT',
          fitReason: 'Tạo sóng cho buổi tiệc.',
        },
      ],
    });
    recommendations.services.mockResolvedValueOnce([]).mockResolvedValueOnce([
      {
        id: 'style',
        name: 'Tạo kiểu tóc',
        relationship: 'ALTERNATIVE',
        fitReason: 'Tạo sóng cho buổi tiệc.',
        tradeoff: 'Không thay thế uốn lâu dài.',
      },
    ]);
    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Tôi muốn uốn tóc đi tiệc tối nay',
    });
    expect(data.suggestedServices[0]).toEqual(
      expect.objectContaining({ id: 'style', relationship: 'ALTERNATIVE' }),
    );
    expect(data.followUpQuestion).toContain('ngang vai');
  });
  it('searches providers proactively when consultation is ready and real booking details are supplied', async () => {
    const { service, discovery } = fixture({
      intent: 'CONSULTATION',
      searchTerms: ['Cắt tóc nam'],
      reply: 'Side Part gọn hợp nhu cầu của bạn.',
      followUpQuestion: null,
    });
    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Tôi muốn cắt tóc nam kiểu Side Part',
      customerAddressId: 'address',
      bookingType: BookingType.ASAP,
    });
    expect(data.nextAction).toBe('SHOW_PROVIDERS');
    expect(data.suggestedProviders).toHaveLength(1);
    expect(discovery.search).toHaveBeenCalledWith(
      'customer',
      expect.objectContaining({
        customerAddressId: 'address',
        serviceId: 'service',
      }),
    );
  });
  it('provides real future slot hints rather than booking a busy provider', async () => {
    const { service, discovery } = fixture(null);
    const future = new Date(Date.now() + 3 * 3600000).toISOString();
    discovery.search.mockResolvedValue({
      data: [
        { id: 'busy', available: false, suggestedSlots: [{ startAt: future }] },
      ],
    });
    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Tìm thợ cắt tóc giúp tôi',
      latitude: 21,
      longitude: 105,
      bookingType: BookingType.ASAP,
    });
    expect(data.suggestedProviders).toEqual([]);
    expect(data.suggestedBookingSlots).toEqual([future]);
  });
  it('keeps a service-specific recommendation and action bound to the correct card', async () => {
    const { service, recommendations } = fixture({
      intent: 'CONSULTATION',
      searchTerms: ['Cắt tóc nam'],
      reply: 'Tỉa layer gọn sẽ dễ giữ nếp hơn.',
      followUpQuestion: null,
    });
    recommendations.services.mockResolvedValue([
      {
        id: 'a',
        name: 'Cắt tóc nam',
        minPriceAmount: 100000,
        maxPriceAmount: 200000,
      },
      {
        id: 'b',
        name: 'Tạo kiểu tóc',
        minPriceAmount: 100000,
        maxPriceAmount: 200000,
      },
    ]);
    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Gợi ý dịch vụ làm tóc đi hẹn hò',
    });
    expect(data.nextActions).toEqual(
      expect.arrayContaining([
        { type: 'FIND_PROVIDER', label: 'Tìm chuyên viên', targetId: 'a' },
        { type: 'FIND_PROVIDER', label: 'Tìm chuyên viên', targetId: 'b' },
      ]),
    );
  });
  it('does not advertise a provider search after a refusal', async () => {
    const { service, discovery } = fixture({
      intent: 'CONSULTATION',
      searchTerms: ['Cắt tóc nam'],
      reply: 'Bạn cứ cân nhắc thoải mái.',
    });
    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Thôi để sau, tôi chỉ tham khảo',
    });
    expect(data.suggestedServices).toEqual([]);
    expect(data.conversionPrompt).toBeNull();
    expect(discovery.search).not.toHaveBeenCalled();
  });
  it('never claims that a busy-only provider list is bookable', async () => {
    const { service, discovery } = fixture(null);
    discovery.search.mockResolvedValue({
      data: [{ id: 'busy', available: false }],
    });
    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Tìm thợ cắt tóc giúp tôi',
      latitude: 21,
      longitude: 105,
      bookingType: BookingType.ASAP,
    });
    expect(data.suggestedProviders).toEqual([]);
    expect(data.nextAction).toBe('REQUEST_BOOKING_TIME');
  });
  it('never exposes generated commercial claims through follow-up questions or citations', async () => {
    const { service } = fixture({
      intent: 'CONSULTATION',
      searchTerms: ['Cắt tóc nam'],
      reply: 'Bạn có thể thử Side Part. Giá chỉ ba trăm nghìn đồng.',
      followUpQuestion: 'Bạn muốn dùng voucher GIAMGIA?',
      citations: [{ title: 'Giá chỉ 99k', url: 'https://example.test' }],
    });
    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Tư vấn tóc',
    });
    expect(data.reply).toBe('Bạn có thể thử Side Part.');
    expect(data.followUpQuestion).toBeNull();
    expect(data.citations).toEqual([]);
    expect(data.degradedMode).toBe(false);
  });
  it.each([
    'Tìm thợ cắt tóc giúp tôi',
    'Cắt tóc giá bao nhiêu?',
    'Tôi có nên nuôi mèo?',
  ])(
    'does not send deterministic operational or unrelated requests to Gemini: %s',
    async (text) => {
      const { service, gemini } = fixture(null);
      await service.send('customer', 'conversation', {
        clientMessageId: messageId,
        text,
      });
      expect(gemini.analyze).not.toHaveBeenCalled();
    },
  );
  it('keeps style consultation focused on advice', async () => {
    const { service, discovery } = fixture({
      intent: 'PROVIDER_SEARCH',
      searchTerms: ['Cắt tóc nam'],
      reply: 'Với mặt tròn, Side Part 6/4 giúp phần đỉnh có độ phồng tự nhiên.',
    });
    const result = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Tư vấn kiểu tóc đi date',
      latitude: 21,
      longitude: 105,
    });
    expect(result.data.intent).toBe('CONSULTATION');
    expect(result.data.reply).toContain('Side Part');
    expect(result.data.suggestedProviders).toEqual([]);
    expect(discovery.search).not.toHaveBeenCalled();
    expect(result.data.suggestedServices).toEqual([]);
    expect(result.data.nextAction).toBe('CONTINUE_CONSULTATION');
    expect(result.data.conversionPrompt).toBeNull();
  });

  it('continues provider search when the customer accepts the previous offer', async () => {
    const { service, prisma, discovery } = fixture({
      intent: 'PROVIDER_SEARCH',
      searchTerms: ['Cắt tóc nam'],
      reply: 'Mình sẽ tìm chuyên viên phù hợp cho bạn.',
    });
    prisma.aiMessage.findFirst.mockResolvedValue({
      result: { nextAction: 'OFFER_PROVIDER_SEARCH' },
    });

    const result = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Được',
    });

    expect(result.data.intent).toBe('PROVIDER_SEARCH');
    expect(result.data.nextAction).toBe('REQUEST_LOCATION');
    expect(result.data.reply).toContain('địa chỉ');
    expect(discovery.search).not.toHaveBeenCalled();
  });

  it.each(['Đặt kiểu gì', 'Tìm cho tôi'])(
    'continues with the offered service and asks for the location when the customer says "%s"',
    async (text) => {
      const { service, prisma, gemini, discovery, recommendations } = fixture(null);
      prisma.aiMessage.findFirst.mockResolvedValue({
        result: {
          nextAction: 'OFFER_PROVIDER_SEARCH',
          suggestedServices: [{ id: 'service', name: 'Cắt tóc nam' }],
        },
      });

      const { data } = await service.send('customer', 'conversation', {
        clientMessageId: messageId,
        text,
      });

      expect(data.selectedServiceId).toBe('service');
      expect(data.nextAction).toBe('REQUEST_LOCATION');
      expect(data.nextActions).toContainEqual({
        type: 'SELECT_ADDRESS',
        label: 'Chọn địa chỉ',
      });
      expect(data.suggestedProviders).toEqual([]);
      expect(gemini.analyze).not.toHaveBeenCalled();
      expect(discovery.search).not.toHaveBeenCalled();
      expect(recommendations.services).toHaveBeenCalledWith(
        [],
        expect.any(Object),
        expect.objectContaining({ contextTerms: ['Cắt tóc nam'], reuseContext: true }),
      );
    },
  );

  it('does not infer a choice when the customer says “Được” to two style options', async () => {
    const { service, prisma, gemini, discovery } = fixture(null);
    prisma.aiMessage.findFirst.mockResolvedValue({
      result: {
        nextAction: 'CONTINUE_CONSULTATION',
        followUpQuestion: 'Bạn muốn nhấn vào mắt hay chỉnh lại chân mày?',
      },
    });
    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Được',
    });
    expect(data.reply).toBe('Bạn thích phương án nào trong hai lựa chọn đó hơn?');
    expect(data.suggestedServices).toEqual([]);
    expect(gemini.analyze).not.toHaveBeenCalled();
    expect(discovery.search).not.toHaveBeenCalled();
  });

  it('acknowledges “Tốt” without repeating a service offer', async () => {
    const { service, prisma, gemini, discovery } = fixture(null);
    prisma.aiMessage.findFirst.mockResolvedValue({
      result: {
        nextAction: 'OFFER_PROVIDER_SEARCH',
        suggestedServices: [{ id: 'service', name: 'Cắt tóc nam' }],
      },
    });
    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Tốt',
    });
    expect(data.suggestedServices).toEqual([]);
    expect(data.nextActions).toEqual([]);
    expect(gemini.analyze).not.toHaveBeenCalled();
    expect(discovery.search).not.toHaveBeenCalled();
  });

  it('responds with de-escalation when the customer is about to confront someone', async () => {
    const { service, gemini, recommendations } = fixture(null);
    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Tao chuẩn bị đi đánh ghen',
    });
    expect(data.reply).toContain('tránh xô xát');
    expect(data.nextActions).toEqual([]);
    expect(data.consultationContext?.safetyHold).toBe(true);
    expect(gemini.analyze).not.toHaveBeenCalled();
    expect(recommendations.services).not.toHaveBeenCalled();
  });

  it('keeps the selected service when location is sent in the next message', async () => {
    const { service, prisma, discovery } = fixture({
      intent: 'PROVIDER_SEARCH',
      searchTerms: [],
      reply: 'Mình sẽ dùng vị trí hiện tại của bạn.',
    });
    prisma.aiMessage.findFirst.mockResolvedValue({
      result: {
        nextAction: 'REQUEST_LOCATION',
        suggestedServices: [{ name: 'Cắt tóc nam' }],
      },
    });

    const result = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Tìm chuyên viên phù hợp gần vị trí hiện tại của tôi',
      latitude: 21,
      longitude: 105,
      bookingType: BookingType.ASAP,
    });

    expect(result.data.nextAction).toBe('SHOW_PROVIDERS');
    expect(discovery.search).toHaveBeenCalledWith(
      'customer',
      expect.objectContaining({ serviceId: 'service' }),
    );
  });

  it('greets using categories with active services without asking Gemini to pick topics', async () => {
    const { service, gemini, prisma } = fixture({
      intent: 'CONSULTATION',
      searchTerms: ['Cắt tóc nam'],
      reply: 'Bên mình có dịch vụ tạo mẫu tóc.',
      followUpQuestion: 'Bạn muốn tạo mẫu tóc không?',
    });
    prisma.serviceCategory.findMany.mockResolvedValue([
      { name: 'Trang Điểm' },
      { name: 'Làm Nail' },
    ]);
    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Chào mày',
    });
    expect(data.reply).toContain('Trang Điểm và Làm Nail');
    expect(data.reply).not.toContain('tóc');
    expect(data.followUpQuestion).toBeNull();
    expect(data.suggestedServices).toEqual([]);
    expect(gemini.analyze).not.toHaveBeenCalled();
    expect(prisma.serviceCategory.findMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { status: 'ACTIVE', services: { some: { status: 'ACTIVE' } } },
      }),
    );
    expect(prisma.service.findMany).not.toHaveBeenCalled();
    expect(data.conversionPrompt).toBeNull();
  });

  it('does not fill an empty catalog overview with model suggestions', async () => {
    const { service, gemini } = fixture(null);
    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Bên Lambe có những dịch vụ gì?',
    });
    expect(data.reply).toContain('chưa có dịch vụ đang hoạt động');
    expect(data.suggestedServices).toEqual([]);
    expect(gemini.analyze).not.toHaveBeenCalled();
  });

  it.each([
    'Bên mình có cắt tóc nam không?',
    'Có làm tóc không?',
  ])('checks active services before answering "%s"', async (text) => {
    const { service, gemini, prisma, recommendations } = fixture({
      intent: 'CONSULTATION',
      searchTerms: ['Cắt tóc nam'],
      reply: 'Bên mình có cắt tóc nam.',
      followUpQuestion: 'Bạn muốn đặt cắt tóc không?',
    });
    prisma.service.findMany.mockResolvedValue([]);
    const realRecommendations = new AiRecommendationsService(prisma as never);
    recommendations.services.mockImplementation(
      realRecommendations.services.bind(realRecommendations),
    );
    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text,
    });
    expect(data.reply).toContain('chưa có dịch vụ khớp');
    expect(data.suggestedServices).toEqual([]);
    expect(data.followUpQuestion).toBeNull();
    expect(gemini.analyze).not.toHaveBeenCalled();
    expect(prisma.service.findMany).toHaveBeenCalledTimes(1);
  });

  it('confirms availability and shows the actual catalog entry when it matches', async () => {
    const { service, gemini } = fixture(null);
    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Bên mình có cắt tóc nam không?',
    });
    expect(data.reply).toContain('Lambe hiện có gói Cắt tóc nam');
    expect(data.suggestedServices).toEqual([
      expect.objectContaining({ name: 'Cắt tóc nam' }),
    ]);
    expect(gemini.analyze).not.toHaveBeenCalled();
  });

  it('keeps general beauty advice while removing invented Lambe offerings', async () => {
    const { service, prisma } = fixture({
      intent: 'CONSULTATION',
      searchTerms: [],
      reply: 'Bạn có thể thử kiểu Side Part. Lambe có dịch vụ tạo mẫu tóc.',
      followUpQuestion: 'Bạn muốn dùng dịch vụ tạo mẫu tóc của Lambe không?',
    });
    prisma.service.findMany.mockResolvedValue([]);
    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Tư vấn kiểu tóc phù hợp',
    });
    expect(data.reply).toBe('Bạn có thể thử kiểu Side Part.');
    expect(data.suggestedServices).toEqual([]);
    expect(data.followUpQuestion).toBeNull();
  });

  it('answers a short catalog question from the previous offer even without an explicit user topic', async () => {
    const { service, prisma, gemini, recommendations } = fixture(null);
    prisma.aiMessage.findMany.mockResolvedValue([
      { role: 'user', text: 'Có dịch vụ nào không' },
      { role: 'assistant', text: 'Bạn có thể cân nhắc cắt tỉa nhẹ.' },
    ]);
    prisma.aiMessage.findFirst.mockResolvedValue({
      result: { suggestedServices: [{ id: 'service', name: 'Cắt tóc nam' }] },
    });
    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Có dịch vụ nào không',
    });
    expect(data.reply).toContain('Lambe hiện có gói Cắt tóc nam');
    expect(data.nextAction).toBe('OFFER_PROVIDER_SEARCH');
    expect(recommendations.services).toHaveBeenCalledWith(
      [],
      expect.any(Object),
      expect.objectContaining({
        contextTerms: ['Cắt tóc nam'],
        reuseContext: true,
      }),
    );
    expect(gemini.analyze).not.toHaveBeenCalled();
  });

  it('asks the customer what to prepare when they only mention Tết', async () => {
    const { service, prisma, gemini } = fixture(null);
    prisma.aiMessage.findMany.mockResolvedValue([
      { role: 'user', text: 'Sắp tết rồi' },
    ]);
    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Sắp tết rồi',
    });
    expect(data.reply).toContain('Bạn muốn chuẩn bị phần nào trước');
    expect(data.suggestedServices).toEqual([]);
    expect(gemini.analyze).not.toHaveBeenCalled();
  });

  it('reads a correction as a hair request and reports when the catalog has no hair services', async () => {
    const { service, prisma, gemini, recommendations } = fixture(null);
    prisma.service.findMany.mockResolvedValue([]);
    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Không tôi muốn làm tóc cơ',
    });
    expect(data.reply).toContain('Lambe hiện chưa có dịch vụ làm tóc');
    expect(data.suggestedServices).toEqual([]);
    expect(gemini.analyze).not.toHaveBeenCalled();
    expect(recommendations.services).not.toHaveBeenCalled();
  });

  it('respects the model asking for more detail without service suggestions', async () => {
    const { service, recommendations } = fixture({
      intent: 'CONSULTATION',
      searchTerms: [],
      reply: 'Mình có thể tư vấn theo phong cách bạn thích.',
      followUpQuestion: 'Bạn trang điểm cho dịp nào?',
    });
    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Tư vấn makeup',
    });
    expect(data.suggestedServices).toEqual([]);
    expect(recommendations.services).not.toHaveBeenCalled();
  });

  it('passes previous services and the reference price for cheaper follow-ups', async () => {
    const { service, recommendations, prisma } = fixture(null);
    prisma.aiMessage.findFirst.mockResolvedValue({
      result: {
        suggestedServices: [
          { name: 'Cắt tóc nam cao cấp', minPriceAmount: 350000 },
        ],
      },
    });
    await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Có loại nào rẻ hơn không?',
    });
    expect(recommendations.services).toHaveBeenCalledWith(
      [],
      expect.objectContaining({ text: 'Có loại nào rẻ hơn không?' }),
      {
        contextTerms: ['Cắt tóc nam cao cấp'],
        referencePrice: 350000,
        reuseContext: false,
      },
    );
  });

  it('never retries an unrelated previous service when a new provider request has no match', async () => {
    const { service, recommendations, prisma, discovery } = fixture(null);
    prisma.aiMessage.findFirst.mockResolvedValue({
      result: {
        nextAction: 'OFFER_PROVIDER_SEARCH',
        suggestedServices: [{ name: 'Cắt tóc nam' }],
      },
    });
    recommendations.services.mockResolvedValue([]);
    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Tìm thợ trang điểm cô dâu',
    });
    expect(recommendations.services).toHaveBeenCalledTimes(1);
    expect(recommendations.services).toHaveBeenCalledWith(
      [],
      expect.objectContaining({ text: 'Tìm thợ trang điểm cô dâu' }),
      {},
    );
    expect(data.suggestedServices).toEqual([]);
    expect(discovery.search).not.toHaveBeenCalled();
  });

  it('does not answer an out-of-scope question', async () => {
    const { service, prisma, discovery } = fixture({
      intent: 'OUT_OF_SCOPE',
      searchTerms: [],
      reply: 'Bạn nên nuôi mèo vì mèo rất đáng yêu.',
    });

    const result = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Tôi có nên nuôi mèo không?',
    });

    expect(result.data.intent).toBe('OUT_OF_SCOPE');
    expect(result.data.reply).not.toContain('nên nuôi mèo');
    expect(result.data.reply).toContain('làm đẹp');
    expect(result.data.suggestedServices).toEqual([]);
    expect(prisma.service.findMany).not.toHaveBeenCalled();
    expect(discovery.search).not.toHaveBeenCalled();
  });

  it.each([
    'Tôi có nên nuôi mèo không?',
    'Ngày mai nên ăn gì?',
    'Thời tiết hôm nay thế nào?',
  ])(
    'rejects outside topic even when Gemini is unavailable: %s',
    async (question) => {
      const { service, discovery } = fixture(null);
      const result = await service.send('customer', 'conversation', {
        clientMessageId: messageId,
        text: question,
      });
      expect(result.data.intent).toBe('OUT_OF_SCOPE');
      expect(result.data.suggestedPosts).toEqual([]);
      expect(discovery.search).not.toHaveBeenCalled();
    },
  );

  it('does not repeat invented prices from the model', async () => {
    const { service } = fixture({
      intent: 'CONSULTATION',
      searchTerms: ['Cắt tóc nam'],
      reply: 'Tóc Side Part phù hợp, giá thợ là 99k.',
    });
    const result = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Tư vấn kiểu tóc đi date',
    });
    expect(result.data.reply).not.toContain('99k');
    expect(result.data.suggestedProviders).toEqual([]);
  });

  it('uses actual services and discovery only after an explicit provider request', async () => {
    const { service, discovery } = fixture({
      intent: 'PROVIDER_SEARCH',
      searchTerms: ['Cắt tóc nam'],
      reply: 'Tôi đã tìm được thợ.',
    });
    const result = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Tìm thợ cắt tóc giúp tôi',
      latitude: 21,
      longitude: 105,
      bookingType: BookingType.ASAP,
    });
    expect(result.data.suggestedServices).toHaveLength(1);
    expect(result.data.suggestedProviders).toEqual([
      expect.objectContaining({
        id: 'provider',
        available: true,
        fitReason: expect.any(String) as unknown,
      }),
    ]);
    expect(discovery.search).toHaveBeenCalledWith(
      'customer',
      expect.objectContaining({ serviceId: 'service' }),
    );
  });

  it('uses only the current customer default address and asks for time first', async () => {
    const { service, prisma, discovery } = fixture({
      intent: 'PROVIDER_SEARCH',
      searchTerms: ['Cắt tóc nam'],
      reply: 'Mình sẽ tìm thợ.',
    });
    prisma.customerAddress.findFirst.mockResolvedValue({ id: 'my-default' });
    const result = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Tìm thợ cắt tóc giúp tôi',
    });
    expect(prisma.customerAddress.findFirst).toHaveBeenCalledWith({
      where: { userId: 'customer', isDefault: true },
      select: { id: true },
    });
    expect(result.data.nextAction).toBe('REQUEST_BOOKING_TIME');
    expect(discovery.search).not.toHaveBeenCalled();
  });

  it('rejects access to someone else conversation', async () => {
    const { service, prisma, gemini } = fixture(null);
    prisma.aiConversation.findFirst.mockResolvedValue(null);
    await expect(
      service.send('other', 'conversation', {
        clientMessageId: messageId,
        text: 'Xin chào',
      }),
    ).rejects.toThrow('Không tìm thấy hội thoại');
    expect(gemini.analyze).not.toHaveBeenCalled();
  });

  it('replays the result without calling Gemini twice', async () => {
    const { service, prisma, gemini } = fixture(null);
    prisma.aiMessage.findUnique.mockResolvedValue({
      text: 'Xin chào',
      result: { reply: 'Chào bạn' },
    });
    const result = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Xin chào',
    });
    expect(result.data).toEqual({ reply: 'Chào bạn' });
    expect(gemini.analyze).not.toHaveBeenCalled();
  });

  it('releases a failed claim so the same message can be retried', async () => {
    const { service, prisma, recommendations } = fixture(null);
    prisma.aiMessage.findUnique
      .mockResolvedValueOnce(null)
      .mockResolvedValueOnce({
        text: 'Cắt tóc giá bao nhiêu?',
        result: null,
        processingToken: null,
        processingStartedAt: null,
      });
    recommendations.services.mockRejectedValueOnce(
      new Error('Catalog unavailable'),
    );

    const input = {
      clientMessageId: messageId,
      text: 'Cắt tóc giá bao nhiêu?',
    };
    await expect(
      service.send('customer', 'conversation', input),
    ).rejects.toThrow('Catalog unavailable');
    expect(prisma.aiMessage.updateMany).toHaveBeenCalledWith(
      expect.objectContaining({
        data: { processingToken: null, processingStartedAt: null },
      }),
    );
    await expect(
      service.send('customer', 'conversation', input),
    ).resolves.toEqual(expect.objectContaining({ success: true }));
  });

  it('reclaims a message left behind by a stopped worker', async () => {
    const { service, prisma } = fixture(null);
    prisma.aiMessage.findUnique.mockResolvedValue({
      text: 'Cắt tóc giá bao nhiêu?',
      result: null,
      processingToken: 'old-worker',
      processingStartedAt: new Date(Date.now() - 6 * 60_000),
    });
    await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Cắt tóc giá bao nhiêu?',
    });
    expect(prisma.aiMessage.update).toHaveBeenCalledTimes(1);
  });

  it('rejects a duplicate while the first request is still processing', async () => {
    const { service, prisma, gemini } = fixture(null);
    prisma.aiMessage.findUnique.mockResolvedValue({
      text: 'Tư vấn tóc',
      result: null,
      processingToken: 'active-worker',
      processingStartedAt: new Date(),
    });
    await expect(
      service.send('customer', 'conversation', {
        clientMessageId: messageId,
        text: 'Tư vấn tóc',
      }),
    ).rejects.toThrow('Tin nhắn đang được xử lý');
    expect(gemini.analyze).not.toHaveBeenCalled();
  });

  it('enforces persisted daily usage independently of message rows', async () => {
    const { service, prisma, gemini } = fixture(null);
    prisma.aiUsageEntry.count.mockResolvedValue(50);
    await expect(
      service.send('customer', 'conversation', {
        clientMessageId: messageId,
        text: 'Tư vấn tóc',
      }),
    ).rejects.toMatchObject({ status: 429 });
    expect(prisma.aiMessage.create).not.toHaveBeenCalled();
    expect(gemini.analyze).not.toHaveBeenCalled();
  });

  it('does not save a reply when the processing claim has expired', async () => {
    const { service, prisma } = fixture(null);
    prisma.aiMessage.updateMany.mockResolvedValueOnce({ count: 0 });
    await expect(
      service.send('customer', 'conversation', {
        clientMessageId: messageId,
        text: 'Tư vấn tóc',
      }),
    ).rejects.toThrow('Tin nhắn đã được xử lý bởi yêu cầu khác');
    expect(prisma.aiUsageEntry.create).not.toHaveBeenCalled();
    expect(prisma.aiMessage.create).toHaveBeenCalledTimes(1);
  });

  it('persists a useful fallback and the assistant cards when Gemini times out', async () => {
    const { service, prisma } = fixture(null);
    const result = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Gợi ý kiểu tóc phù hợp',
    });
    expect(result.data.degradedMode).toBe(true);
    expect(result.data.reply).toContain('kiểu tóc');
    expect(prisma.aiMessage.create).toHaveBeenCalledWith({
      data: {
        conversationId: 'conversation',
        role: 'assistant',
        text: result.data.reply,
        result: result.data,
      },
    });
    expect(prisma.aiMessage.updateMany).toHaveBeenCalled();
  });

  it('records only an action present in the owned response', async () => {
    const { service, prisma } = fixture(null);
    prisma.aiMessage.findUnique.mockResolvedValue({
      id: 'message',
      result: { nextActions: [{ type: 'VIEW_SERVICE', targetId: 'service' }] },
    });
    await expect(
      service.recordAction('customer', 'conversation', {
        clientMessageId: messageId,
        type: 'VIEW_SERVICE',
        targetId: 'service',
      }),
    ).resolves.toEqual({ success: true, data: { recorded: true } });
    expect(prisma.aiActionEvent.create).toHaveBeenCalledWith({
      data: {
        userId: 'customer',
        messageId: 'message',
        actionType: 'VIEW_SERVICE',
        targetId: 'service',
      },
    });
    await expect(
      service.recordAction('customer', 'conversation', {
        clientMessageId: messageId,
        type: 'CREATE_QUOTE',
        targetId: 'service',
      }),
    ).rejects.toThrow('Gợi ý không còn hợp lệ');
  });

  it('propagates invalid address errors from provider discovery instead of returning empty providers', async () => {
    const { service, discovery } = fixture(null);
    discovery.search.mockRejectedValueOnce(
      new NotFoundException('Không tìm thấy địa chỉ của khách hàng.'),
    );

    await expect(
      service.send('customer', 'conversation', {
        clientMessageId: messageId,
        text: 'Tìm thợ cắt tóc nam giúp tôi',
        customerAddressId: 'missing-address',
        bookingType: BookingType.ASAP,
      }),
    ).rejects.toBeInstanceOf(NotFoundException);
  });

  it('marks degradedMode when provider discovery fails due to infrastructure outage', async () => {
    const { service, discovery } = fixture(null);
    discovery.search.mockRejectedValueOnce(
      new ServiceUnavailableException('Redis unavailable'),
    );

    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Tìm thợ cắt tóc nam giúp tôi',
      latitude: 21,
      longitude: 105,
      bookingType: BookingType.ASAP,
    });
    expect(data.degradedMode).toBe(true);
    expect(data.suggestedProviders).toEqual([]);
    expect(data.reply).toContain('tạm thời gián đoạn');
  });

  it('asks for missing details without attaching cards from loose search terms', async () => {
    const { service, recommendations } = fixture({
      intent: 'CONSULTATION',
      searchTerms: ['Cắt tóc nam'],
      reply:
        'Chào bạn, dạo này tóc bạn đang gặp tình trạng gì để mình tư vấn kỹ hơn nhé.',
      followUpQuestion: 'Tóc bạn hiện đang khô xơ hay khó vào nếp?',
    });

    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Tóc mình dạo này nhìn chán quá',
    });

    expect(recommendations.services).not.toHaveBeenCalled();
    expect(data.suggestedServices).toEqual([]);
    expect(data.conversionPrompt).toBeNull();
    expect(data.nextAction).toBe('CONTINUE_CONSULTATION');
    expect(data.followUpQuestion).toBe(
      'Tóc bạn hiện đang khô xơ hay khó vào nếp?',
    );
  });

  it('offers the next step after concrete advice for a service the customer wants', async () => {
    const { service } = fixture({
      intent: 'CONSULTATION',
      searchTerms: ['Cắt tóc nam'],
      reply:
        'Mặt tròn và tóc dày hợp cắt tỉa layer gọn hai bên để nhìn thanh thoát hơn.',
      followUpQuestion: null,
    });

    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Tôi muốn cắt tóc nam, mặt tròn và tóc dày',
    });

    expect(data.suggestedServices).toHaveLength(1);
    expect(data.conversionPrompt).toContain('Cắt tóc nam');
    expect(data.nextAction).toBe('OFFER_PROVIDER_SEARCH');
  });

  it('makes a grounded offer from the conversation even when the turn uses no explicit booking verb', async () => {
    const { service, prisma, discovery, recommendations } = fixture({
      intent: 'CONSULTATION',
      searchTerms: ['Trang điểm đi tiệc'],
      reply: 'Với tiệc tối, nền mỏng và son hồng đất sẽ hợp váy be của bạn.',
      recommendations: [
        {
          serviceName: 'Trang điểm đi tiệc',
          relationship: 'EXACT',
          fitReason: 'Dịch vụ phù hợp với tiệc tối của bạn.',
        },
      ],
    });
    recommendations.services.mockResolvedValue([
      { id: 'makeup', name: 'Trang điểm đi tiệc' },
    ]);
    prisma.aiMessage.findMany.mockResolvedValue([
      { role: 'user', text: 'Tiệc tối, mình mặc váy be' },
      { role: 'assistant', text: 'Bạn chuẩn bị cho dịp nào?' },
      { role: 'user', text: 'Giúp mình chọn phương án makeup nhé' },
    ]);

    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Tiệc tối, mình mặc váy be',
    });

    expect(data.reply).toContain('son hồng đất');
    expect(data.nextAction).toBe('OFFER_PROVIDER_SEARCH');
    expect(data.nextActions).toContainEqual(
      expect.objectContaining({ type: 'FIND_PROVIDER', targetId: 'makeup' }),
    );
    expect(discovery.search).not.toHaveBeenCalled();
  });

  it('advises on a sensitive follow-up even when Gemini repeats an earlier service and CTA', async () => {
    const { service, prisma, recommendations } = fixture({
      intent: 'CONSULTATION',
      searchTerms: ['Trang Điểm Đi Tiệc'],
      reply:
        'Một lớp nền mỏng hoặc để mặt mộc đều phù hợp. Bạn hãy bấm nút Tìm chuyên viên để đặt nhé.',
    });
    prisma.aiMessage.findFirst.mockResolvedValue({
      result: {
        suggestedServices: [{ id: 'makeup', name: 'Trang Điểm Đi Tiệc' }],
      },
    });

    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Nếu đẹp quá thì có sợ bị mất lịch sự với gia chủ không?',
    });

    expect(data.reply).toBe('Một lớp nền mỏng hoặc để mặt mộc đều phù hợp.');
    expect(data.suggestedServices).toEqual([]);
    expect(data.nextActions).toEqual([]);
    expect(data.consultationContext?.serviceNames).toEqual([
      'Trang Điểm Đi Tiệc',
    ]);
    expect(recommendations.services).not.toHaveBeenCalled();
  });

  it.each([
    [
      'Ý là đặt lịch trên này sai không',
      'Bạn có thể đặt lịch ngay trong Lambe',
    ],
    ['Nhưng tôi làm vậy có sai không', 'Bạn đang hỏi về việc đặt lịch'],
    ['Tư vấn kiểu gì thế', 'Mình hiểu chưa đúng ý bạn'],
    ['Ê không nghe tôi nói à', 'Mình nghe đây'],
    ['À thế à', 'Đúng rồi bạn.'],
  ])(
    'answers %s directly without generating a service offer',
    async (text, expected) => {
      const { service, gemini, recommendations, discovery, prisma } = fixture({
        intent: 'CONSULTATION',
        searchTerms: ['Cắt tóc nam'],
        reply: 'Bạn hãy bấm vào nút tìm chuyên viên nhé.',
      });
      prisma.aiMessage.findFirst.mockResolvedValue({
        result: {
          suggestedServices: [{ id: 'service', name: 'Cắt tóc nam' }],
        },
      });

      const { data } = await service.send('customer', 'conversation', {
        clientMessageId: messageId,
        text,
      });

      expect(data.reply).toContain(expected);
      expect(data.nextActions).toEqual([]);
      expect(data.suggestedServices).toEqual([]);
      expect(data.consultationContext?.serviceNames).toEqual(['Cắt tóc nam']);
      expect(gemini.analyze).not.toHaveBeenCalled();
      expect(recommendations.services).not.toHaveBeenCalled();
      expect(discovery.search).not.toHaveBeenCalled();
    },
  );

  it('answers the booking question when the customer complains after it was misunderstood', async () => {
    const { service, prisma, gemini } = fixture(null);
    prisma.aiMessage.findMany.mockResolvedValue([
      { role: 'user', text: 'Tư vấn kiểu gì thế' },
      { role: 'assistant', text: 'Mình chưa tìm được dịch vụ phù hợp.' },
      { role: 'user', text: 'Ý là đặt lịch trên này sai không' },
    ]);

    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Tư vấn kiểu gì thế',
    });

    expect(data.reply).toContain('Bạn có thể đặt lịch ngay trong Lambe');
    expect(data.nextActions).toEqual([]);
    expect(gemini.analyze).not.toHaveBeenCalled();
  });

  it('keeps styling advice while dropping unverified promises about the service', async () => {
    const { service } = fixture({
      intent: 'CONSULTATION',
      searchTerms: ['Trang điểm đi tiệc'],
      reply:
        'Bạn có thể chọn son đỏ trầm và mắt khói nhẹ. Chuyên viên dùng mỹ phẩm cao cấp. Lambe đảm bảo lớp nền bền màu suốt buổi.',
    });

    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Thế có sexy ko',
    });

    expect(data.reply).toBe('Bạn có thể chọn son đỏ trầm và mắt khói nhẹ.');
    expect(data.suggestedServices).toEqual([]);
  });

  it('keeps the previous offer in context without attaching it to a new advice turn', async () => {
    const { service, prisma } = fixture({
      intent: 'CONSULTATION',
      searchTerms: ['Cắt tóc nam'],
      reply: 'Side Part gọn hơn khi tỉa nhẹ hai bên.',
    });
    prisma.aiMessage.findFirst.mockResolvedValue({
      result: {
        suggestedServices: [{ id: 'service', name: 'Cắt tóc nam' }],
      },
    });
    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Mình muốn cắt tóc nam Side Part',
    });

    expect(data.suggestedServices).toEqual([]);
    expect(data.nextActions).toEqual([]);
    expect(data.consultationContext?.offeredServiceIds).toEqual(['service']);
  });

  it('answers from the last provider card when asked how long the service takes', async () => {
    const { service, prisma, gemini } = fixture(null);
    prisma.aiMessage.findFirst.mockResolvedValue({
      result: {
        suggestedProviders: [
          { available: true, service: { durationMinutes: 60 } },
        ],
      },
    });
    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Thời gian có lâu không?',
    });

    expect(data.reply).toContain('60 phút');
    expect(data.suggestedServices).toEqual([]);
    expect(gemini.analyze).not.toHaveBeenCalled();
  });

  it('can suggest a service after the customer answers one discovery question', async () => {
    const { service, prisma } = fixture({
      intent: 'CONSULTATION',
      searchTerms: ['Cắt tóc nam'],
      reply: 'Với tóc dày, tỉa nhẹ hai bên sẽ giúp bạn dễ chăm sóc hơn.',
    });
    prisma.aiMessage.findFirst.mockResolvedValue({
      result: {
        followUpQuestion: 'Tóc bạn dày hay mỏng?',
      },
    });
    prisma.aiMessage.findMany.mockResolvedValue([
      { role: 'user', text: 'Tóc mình dày' },
      { role: 'assistant', text: 'Tóc bạn dày hay mỏng?' },
      { role: 'user', text: 'Tôi muốn cắt tóc nam' },
    ]);

    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Tóc mình dày',
    });

    expect(data.suggestedServices.map((item) => item.id)).toEqual(['service']);
    expect(data.followUpQuestion).toBeNull();
    expect(data.conversionPrompt).toContain('Cắt tóc nam');
  });

  it('retains the last clarifying question and leaves backend booking copy out of model history', async () => {
    const { service, prisma, gemini } = fixture({
      intent: 'CONSULTATION',
      searchTerms: ['Cắt tóc nam'],
      reply: 'Với tóc nam dài 7cm, Side Part 6/4 sẽ rất dễ tạo phom.',
    });
    prisma.aiMessage.findMany.mockResolvedValue([
      { role: 'user', text: 'Mình là nam, tóc dài tầm 7cm', result: null },
      {
        role: 'assistant',
        text: 'Mặt tròn hợp kiểu có độ phồng đỉnh đầu.',
        result: {
          followUpQuestion: 'Bạn là nam hay nữ và tóc hiện tại dài bao nhiêu?',
          conversionPrompt: 'Bạn muốn mình tìm chuyên viên không?',
        },
      },
      { role: 'user', text: 'Mặt tròn nên để tóc gì?', result: null },
    ]);

    await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Mình là nam, tóc dài tầm 7cm',
    });

    expect(gemini.analyze).toHaveBeenCalledWith(
      [
        { role: 'user', text: 'Mặt tròn nên để tóc gì?' },
        {
          role: 'assistant',
          text: 'Mặt tròn hợp kiểu có độ phồng đỉnh đầu.\nBạn là nam hay nữ và tóc hiện tại dài bao nhiêu?',
        },
        { role: 'user', text: 'Mình là nam, tóc dài tầm 7cm' },
      ],
      ['Cắt tóc nam'],
    );
  });

  it('routes consultative requests with budget preferences to Gemini instead of a blunt price lookup', async () => {
    const { service, gemini } = fixture({
      intent: 'CONSULTATION',
      searchTerms: ['Cắt tóc nam'],
      reply: 'Mặt tròn hợp kiểu Layer nhẹ gọn gàng và dễ chăm sóc tại nhà.',
    });

    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Tư vấn kiểu tóc mặt tròn giá hợp lý giúp mình',
    });

    expect(gemini.analyze).toHaveBeenCalledTimes(1);
    expect(data.intent).toBe('CONSULTATION');
    expect(data.reply).toContain('Layer nhẹ');
  });

  it('does not attach service cards while still asking a guiding question', async () => {
    const { service, recommendations } = fixture({
      intent: 'CONSULTATION',
      searchTerms: ['Trang Điểm Đi Tiệc'],
      recommendations: [
        {
          serviceName: 'Trang Điểm Đi Tiệc',
          relationship: 'EXACT',
          fitReason: 'Gói phù hợp khi dự tiệc tối.',
        },
      ],
      reply:
        'Đi đám cưới người yêu cũ bạn nên chọn phong cách thanh lịch, sắc sảo nhưng không quá cầu kỳ.',
      followUpQuestion:
        'Bạn dự định mặc trang phục màu gì để mình tư vấn tone phù hợp nhất?',
    });

    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Tôi sắp đi đám cưới người yêu cũ',
    });

    expect(recommendations.services).not.toHaveBeenCalled();
    expect(data.suggestedServices).toEqual([]);
    expect(data.conversionPrompt).toBeNull();
    expect(data.followUpQuestion).toContain('trang phục màu gì');
  });

  it.each([true, false])(
    'advises on a bold look at a wedding and only offers a matching active package (available: %s)',
    async (available) => {
      const name = 'Trang Điểm Đi Tiệc';
      const text = 'Tôi muốn thật nổi bật đẹp hơn cô dâu để chủ rể hối hận';
      const { service, prisma, gemini, recommendations, discovery } = fixture({
        intent: 'CONSULTATION',
        reply: 'Bạn có thể chăm sóc da mặt hoặc thay đổi kiểu tóc.',
        searchTerms: ['Chăm sóc da mặt', 'Tạo kiểu tóc'],
        followUpQuestion: 'Bạn muốn chăm sóc làn da hay thay đổi kiểu tóc?',
      });
      prisma.aiMessage.findMany.mockResolvedValue([
        { role: 'user', text },
        { role: 'assistant', text: 'Bạn thích vẻ nhẹ nhàng hay sắc sảo hơn?' },
        { role: 'user', text: 'Tôi sắp đi đám cười người yêu cũ' },
      ]);
      recommendations.services.mockResolvedValue(
        available ? [{ id: 'makeup', name }] : [],
      );

      const { data } = await service.send('customer', 'conversation', {
        clientMessageId: messageId,
        text,
      });

      expect(gemini.analyze).toHaveBeenCalledWith(
        expect.any(Array),
        available ? [name] : [],
      );
      expect(data.reply).toContain('son đỏ gạch');
      expect(data.reply).not.toMatch(/chăm sóc da|kiểu tóc|hối hận/u);
      expect(data.followUpQuestion).toBeNull();
      expect(data.suggestedServices).toHaveLength(available ? 1 : 0);
      expect(data.nextActions.some(({ type }) => type === 'FIND_PROVIDER')).toBe(
        available,
      );
      if (available) expect(data.reply).toContain(name);
      expect(discovery.search).not.toHaveBeenCalled();
    },
  );

  it('proposes a verified option when the customer asks which service fits', async () => {
    const name = 'Trang Điểm Đi Tiệc';
    const { service, prisma, gemini, recommendations, discovery } = fixture({
      intent: 'CONSULTATION',
      reply: 'Với buổi gặp gia đình ngày mai, một lớp nền mỏng sẽ hợp hơn.',
      searchTerms: [name],
      recommendations: [{
        serviceName: name,
        relationship: 'EXACT',
        fitReason: 'Bạn có thể chọn lớp nền mỏng cho buổi gặp.',
      }],
      followUpQuestion: 'Bạn muốn mình tìm chuyên viên gần khu vực của bạn không?',
    });
    prisma.aiMessage.findMany.mockResolvedValue([
      { role: 'user', text: 'Dịch vụ nào hợp' },
      { role: 'assistant', text: 'Bạn có thể chọn phong cách tự nhiên.' },
      { role: 'user', text: 'Mai ra mắt gia đình người yêu, mình hơi ngại.' },
    ]);
    prisma.service.findMany.mockResolvedValue([{ name }]);
    recommendations.services.mockResolvedValue([{ id: 'makeup', name }]);

    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Dịch vụ nào hợp',
    });

    expect(gemini.analyze).toHaveBeenCalledWith(
      expect.arrayContaining([
        expect.objectContaining({ text: expect.stringContaining('Mai ra mắt gia đình') }),
      ]),
      [name],
    );
    expect(data.suggestedServices).toHaveLength(1);
    expect(data.suggestedProviders).toEqual([]);
    expect(data.nextActions).toContainEqual(expect.objectContaining({
      type: 'FIND_PROVIDER',
      targetId: 'makeup',
    }));
    expect(data.followUpQuestion).toBeNull();
    expect(discovery.search).not.toHaveBeenCalled();
  });

  it('passes active catalog service names to Gemini so recommendations stay grounded in real offerings', async () => {
    const { service, prisma, gemini } = fixture({
      intent: 'CONSULTATION',
      searchTerms: [],
      reply:
        'Đi dự tiệc cưới bạn có thể ưu tiên phong cách thanh lịch, nổi bật vừa đủ.',
      followUpQuestion: 'Bạn dự định mặc trang phục màu gì?',
    });
    prisma.service.findMany.mockResolvedValue([
      { name: 'Trang Điểm Đi Tiệc' },
      { name: 'Vẽ Nail Nghệ Thuật' },
    ]);

    await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Tôi sắp đi đám cưới người yêu cũ',
    });

    expect(gemini.analyze).toHaveBeenCalledWith(expect.any(Array), [
      'Trang Điểm Đi Tiệc',
      'Vẽ Nail Nghệ Thuật',
    ]);
  });

  it('resolves contextual service cards and shows booking nudge on short multi-turn closing requests like Goi y dich vu cho toi', async () => {
    const { service, prisma, recommendations } = fixture({
      intent: 'CONSULTATION',
      searchTerms: ['Trang Điểm Đi Tiệc'],
      reply:
        'Với phong cách trang điểm tự nhiên, Trang Điểm Đi Tiệc sẽ giúp bạn lên lớp nền mỏng nhẹ và bền suốt buổi.',
      followUpQuestion: null,
    });
    prisma.aiMessage.findMany.mockResolvedValue([
      { role: 'user', text: 'Gợi ý dịch vụ cho tôi', result: null },
      {
        role: 'assistant',
        text: 'Bạn nên chọn phong cách trang điểm tự nhiên.',
        result: { followUpQuestion: 'Bạn hay trang điểm nhẹ không?' },
      },
      { role: 'user', text: 'Có nên trang điểm không', result: null },
    ]);

    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'Gợi ý dịch vụ cho tôi',
    });

    expect(recommendations.services).toHaveBeenCalledWith(
      ['Trang Điểm Đi Tiệc'],
      expect.objectContaining({ text: 'Gợi ý dịch vụ cho tôi' }),
      expect.objectContaining({ allowContextualModelTerms: true }),
    );
    expect(data.suggestedServices).toHaveLength(1);
    expect(data.nextAction).toBe('OFFER_PROVIDER_SEARCH');
    expect(data.conversionPrompt).toContain('xem chuyên viên');
  });

  it('routes exploratory which-service questions like A toi co the dat dich vu nao to Gemini instead of failing provider search', async () => {
    const { service, gemini } = fixture({
      intent: 'CONSULTATION',
      searchTerms: ['Trang Điểm Đi Tiệc'],
      reply:
        'Hiện tại phù hợp nhất với nhu cầu của bạn là dịch vụ Trang Điểm Đi Tiệc để chuyên viên hỗ trợ nền mỏng nhẹ tại nhà.',
      followUpQuestion: null,
    });

    const { data } = await service.send('customer', 'conversation', {
      clientMessageId: messageId,
      text: 'À tôi có thể đặt dịch vụ nào',
    });

    expect(gemini.analyze).toHaveBeenCalledTimes(1);
    expect(data.intent).toBe('CONSULTATION');
    expect(data.nextAction).toBe('OFFER_PROVIDER_SEARCH');
  });
});
