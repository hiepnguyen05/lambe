import {
  BadRequestException,
  ConflictException,
  Injectable,
  NotFoundException,
  Optional,
} from '@nestjs/common';
import { BookingType, Prisma } from '@prisma/client';
import { PrismaService } from '../../../infrastructure/persistence/postgres/prisma.service';
import { ObservabilityMetrics } from '../../../infrastructure/observability/observability-metrics.service';
import { ProviderDiscoveryService } from '../../discovery/application/provider-discovery.service';
import {
  ConsultationActionDto,
  ConsultationMessageDto,
} from '../dto/ai-consultation.dto';
import {
  readConsultationResult,
  type AiConsultationIntent,
  type AiConsultationResult,
} from './ai-consultation-result';
import {
  GeminiConsultationService,
  type ConsultationAnalysis,
} from '../infrastructure/gemini-consultation.service';
import {
  AiRecommendationsService,
  parseConsultationRequest,
  type ConsultationRequest,
  consultationCatalogTokens,
  sameConsultationTopic,
  isServiceFollowUp,
} from './ai-recommendations.service';
import { AiRecommendationRefreshService } from './ai-recommendation-refresh.service';
import { AiMessageProcessingService } from './ai-message-processing.service';
import {
  acknowledgeAdvice,
  asksAboutDuration,
  asksAboutServiceAvailability,
  asksForAdviceOnly,
  asksForCatalogOverview,
  asksForServiceOptions,
  asksOnlyAboutOccasion,
  asksToFindOfferedProvider,
  asksToStartBooking,
  buildConsultationOutcome,
  consultationFallbackQuestion,
  expressesServiceIntent,
  isBookingQuestion,
  nailDesignAdvice,
  partyMakeupAdvice,
  readMakeupRepair,
  replyToConversationCue,
  withoutBookingPrompt,
} from '../domain/consultation-reply.policy';
import {
  rankConsultationProviders,
  consultationSlotHints,
} from '../domain/provider-recommendation.policy';
import { normalizeName } from '../../../common/utils/text-normalizer';
import {
  isSafeConsultationText,
  explicitlyWantsProvider,
  isAffirmativeReply,
  isClearlyOutOfScope,
  isPriceInquiry,
  isSimpleGreeting,
  redactForGemini,
  safeConsultationAdvice,
  pausesConsultation,
  blocksBookingForSafety,
  signalsConfrontation,
} from './ai-privacy';

export type { AiConsultationResult } from './ai-consultation-result';

function safeModelText(text?: string | null): string | null {
  return text && isSafeConsultationText(text) ? text : null;
}

function readModelCopy(
  answer: ConsultationAnalysis | null,
  durationAdvice = '',
) {
  return {
    reply:
      durationAdvice ||
      (answer?.reply ? safeConsultationAdvice(answer.reply) : ''),
    followUp:
      answer?.followUpQuestion && !isBookingQuestion(answer.followUpQuestion)
        ? safeModelText(answer.followUpQuestion)
        : null,
  };
}

@Injectable()
export class AiConsultationService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly gemini: GeminiConsultationService,
    private readonly discovery: ProviderDiscoveryService,
    private readonly recommendations: AiRecommendationsService,
    private readonly refresher: AiRecommendationRefreshService,
    private readonly processing: AiMessageProcessingService,
    @Optional() private readonly metrics?: ObservabilityMetrics,
  ) {}

  async create(userId: string) {
    const conversation = await this.prisma.aiConversation.create({
      data: { userId },
      select: { id: true, createdAt: true },
    });
    return { success: true, data: conversation };
  }

  async list(userId: string) {
    const data = await this.prisma.aiConversation.findMany({
      where: { userId },
      orderBy: { updatedAt: 'desc' },
      take: 30,
      select: { id: true, createdAt: true, updatedAt: true },
    });
    return { success: true, data };
  }

  async messages(userId: string, id: string) {
    await this.owned(userId, id);
    const data = await this.prisma.aiMessage.findMany({
      where: { conversationId: id },
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
      take: 50,
      select: {
        id: true,
        role: true,
        text: true,
        result: true,
        feedback: {
          select: { helpful: true, reason: true, updatedAt: true },
        },
        createdAt: true,
      },
    });
    data.reverse();
    const stored = data.flatMap((message) => {
      const result = readConsultationResult(message.result);
      return result ? [{ id: message.id, result }] : [];
    });
    const fresh = await this.refresher.refreshMany(
      stored.map((row) => row.result),
    );
    const byId = new Map(stored.map((row, i) => [row.id, fresh[i]]));
    return {
      success: true,
      data: data.map((m) => ({ ...m, result: byId.get(m.id) ?? m.result })),
    };
  }

  async refreshRecommendations(
    userId: string,
    id: string,
    clientMessageId: string,
  ) {
    await this.owned(userId, id);
    const message = await this.prisma.aiMessage.findUnique({
      where: {
        conversationId_clientMessageId: { conversationId: id, clientMessageId },
      },
      select: { result: true },
    });
    if (!message) throw new NotFoundException('Không tìm thấy tin nhắn.');
    const result = readConsultationResult(message.result);
    if (!result) throw new ConflictException('Tin nhắn đang được xử lý.');
    return { success: true, data: await this.refresher.refresh(result) };
  }

  async remove(userId: string, id: string) {
    const deleted = await this.prisma.aiConversation.deleteMany({
      where: { id, userId },
    });
    if (!deleted.count)
      throw new NotFoundException('Không tìm thấy hội thoại.');
    return { success: true, data: { deleted: true } };
  }

  async recordAction(userId: string, id: string, dto: ConsultationActionDto) {
    await this.owned(userId, id);
    const message = await this.prisma.aiMessage.findUnique({
      where: {
        conversationId_clientMessageId: {
          conversationId: id,
          clientMessageId: dto.clientMessageId,
        },
      },
      select: { id: true, result: true },
    });
    const stored = readConsultationResult(message?.result);
    const result = stored ? await this.refresher.refresh(stored) : null;
    const actions = result?.nextActions ?? [];
    const allowed = actions.some(
      (item) =>
        item &&
        typeof item === 'object' &&
        !Array.isArray(item) &&
        item.type === dto.type &&
        (item.targetId ?? undefined) === dto.targetId,
    );
    if (!message || !allowed)
      throw new BadRequestException('Gợi ý không còn hợp lệ.');
    const recorded = await this.prisma.$transaction(async (transaction) => {
      await transaction.$queryRaw(
        Prisma.sql`SELECT pg_advisory_xact_lock(hashtextextended(${`ai:${userId}`}, 0))::text AS locked`,
      );
      const data = {
        userId,
        messageId: message.id,
        actionType: dto.type,
        targetId: dto.targetId ?? null,
      };
      const exists = await transaction.aiActionEvent.findFirst({
        where: data,
        select: { id: true },
      });
      if (exists) return false;
      await transaction.aiActionEvent.create({ data });
      return true;
    });
    if (recorded) this.metrics?.recordEvent('ai.cta', 'selected');
    return { success: true, data: { recorded: true } };
  }

  async send(
    userId: string,
    id: string,
    dto: ConsultationMessageDto,
  ): Promise<{ success: true; data: AiConsultationResult }> {
    await this.owned(userId, id);
    const text = dto.text.trim();
    if (!text) throw new BadRequestException('Tin nhắn không được để trống.');
    if ((dto.latitude === undefined) !== (dto.longitude === undefined)) {
      throw new BadRequestException('Cần đủ vĩ độ và kinh độ.');
    }
    if (dto.bookingType === BookingType.SCHEDULED && !dto.scheduledAt) {
      throw new BadRequestException('Cần thời gian cho lịch đặt trước.');
    }
    if (dto.scheduledAt && dto.bookingType !== BookingType.SCHEDULED) {
      throw new BadRequestException('scheduledAt chỉ dùng cho lịch đặt trước.');
    }

    const claim = await this.processing.claim(
      userId,
      id,
      dto.clientMessageId,
      text,
    );
    if (claim.kind === 'replay') return this.replay(claim.result);
    try {
      const {
        previousResult,
        history,
        previousContext,
        sourceContext,
        selectedFromCard,
      } = await this.loadMessageContext(id, dto);
      const request = parseConsultationRequest(text);
      const recentUserTexts = history
        .filter((turn) => turn.role === 'user' && turn.text !== text)
        .slice(0, 5)
        .map((turn) => turn.text);
      const [previousUserText] = recentUserTexts;
      const recentRequests = recentUserTexts.map(parseConsultationRequest);
      const topicIndex = recentRequests.findIndex((turn) => turn.explicit);
      const recentTopic = recentRequests[topicIndex];
      const currentTopic = request.explicit ? request : recentTopic;
      const hasCurrentServiceTopic = Boolean(
        currentTopic || previousContext.serviceNames.length,
      );
      const greeting = !selectedFromCard && isSimpleGreeting(text);
      const catalogOverview =
        !selectedFromCard &&
        asksForCatalogOverview(text, hasCurrentServiceTopic);
      const asksAboutCurrentService =
        !selectedFromCard &&
        !catalogOverview &&
        !request.explicit &&
        hasCurrentServiceTopic &&
        asksForCatalogOverview(text);
      const confrontation = signalsConfrontation(text);
      const affirmative = isAffirmativeReply(text);
      const acceptsProviderOffer =
        (previousContext.nextAction === 'OFFER_PROVIDER_SEARCH' ||
          previousContext.nextAction === 'REQUEST_LOCATION' ||
          previousContext.nextAction === 'REQUEST_BOOKING_TIME') &&
        affirmative;
      const requestsFollowThrough =
        !request.explicit &&
        previousContext.serviceNames.length > 0 &&
        (asksToStartBooking(text) || asksToFindOfferedProvider(text));
      const explicitlyRequestedProvider =
        explicitlyWantsProvider(text) || requestsFollowThrough;
      const conversationReply = confrontation
        ? 'Nếu bạn đang định đi gặp họ để đối chất, hãy dừng lại và giữ khoảng cách để tránh xô xát. Bạn có thể gọi một người tin cậy để nói chuyện trước khi quyết định làm gì tiếp.'
        : selectedFromCard || requestsFollowThrough || acceptsProviderOffer
          ? null
          : greeting || catalogOverview
            ? await this.describeCatalog(greeting)
            : !currentTopic && asksOnlyAboutOccasion(text)
              ? 'Tết sắp tới rồi. Bạn muốn chuẩn bị phần nào trước để mình tư vấn?'
              : (replyToConversationCue(text, previousUserText) ??
                acknowledgeAdvice(text, previousContext.followUpQuestion));
      const outOfScope = isClearlyOutOfScope(text);
      const asksDuration = asksAboutDuration(text);
      const requestsOptions = asksForServiceOptions(text);
      const wantsPrice = !conversationReply && isPriceInquiry(text);
      const serviceIntent = expressesServiceIntent(text);
      const safetyHold =
        confrontation ||
        blocksBookingForSafety(text) ||
        sourceContext.safetyHold ||
        previousContext.safetyHold;
      const paused =
        pausesConsultation(text) ||
        safetyHold ||
        (sourceContext.paused &&
          !selectedFromCard &&
          !explicitlyRequestedProvider &&
          !request.explicit);
      const makeupRepair =
        !safetyHold &&
        !outOfScope &&
        currentTopic?.query.domains.includes('makeup')
          ? readMakeupRepair(text, recentUserTexts)
          : null;
      const sameTopic =
        Boolean(conversationReply) ||
        Boolean(selectedFromCard) ||
        sameConsultationTopic(request, sourceContext.serviceNames);
      const currentBudget = request.hasBudget
        ? request.budget
        : sameTopic
          ? sourceContext.budget
          : {};
      const exclusions = request.exclusions.length
        ? request.exclusions
        : sameTopic
          ? sourceContext.exclusions
          : [];
      const remembered = {
        ...(currentBudget.min !== undefined || currentBudget.max !== undefined
          ? { rememberedBudget: currentBudget }
          : {}),
        ...(exclusions.length ? { rememberedExclusions: exclusions } : {}),
      };
      const wantsProvider =
        !conversationReply &&
        !outOfScope &&
        !wantsPrice &&
        !paused &&
        (Boolean(selectedFromCard) ||
          explicitlyRequestedProvider ||
          acceptsProviderOffer ||
          (serviceIntent &&
            Boolean(dto.bookingType) &&
            Boolean(dto.customerAddressId || dto.latitude !== undefined)));
      const answersDiscovery =
        previousContext.followUpQuestion &&
        !affirmative &&
        Boolean(
          previousUserText &&
          expressesServiceIntent(previousUserText) &&
          (sameTopic || sameConsultationTopic(request, [previousUserText])),
        ) &&
        !text.includes('?') &&
        !asksDuration &&
        !wantsPrice &&
        !greeting &&
        !/\b(?:nen|lieu|co phai)\b/u.test(normalizeName(text));
      const offerMakeupRedo =
        Boolean(makeupRepair?.needsHelpSoon) &&
        !conversationReply &&
        !wantsProvider &&
        !wantsPrice &&
        !paused &&
        !sourceContext.paused;
      const durationAdvice =
        !wantsProvider && sameTopic && asksDuration
          ? this.providerDurationAdvice(previousResult?.result)
          : '';
      const isNailDesignTopic =
        currentTopic?.query.domains.includes('nail') &&
        !currentTopic.query.actions.some((action) => action !== 'nailDesign');
      const nailAdvice =
        isNailDesignTopic &&
        !wantsProvider &&
        !wantsPrice &&
        !safetyHold &&
        !outOfScope &&
        !asksAboutServiceAvailability(text) &&
        !exclusions.some((term) =>
          parseConsultationRequest(term).query.domains.includes('nail'),
        )
          ? nailDesignAdvice(text)
          : null;
      const nailDesignTopic =
        nailAdvice ||
        (asksAboutCurrentService &&
          isNailDesignTopic &&
          recentUserTexts.slice(0, topicIndex + 1).some(nailDesignAdvice))
          ? parseConsultationRequest('Vẽ Nail Nghệ Thuật')
          : undefined;
      const onTopicAdvice =
        conversationReply ??
        (durationAdvice ||
          (wantsPrice ? '' : (makeupRepair?.reply ?? nailAdvice ?? '')));
      const checksServiceAvailability =
        !onTopicAdvice &&
        !paused &&
        !wantsProvider &&
        !wantsPrice &&
        !outOfScope &&
        (asksAboutCurrentService ||
          (request.explicit && asksAboutServiceAvailability(text)));
      const needsModel =
        !onTopicAdvice &&
        !wantsProvider &&
        !outOfScope &&
        !wantsPrice &&
        !checksServiceAvailability;
      const occasionMakeupAdvice =
        needsModel &&
        !paused &&
        !asksForAdviceOnly(text) &&
        !asksDuration &&
        !currentTopic?.query.domains.some((domain) => domain !== 'makeup') &&
        !request.query.actions.some((action) => action !== 'party') &&
        !exclusions.some((term) =>
          parseConsultationRequest(term).query.domains.includes('makeup'),
        )
          ? partyMakeupAdvice(text, recentUserTexts)
          : null;
      const occasionService = occasionMakeupAdvice
        ? (
            await this.recommendations.services(
              [],
              {
                ...request,
                query: parseConsultationRequest('Trang điểm đi tiệc').query,
                explicit: true,
              },
              remembered,
            )
          )[0]
        : undefined;
      const catalogTokens = consultationCatalogTokens(
        request,
        previousContext.serviceNames.length
          ? previousContext.serviceNames
          : recentTopic
            ? [recentTopic.text]
            : [],
      );
      const availableServices = occasionMakeupAdvice
        ? (occasionService ? [occasionService.name] : [])
        : needsModel && (catalogTokens.length || (requestsOptions && !paused))
          ? await this.loadModelCatalog(catalogTokens)
          : [];
      const requestedServiceUnavailable =
        needsModel &&
        serviceIntent &&
        request.explicit &&
        catalogTokens.length > 0 &&
        !availableServices.length;
      const answer = needsModel && !requestedServiceUnavailable
        ? await this.gemini.analyze(
            this.formatModelHistory(history.slice(0, 8).reverse(), request, {
              budget: currentBudget,
              exclusions,
              safetyHold,
              paused,
            }),
            availableServices,
          )
        : null;
      const copy = readModelCopy(answer, onTopicAdvice);
      if (requestedServiceUnavailable) {
        copy.reply = request.query.domains.includes('hair')
          ? 'Lambe hiện chưa có dịch vụ làm tóc. Mình có thể giúp bạn chọn kiểu tóc theo dáng mặt hoặc độ dài bạn muốn.'
          : 'Mình chưa tìm được dịch vụ khớp với yêu cầu này trong danh mục Lambe. Mình vẫn có thể tư vấn thêm về kiểu bạn muốn làm.';
      }
      if (occasionMakeupAdvice) {
        const recommendsActiveService = answer?.recommendations?.some(
          ({ serviceName }) => serviceName === occasionService?.name,
        );
        const advice = normalizeName(copy.reply);
        if (
          !recommendsActiveService ||
          !/\b(?:son|phan mat|mau mat|eyeliner|lop nen|ma hong|nhu)\b/u.test(advice) ||
          /\b(?:cham soc da|doi kieu toc|thay doi kieu toc|tao kieu toc)\b/u.test(advice)
        ) {
          copy.reply = occasionMakeupAdvice;
        }
        copy.followUp = null;
      }
      const intent: AiConsultationIntent = conversationReply
        ? 'CONSULTATION'
        : outOfScope
          ? 'OUT_OF_SCOPE'
          : wantsProvider
            ? 'PROVIDER_SEARCH'
            : answer?.intent === 'OUT_OF_SCOPE' && !occasionMakeupAdvice
              ? 'OUT_OF_SCOPE'
              : wantsPrice
                ? 'PRICE_INQUIRY'
                : 'CONSULTATION';
      const hasExplicitQuery = request.explicit;
      const hasPriorConsultation = history.some(
        (turn) => turn.role === 'assistant',
      );
      const canOfferService =
        intent === 'CONSULTATION' &&
        !conversationReply &&
        !paused &&
        !greeting &&
        !requestedServiceUnavailable &&
        (occasionMakeupAdvice
          ? Boolean(occasionService)
          : checksServiceAvailability ||
          Boolean(nailAdvice) ||
          offerMakeupRedo ||
          requestsOptions ||
          (!asksDuration &&
            !asksForAdviceOnly(text) &&
            (!copy.followUp ||
                (serviceIntent &&
                  request.query.actions.length > 0 &&
                  Boolean(answer?.recommendations?.length))) &&
            (serviceIntent ||
              answersDiscovery ||
              Boolean(answer?.recommendations?.length) ||
              ((hasExplicitQuery || hasPriorConsultation) &&
                Boolean(answer?.searchTerms.length)))));
      const searchTerms = [
        ...(answer?.searchTerms ?? []).filter(
          (term) =>
            !answer?.recommendations?.some(
              (item) =>
                item.relationship !== 'EXACT' &&
                normalizeName(item.serviceName) === normalizeName(term),
            ),
        ),
        ...(answer?.recommendations ?? [])
          .filter((item) => item.relationship === 'EXACT')
          .map((item) => item.serviceName),
        ...(acceptsProviderOffer
          ? previousContext.serviceNames
          : []),
      ];
      const refersToPrevious =
        previousContext.serviceNames.length > 0 &&
        !hasExplicitQuery &&
        (!makeupRepair ||
          sameConsultationTopic(
            parseConsultationRequest('Trang điểm'),
            previousContext.serviceNames,
          )) &&
        (isServiceFollowUp(request) ||
          (asksAboutCurrentService &&
            (!recentTopic ||
              sameConsultationTopic(recentTopic, previousContext.serviceNames))) ||
          acceptsProviderOffer ||
          explicitlyRequestedProvider);
      const allowContextualModelTerms =
        ((requestsOptions && Boolean(answer?.searchTerms.length)) ||
          hasPriorConsultation ||
          Boolean(answer?.recommendations?.length)) &&
        !greeting &&
        !outOfScope;
      const shouldResolveServices =
        wantsProvider || intent === 'PRICE_INQUIRY' || canOfferService;
      const recommendationOptions = {
        ...remembered,
        ...(checksServiceAvailability ? { allowCategoryMatches: true } : {}),
        ...(refersToPrevious
          ? {
              contextTerms: previousContext.serviceNames,
              referencePrice: previousContext.referencePrice,
              reuseContext: wantsProvider || checksServiceAvailability || intent === 'PRICE_INQUIRY',
            }
          : {}),
        ...(allowContextualModelTerms
          ? { allowContextualModelTerms: true }
          : {}),
      };
      // This is a catalog query, not a fabricated card. A general makeup repair
      // should not match bridal or photo packages with a different purpose.
      const lookupTopic = nailDesignTopic ??
        (makeupRepair &&
        !request.query.actions.length &&
        (offerMakeupRedo || wantsProvider) &&
        !refersToPrevious
          ? parseConsultationRequest('Trang điểm đi tiệc')
          : (wantsProvider || checksServiceAvailability) &&
              !hasExplicitQuery && !refersToPrevious
            ? recentTopic
            : undefined);
      const lookupRequest = lookupTopic
        ? { ...request, query: lookupTopic.query, explicit: true }
        : request;
      let services =
        paused || intent === 'OUT_OF_SCOPE'
          ? []
          : selectedFromCard
            ? [selectedFromCard]
            : occasionService
              ? [occasionService]
              : shouldResolveServices
                ? await this.recommendations.services(
                    searchTerms,
                    lookupRequest,
                    recommendationOptions,
                  )
                : [];
      if (
        canOfferService &&
        !occasionService &&
        !nailDesignTopic &&
        !checksServiceAvailability &&
        !hasExplicitQuery &&
        !refersToPrevious
      ) {
        const names = searchTerms.map(normalizeName);
        const namedMatches = services.filter((item) =>
          names.includes(normalizeName(item.name)),
        );
        if (
          namedMatches.length ||
          answer?.recommendations?.some((item) => item.relationship === 'EXACT')
        ) {
          services = namedMatches;
        }
      }
      if (
        !services.length &&
        !paused &&
        !makeupRepair &&
        !checksServiceAvailability &&
        canOfferService &&
        (!copy.followUp || Boolean(answer?.recommendations?.length)) &&
        hasExplicitQuery
      ) {
        services = await this.recommendations.services(searchTerms, request, {
          ...remembered,
          allowAlternatives: true,
          proposedAlternatives: (answer?.recommendations ?? []).flatMap(
            (item) =>
              item.relationship !== 'EXACT'
                ? [
                    {
                      ...item,
                      relationship: item.relationship,
                      fitReason: safeConsultationAdvice(item.fitReason),
                      tradeoff: item.tradeoff
                        ? safeConsultationAdvice(item.tradeoff)
                        : undefined,
                    },
                  ]
                : [],
          ),
        });
      }
      services = services.map((item) => {
        const model = answer?.recommendations?.find(
          (candidate) =>
            normalizeName(candidate.serviceName) === normalizeName(item.name),
        );
        // A model cannot upgrade an alternative into an exact match or invent catalog facts.
        const reason =
          (item.fitReason
            ? safeConsultationAdvice(item.fitReason)
            : model
              ? safeConsultationAdvice(model.fitReason)
              : '') ||
          (item.description
            ? safeConsultationAdvice(item.description).slice(0, 300)
            : '');
        const tradeoff = item.tradeoff
          ? safeConsultationAdvice(item.tradeoff)
          : model?.tradeoff
            ? safeConsultationAdvice(model.tradeoff)
            : '';
        return {
          ...item,
          ...(reason ? { fitReason: reason } : {}),
          ...(tradeoff ? { tradeoff } : {}),
          ...(item.relationship ? {} : { relationship: 'EXACT' as const }),
        };
      });
      if (offerMakeupRedo)
        services = services.slice(0, 1).map((item) => ({
          ...item,
          fitReason: 'Bạn có thể nhờ chuyên viên làm lại phần makeup đã trôi.',
        }));
      if (makeupRepair && wantsProvider && !request.query.actions.length) {
        const offered = services.find((item) =>
          previousContext.offeredServiceIds.includes(item.id),
        );
        if (offered) services = [offered];
        else if (lookupTopic) services = services.slice(0, 1);
      }
      if (canOfferService) services = services.slice(0, 2);
      const resolvedServices = services;
      if (checksServiceAvailability) {
        copy.reply =
          services.length === 1
            ? `Lambe hiện có gói ${services[0].name} phù hợp với nhu cầu của bạn.`
            : services.length > 1
              ? 'Lambe hiện có dịch vụ phù hợp với yêu cầu của bạn. Bạn có thể xem chi tiết bên dưới.'
              : 'Lambe hiện chưa có dịch vụ khớp với yêu cầu này.';
      }
      if (canOfferService && requestsOptions && services.length)
        copy.followUp = null;
      const modelUnavailable =
        needsModel &&
        !occasionMakeupAdvice &&
        !requestedServiceUnavailable &&
        (!answer || (!copy.reply && !copy.followUp && !services.length));
      if (canOfferService && !copy.reply && !copy.followUp) {
        if (services.length) {
          copy.reply =
            services[0].fitReason ||
            `Bạn có thể cân nhắc ${services[0].name} cho nhu cầu này.`;
        } else if (requestsOptions) {
          copy.reply =
            'Mình chưa tìm được dịch vụ phù hợp trong danh mục Lambe. Bạn muốn ưu tiên điều gì để mình kiểm tra lại?';
        }
      }
      const previousOffers = sameTopic ? sourceContext.offeredServiceIds : [];
      if (
        intent === 'CONSULTATION' &&
        !requestsOptions &&
        !checksServiceAvailability
      ) {
        services = services.filter((item) => !previousOffers.includes(item.id));
      }
      if (intent === 'CONSULTATION' && !conversationReply)
        copy.reply = withoutBookingPrompt(copy.reply);
      if (
        occasionService &&
        services.length &&
        !normalizeName(copy.reply).includes(normalizeName(occasionService.name))
      ) {
        copy.reply = `${copy.reply} Lambe có gói ${occasionService.name}. Bạn có thể dặn chuyên viên chọn màu son hợp trang phục.`;
      }
      if (nailAdvice && services.length) {
        copy.reply = `${copy.reply} Lambe có gói ${services[0].name} phù hợp với kiểu này.`;
      }
      const bookingInvitation =
        offerMakeupRedo && services.length
          ? 'Nếu cần làm lại makeup sớm, mình có thể kiểm tra chuyên viên Lambe gần địa điểm bạn chọn.'
          : undefined;
      if (bookingInvitation)
        copy.reply = `${copy.reply} ${bookingInvitation}`.trim();
      if (
        intent === 'CONSULTATION' &&
        !copy.reply &&
        !copy.followUp &&
        !safetyHold
      ) {
        copy.followUp = consultationFallbackQuestion(
          currentTopic?.query.domains ?? [],
        );
      }
      const previousSelection =
        !hasExplicitQuery && wantsProvider && refersToPrevious
          ? previousContext.selectedServiceId
          : undefined;
      const selectedId = selectedFromCard?.id ?? previousSelection;
      const service = selectedId
        ? services.find((item) => item.id === selectedId)
        : services.length === 1
          ? services[0]
          : undefined;
      const requiresServiceSelection =
        wantsProvider && !service && services.length > 1;
      const {
        providers,
        suggestedBookingSlots,
        needsLocation,
        needsBookingTime,
        discoveryDegraded,
        addressId,
      } = await this.findProviders(
        userId,
        dto,
        wantsProvider ? service?.id : undefined,
        text,
        currentBudget,
      );
      const unresolved =
        !paused &&
        !makeupRepair &&
        !checksServiceAvailability &&
        !requestedServiceUnavailable &&
        !resolvedServices.length &&
        canOfferService &&
        Boolean(copy.reply) &&
        hasExplicitQuery &&
        !copy.followUp;
      const outcome = buildConsultationOutcome({
        intent,
        wantsProvider,
        needsLocation,
        needsBookingTime,
        discoveryDegraded,
        safeReply: services.some(
          (item) =>
            item.relationship === 'ALTERNATIVE' ||
            item.relationship === 'RELATED',
        )
          ? `${copy.reply ? `${copy.reply}\n\n` : ''}Mình chưa tìm được dịch vụ đúng với yêu cầu và điều kiện này trên Lambe. Dưới đây là phương án khác nếu bạn thấy phù hợp với mục tiêu của mình.`
          : unresolved
            ? `${copy.reply}\n\nMình chưa tìm được dịch vụ khớp với yêu cầu này trong danh mục đang kiểm tra. Nếu bạn muốn, mình có thể tư vấn thêm theo mục tiêu của bạn.`
            : copy.reply,
        safeFollowUp: copy.followUp,
        bookingInvitation,
        services,
        providersCount: providers.length,
        requiresServiceSelection,
        paused,
        allowServiceNudge: canOfferService,
        lookingForMakeupRedo: Boolean(makeupRepair && wantsProvider),
      });
      const repeatPriceCard =
        intent === 'PRICE_INQUIRY' &&
        services.length > 0 &&
        services.every((item) => previousOffers.includes(item.id));
      const shownServices = repeatPriceCard ? [] : services;
      const referencePrice =
        resolvedServices[0]?.minPriceAmount ??
        (sameTopic ? sourceContext.referencePrice : undefined);
      const result: AiConsultationResult = {
        clientMessageId: dto.clientMessageId,
        reply: outcome.reply,
        intent,
        suggestedServices: shownServices,
        ...(service && wantsProvider ? { selectedServiceId: service.id } : {}),
        ...(service && wantsProvider && (dto.bookingType || addressId)
          ? {
              bookingContext: {
                ...(addressId ? { customerAddressId: addressId } : {}),
                ...(dto.bookingType ? { bookingType: dto.bookingType } : {}),
                ...(dto.scheduledAt ? { scheduledAt: dto.scheduledAt } : {}),
              },
            }
          : {}),
        consultationContext: {
          serviceNames: resolvedServices.length
            ? resolvedServices.map((item) => item.name)
            : sameTopic
              ? sourceContext.serviceNames
              : [],
          offeredServiceIds: [
            ...new Set([
              ...previousOffers,
              ...shownServices.map((item) => item.id),
            ]),
          ].slice(-12),
          ...(referencePrice ? { referencePrice } : {}),
          budget: currentBudget,
          exclusions,
          paused,
          safetyHold,
        },
        suggestedProviders: providers,
        ...(suggestedBookingSlots.length ? { suggestedBookingSlots } : {}),
        suggestedPosts: [],
        nextActions: repeatPriceCard ? [] : outcome.nextActions,
        followUpQuestion: outcome.followUpQuestion,
        conversionPrompt: outcome.conversionPrompt,
        nextAction: outcome.nextAction,
        degradedMode: discoveryDegraded || modelUnavailable,
        citations:
          intent !== 'OUT_OF_SCOPE' && copy.reply
            ? (answer?.citations ?? []).filter((item) =>
                isSafeConsultationText(item.title),
              )
            : [],
      };
      await this.processing.complete(
        userId,
        id,
        dto.clientMessageId,
        claim,
        result,
      );
      this.metrics?.recordEvent('ai.intent', result.intent);
      if (result.nextActions.length)
        this.metrics?.recordEvent('ai.cta', 'offered');
      if (result.degradedMode)
        this.metrics?.recordEvent('ai.quality', 'degraded');
      if (providers.length)
        this.metrics?.recordEvent('ai.quality', 'providers_recommended');
      return { success: true, data: result };
    } catch (error) {
      await this.processing
        .release(id, dto.clientMessageId, claim.token)
        .catch(() => undefined);
      throw error;
    }
  }

  private async describeCatalog(greeting: boolean): Promise<string> {
    const categories = await this.prisma.serviceCategory.findMany({
      where: { status: 'ACTIVE', services: { some: { status: 'ACTIVE' } } },
      orderBy: [{ sortOrder: 'asc' }, { name: 'asc' }],
      ...(greeting ? { take: 3 } : {}),
      select: { name: true },
    });
    const names = new Intl.ListFormat('vi', { type: 'conjunction' }).format(
      categories.map(({ name }) => name),
    );
    if (greeting) {
      return names
        ? `Chào bạn! Lambe có các nhóm dịch vụ như ${names}. Bạn đang muốn mình tư vấn về điều gì?`
        : 'Chào bạn! Bạn đang muốn mình tư vấn gì về làm đẹp?';
    }
    return names
      ? `Lambe hiện có dịch vụ thuộc các nhóm ${names}. Bạn muốn xem nhóm nào?`
      : 'Lambe hiện chưa có dịch vụ đang hoạt động trong danh mục.';
  }

  private async loadModelCatalog(tokens: string[]) {
    const items = await this.prisma.service.findMany({
      where: {
        status: 'ACTIVE',
        category: { status: 'ACTIVE' },
        ...(tokens.length
          ? {
              OR: tokens.flatMap((token) => {
                const name = { normalizedName: { contains: token } };
                return [name, { category: name }];
              }),
            }
          : {}),
      },
      orderBy: [{ sortOrder: 'asc' }, { id: 'asc' }],
      take: 30,
      select: {
        name: true,
        description: true,
        defaultDurationMinutes: true,
        targetAudience: true,
      },
    });
    return items
      .filter((item) => Boolean(item.name))
      .map(({ name, description, defaultDurationMinutes, targetAudience }) =>
        description || defaultDurationMinutes || targetAudience
          ? {
              name,
              ...(description
                ? { description: description.slice(0, 240) }
                : {}),
              ...(defaultDurationMinutes
                ? { durationMinutes: defaultDurationMinutes }
                : {}),
              ...(targetAudience ? { audience: targetAudience } : {}),
            }
          : name,
      );
  }

  private formatModelHistory(
    history: Parameters<AiConsultationService['formatHistoryTurn']>[0][],
    request: ConsultationRequest,
    context: {
      budget: { min?: number; max?: number };
      exclusions: string[];
      safetyHold: boolean;
      paused: boolean;
    },
  ) {
    return history.map((turn, index) => {
      const formatted = this.formatHistoryTurn(turn, request);
      if (index !== history.length - 1 || formatted.role !== 'user')
        return formatted;
      const facts = [
        context.budget.min !== undefined
          ? `ngân sách tối thiểu ${context.budget.min / 1000} nghìn đồng`
          : '',
        context.budget.max !== undefined
          ? `ngân sách tối đa ${context.budget.max / 1000} nghìn đồng`
          : '',
        context.exclusions.length
          ? `khách không muốn: ${context.exclusions.join(', ')}`
          : '',
        context.safetyHold
          ? 'ưu tiên an toàn, không đề xuất đặt dịch vụ trong phiên này'
          : context.paused
            ? 'khách chưa muốn đặt lịch'
            : '',
      ].filter(Boolean);
      return facts.length
        ? {
            ...formatted,
            text: `${formatted.text}\n[Ngữ cảnh đã xác nhận: ${facts.join('; ')}]`,
          }
        : formatted;
    });
  }

  private async loadMessageContext(id: string, dto: ConsultationMessageDto) {
    const [previousResult, history] = await Promise.all([
      this.prisma.aiMessage.findFirst({
        where: {
          conversationId: id,
          role: 'user',
          clientMessageId: { not: dto.clientMessageId },
          result: { not: Prisma.AnyNull },
        },
        orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
        select: { result: true },
      }),
      this.prisma.aiMessage.findMany({
        where: { conversationId: id, text: { not: '' } },
        orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
        take: 30,
        select: { role: true, text: true, result: true },
      }),
    ]);
    const previousContext = this.readResultContext(previousResult?.result);
    if (Boolean(dto.selectedServiceId) !== Boolean(dto.sourceClientMessageId))
      throw new BadRequestException('Cần chọn dịch vụ từ một gợi ý hợp lệ.');
    if (dto.sourceClientMessageId && dto.selectedServiceId) {
      const source = await this.prisma.aiMessage.findUnique({
        where: {
          conversationId_clientMessageId: {
            conversationId: id,
            clientMessageId: dto.sourceClientMessageId,
          },
        },
        select: { result: true },
      });
      const stored = readConsultationResult(source?.result);
      if (!stored)
        throw new BadRequestException('Gợi ý dịch vụ không còn hợp lệ.');
      const valid = await this.refresher.refresh(stored);
      const selectedFromCard = valid.suggestedServices.find(
        (item) =>
          item.id === dto.selectedServiceId &&
          (valid.nextActions.some(
            (action) =>
              action.type === 'FIND_PROVIDER' && action.targetId === item.id,
          ) ||
            (valid.selectedServiceId === item.id &&
              valid.nextActions.some(
                (action) =>
                  action.type === 'SELECT_ADDRESS' ||
                  action.type === 'SELECT_BOOKING_TIME',
              ))),
      );
      if (!selectedFromCard)
        throw new BadRequestException('Dịch vụ đã chọn không còn khả dụng.');
      return {
        previousResult,
        history,
        previousContext,
        sourceContext: this.readResultContext(source?.result),
        selectedFromCard,
      };
    }
    return {
      previousResult,
      history,
      previousContext,
      sourceContext: previousContext,
      selectedFromCard: undefined,
    };
  }

  private async findProviders(
    userId: string,
    dto: ConsultationMessageDto,
    serviceId: string | undefined,
    text: string,
    currentBudget: { min?: number; max?: number },
  ) {
    let providers: AiConsultationResult['suggestedProviders'] = [];
    let suggestedBookingSlots: string[] = [];
    let needsLocation = false;
    let needsBookingTime = false;
    let discoveryDegraded = false;
    let addressId = dto.customerAddressId;
    if (serviceId) {
      if (!addressId && dto.latitude === undefined) {
        const defaultAddress = await this.prisma.customerAddress.findFirst({
          where: { userId, isDefault: true },
          select: { id: true },
        });
        addressId = defaultAddress?.id;
      }
      if (!addressId && dto.latitude === undefined) {
        needsLocation = true;
      } else if (!dto.bookingType) {
        needsBookingTime = true;
      } else {
        try {
          const found = await this.discovery.search(userId, {
            serviceId,
            customerAddressId: addressId,
            latitude: dto.latitude,
            longitude: dto.longitude,
            bookingType: dto.bookingType,
            scheduledAt: dto.scheduledAt,
            limit: 30,
          });
          providers = rankConsultationProviders(
            found.data,
            text,
            currentBudget,
          );
          if (
            !providers.length &&
            currentBudget.min === undefined &&
            currentBudget.max === undefined
          )
            suggestedBookingSlots = consultationSlotHints(found.data);
        } catch (error) {
          if (
            error instanceof BadRequestException ||
            error instanceof NotFoundException
          ) {
            throw error;
          }
          discoveryDegraded = true;
          providers = [];
        }
      }
    }
    return {
      providers,
      suggestedBookingSlots,
      needsLocation,
      needsBookingTime,
      discoveryDegraded,
      addressId,
    };
  }

  private async owned(userId: string, id: string) {
    const conversation = await this.prisma.aiConversation.findFirst({
      where: { id, userId },
      select: { id: true },
    });
    if (!conversation) throw new NotFoundException('Không tìm thấy hội thoại.');
  }

  private async replay(
    result: Prisma.JsonValue,
  ): Promise<{ success: true; data: AiConsultationResult }> {
    const stored = readConsultationResult(result);
    if (!stored)
      throw new ConflictException('Kết quả tư vấn không còn khả dụng.');
    return {
      success: true,
      data: await this.refresher.refresh(stored),
    };
  }

  private formatHistoryTurn(
    turn: { role: string; text: string; result?: Prisma.JsonValue | null },
    request: ConsultationRequest,
  ): { role: string; text: string } {
    if (turn.role === 'user') {
      const budget = (
        turn.text === request.text
          ? request
          : parseConsultationRequest(turn.text)
      ).budget;
      const safe = [
        budget.min !== undefined
          ? `tối thiểu ${budget.min / 1000} nghìn đồng`
          : '',
        budget.max !== undefined
          ? `tối đa ${budget.max / 1000} nghìn đồng`
          : '',
      ].filter(Boolean);
      const text = redactForGemini(turn.text);
      return {
        role: turn.role,
        text: safe.length
          ? `${text}\n[Ngân sách khách nêu: ${safe.join(', ')}]`
          : text,
      };
    }
    if (
      turn.role !== 'assistant' ||
      !turn.result ||
      typeof turn.result !== 'object' ||
      Array.isArray(turn.result)
    ) {
      return { role: turn.role, text: redactForGemini(turn.text) };
    }
    const parts = [turn.text];
    const followUp = turn.result.followUpQuestion;
    if (typeof followUp === 'string' && followUp.trim()) {
      parts.push(followUp.trim());
    }
    return { role: turn.role, text: redactForGemini(parts.join('\n')) };
  }

  private readResultContext(result: Prisma.JsonValue | null | undefined) {
    if (!result || typeof result !== 'object' || Array.isArray(result)) {
      return {
        nextAction: null,
        serviceNames: [] as string[],
        offeredServiceIds: [] as string[],
        followUpQuestion: undefined as string | undefined,
        referencePrice: undefined,
        selectedServiceId: undefined as string | undefined,
        budget: {} as { min?: number; max?: number },
        exclusions: [] as string[],
        paused: false,
        safetyHold: false,
      };
    }
    const value = result;
    const context =
      value.consultationContext &&
      typeof value.consultationContext === 'object' &&
      !Array.isArray(value.consultationContext)
        ? value.consultationContext
        : {};
    const savedBudget =
      context.budget &&
      typeof context.budget === 'object' &&
      !Array.isArray(context.budget)
        ? context.budget
        : {};
    const services = Array.isArray(value.suggestedServices)
      ? value.suggestedServices
      : [];
    const first = services[0];
    const referencePrice =
      first &&
      typeof first === 'object' &&
      !Array.isArray(first) &&
      typeof first.minPriceAmount === 'number' &&
      first.minPriceAmount > 0
        ? first.minPriceAmount
        : undefined;
    return {
      nextAction:
        typeof value.nextAction === 'string' ? value.nextAction : null,
      followUpQuestion:
        typeof value.followUpQuestion === 'string'
          ? value.followUpQuestion.trim() || undefined
          : undefined,
      selectedServiceId:
        typeof value.selectedServiceId === 'string'
          ? value.selectedServiceId
          : undefined,
      budget: {
        ...(typeof savedBudget.min === 'number'
          ? { min: savedBudget.min }
          : {}),
        ...(typeof savedBudget.max === 'number'
          ? { max: savedBudget.max }
          : {}),
      },
      exclusions: Array.isArray(context.exclusions)
        ? context.exclusions.filter(
            (item): item is string => typeof item === 'string',
          )
        : [],
      paused: context.paused === true,
      safetyHold: context.safetyHold === true,
      serviceNames: services.length
        ? services.flatMap((item) => {
            if (!item || typeof item !== 'object' || Array.isArray(item))
              return [];
            const name = item.name;
            return typeof name === 'string' && name.trim() ? [name] : [];
          })
        : Array.isArray(context.serviceNames)
          ? context.serviceNames.filter(
              (item): item is string => typeof item === 'string',
            )
          : [],
      offeredServiceIds: Array.isArray(context.offeredServiceIds)
        ? context.offeredServiceIds.filter(
            (item): item is string => typeof item === 'string',
          )
        : services.flatMap((item) =>
            item &&
            typeof item === 'object' &&
            !Array.isArray(item) &&
            typeof item.id === 'string'
              ? [item.id]
              : [],
          ),
      referencePrice:
        referencePrice ??
        (typeof context.referencePrice === 'number' &&
        context.referencePrice > 0
          ? context.referencePrice
          : undefined),
    };
  }

  private providerDurationAdvice(value: Prisma.JsonValue | undefined): string {
    if (
      !value ||
      typeof value !== 'object' ||
      Array.isArray(value) ||
      !Array.isArray(value.suggestedProviders)
    )
      return '';
    const durations = value.suggestedProviders.flatMap((item) => {
      if (
        !item ||
        typeof item !== 'object' ||
        Array.isArray(item) ||
        item.available !== true ||
        !item.service ||
        typeof item.service !== 'object' ||
        Array.isArray(item.service)
      )
        return [];
      const minutes = item.service.durationMinutes;
      return typeof minutes === 'number' &&
        Number.isFinite(minutes) &&
        minutes > 0
        ? [minutes]
        : [];
    });
    if (!durations.length) return '';
    const min = Math.min(...durations);
    const max = Math.max(...durations);
    return min === max
      ? `Thời lượng dịch vụ trên thẻ chuyên viên là ${min} phút. Thời gian di chuyển được tính riêng.`
      : `Các chuyên viên vừa gợi ý ghi thời lượng từ ${min} đến ${max} phút. Thời gian di chuyển được tính riêng.`;
  }
}
