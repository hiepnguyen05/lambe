import { Injectable } from '@nestjs/common';
import { isDeepStrictEqual } from 'node:util';
import { PrismaService } from '../../../infrastructure/persistence/postgres/prisma.service';
import type { AiConsultationResult } from './ai-consultation-result';

@Injectable()
export class AiRecommendationRefreshService {
  constructor(private readonly prisma: PrismaService) {}

  async refresh(result: AiConsultationResult) {
    return (await this.refreshMany([result]))[0];
  }

  // One set of queries for the whole history page, rather than a query per message/card.
  async refreshMany(results: AiConsultationResult[]) {
    if (!results.length) return [];
    const serviceIds = [
      ...new Set(
        results.flatMap((r) => (r.suggestedServices ?? []).map((s) => s.id)),
      ),
    ];
    const providerServiceIds = [
      ...new Set(
        results.flatMap((r) =>
          (r.suggestedProviders ?? []).flatMap((p) => {
            const id = p.service?.id;
            return typeof id === 'string' ? [id] : [];
          }),
        ),
      ),
    ];
    const [services, providerServices] = await Promise.all([
      this.prisma.service.findMany({
        where: {
          id: { in: serviceIds },
          status: 'ACTIVE',
          category: { status: 'ACTIVE' },
        },
        select: {
          id: true,
          name: true,
          slug: true,
          minPriceAmount: true,
          maxPriceAmount: true,
          currencyCode: true,
          description: true,
          coverImageUrl: true,
          defaultDurationMinutes: true,
        },
      }),
      this.prisma.providerService.findMany({
        where: {
          id: { in: providerServiceIds },
          status: 'ACTIVE',
          provider: {
            providerType: 'INDIVIDUAL',
            status: 'ACTIVE',
            user: { status: 'ACTIVE' },
          },
          service: { status: 'ACTIVE', category: { status: 'ACTIVE' } },
        },
        select: {
          id: true,
          providerId: true,
          priceAmount: true,
          durationMinutes: true,
          provider: { select: { displayName: true, avatarUrl: true } },
          service: {
            select: { id: true, name: true, slug: true, currencyCode: true },
          },
        },
      }),
    ]);
    const serviceMap = new Map(services.map((s) => [s.id, s]));
    const providerMap = new Map(providerServices.map((s) => [s.id, s]));
    return results.map((result) => {
      const suggestedServices = (result.suggestedServices ?? []).flatMap(
        (s) => {
          const current = serviceMap.get(s.id);
          if (!current) return [];
          const {
            description,
            coverImageUrl,
            defaultDurationMinutes,
            ...facts
          } = current;
          return [
            {
              ...s,
              ...facts,
              ...(description ? { description } : {}),
              ...(coverImageUrl ? { coverImageUrl } : {}),
              ...(defaultDurationMinutes
                ? { durationMinutes: defaultDurationMinutes }
                : {}),
            },
          ];
        },
      );
      const activeIds = new Set(suggestedServices.map((s) => s.id));
      const suggestedProviders = (result.suggestedProviders ?? []).flatMap(
        (provider) => {
          const service = provider.service;
          const current = service?.id ? providerMap.get(service.id) : undefined;
          if (
            !current ||
            current.providerId !== provider.id ||
            !activeIds.has(current.service.id)
          )
            return [];
          return [
            {
              ...provider,
              ...current.provider,
              service: {
                ...service,
                id: current.id,
                priceAmount: current.priceAmount,
                durationMinutes: current.durationMinutes,
                service: { ...service?.service, ...current.service },
              },
            },
          ];
        },
      );
      const nextActions = (result.nextActions ?? []).filter((action) => {
        switch (action.type) {
          case 'VIEW_SERVICE':
          case 'FIND_PROVIDER':
            return !!action.targetId && activeIds.has(action.targetId);
          case 'VIEW_INSPIRATION':
            return false;
          case 'CREATE_QUOTE':
            return suggestedProviders.length > 0;
          case 'SELECT_ADDRESS':
          case 'SELECT_BOOKING_TIME':
            return activeIds.size > 0;
          default:
            return false;
        }
      });
      const changed = !isDeepStrictEqual(
        [
          result.suggestedServices ?? [],
          result.suggestedProviders ?? [],
          result.suggestedPosts ?? [],
        ],
        [suggestedServices, suggestedProviders, []],
      );
      return {
        ...result,
        suggestedServices,
        suggestedProviders,
        suggestedPosts: [],
        nextActions,
        suggestionsExpired: changed,
        conversionPrompt: activeIds.size ? result.conversionPrompt : null,
        nextAction: !activeIds.size
          ? ('CONTINUE_CONSULTATION' as const)
          : result.nextAction === 'SHOW_PROVIDERS' && !suggestedProviders.length
            ? ('REQUEST_BOOKING_TIME' as const)
            : result.nextAction,
      };
    });
  }
}
