import {
  BadRequestException,
  Inject,
  Injectable,
  Optional,
  NotFoundException,
} from '@nestjs/common';
import {
  ProviderProfileStatus,
  ProviderServiceStatus,
  ServiceCategoryStatus,
  ServiceStatus,
  UserStatus,
  BookingType,
} from '@prisma/client';
import { calculateDistanceKm } from '../../../common/utils/distance.util';
import {
  PROVIDER_LOCATION_STORE,
  type ProviderLocationStore,
} from '../../../infrastructure/location/provider-location.store';
import { PrismaService } from '../../../infrastructure/persistence/postgres/prisma.service';
import { OrderReviewService } from '../../orders/application/reviews/order-review.service';
import type {
  NearbyProvidersDto,
  ProviderSearchDto,
} from '../dto/provider-search.dto';
import {
  DiscoveryCacheService,
  type CachedAreaCandidate,
  type CachedCustomerOnboarding,
  type CachedProviderSummary,
} from './discovery-cache.service';
import {
  hasActiveOnboarding,
  selectOfferingForOnboarding,
} from '../domain/onboarding-matching.policy';
import { ScheduledProviderCandidatesService } from './scheduled-provider-candidates.service';
import { BookingCalendarService } from '../../orders/application/scheduling/booking-calendar.service';
import { OrderEligibilityService } from '../../orders/application/order-eligibility.service';
import { resolveOrderTime } from '../../orders/domain/order-time.policy';
import { bookingIds } from '../../orders/domain/booking-basket.policy';
import {
  assessSlot,
  suggestSlots,
  DAY,
  MINUTE,
  travelMinutes,
  PREPARATION_MINUTES,
  ASAP_RESPONSE_MINUTES,
  SCHEDULE_LEAD_MINUTES,
  type BusyInterval,
} from '../../orders/domain/booking-calendar.policy';
import {
  calculateTravelFee,
  estimateTravelDistanceKm,
} from '../../orders/domain/travel-fee.policy';
import { calculateCommission } from '../../orders/domain/commission.policy';

function asapStartAt(now: Date, distanceKm: number) {
  return new Date(
    now.getTime() +
      (ASAP_RESPONSE_MINUTES +
        travelMinutes(distanceKm) +
        PREPARATION_MINUTES) *
        MINUTE,
  );
}

function presentProviderVisit(
  provider: Pick<
    CachedProviderSummary,
    | 'id'
    | 'providerType'
    | 'displayName'
    | 'avatarUrl'
    | 'biography'
    | 'experienceYears'
    | 'serviceAreaName'
  >,
  distanceKm: number,
  startAt: Date,
  durationMinutes: number,
  available: boolean,
  reason: string | null,
) {
  const estimatedTravelDistanceKm = estimateTravelDistanceKm(distanceKm);
  return {
    id: provider.id,
    providerId: provider.id,
    providerType: provider.providerType,
    displayName: provider.displayName,
    avatarUrl: provider.avatarUrl,
    biography: provider.biography,
    experienceYears: provider.experienceYears,
    serviceAreaName: provider.serviceAreaName,
    distanceKm: Math.round(distanceKm * 10) / 10,
    estimatedTravelDistanceKm,
    estimatedTravelFeeAmount: calculateTravelFee(estimatedTravelDistanceKm),
    available,
    reason: available ? null : (reason ?? 'PROVIDER_BUSY'),
    expectedStartAt: startAt,
    expectedEndAt: new Date(startAt.getTime() + durationMinutes * MINUTE),
    requiresProviderConfirmation: true,
    estimateSource: 'CONSERVATIVE_DISTANCE',
  };
}

type ProviderVisit = ReturnType<typeof presentProviderVisit>;
function compareAvailability(a: ProviderVisit, b: ProviderVisit) {
  return (
    Number(b.available) - Number(a.available) ||
    a.distanceKm - b.distanceKm ||
    a.id.localeCompare(b.id)
  );
}

@Injectable()
export class ProviderDiscoveryService {
  constructor(
    private readonly prisma: PrismaService,
    @Inject(PROVIDER_LOCATION_STORE)
    private readonly locations: ProviderLocationStore,
    private readonly calendar: BookingCalendarService,
    private readonly scheduled: ScheduledProviderCandidatesService,
    private readonly eligibility: OrderEligibilityService,
    private readonly reviews: OrderReviewService,
    @Optional() private readonly discoveryCache?: DiscoveryCacheService,
  ) {}

  async search(
    userId: string,
    dto: ProviderSearchDto,
    excludedProviderIds?: ReadonlySet<string>,
    allowMixedCategories = false,
  ) {
    const serviceIds = bookingIds(dto.serviceId, dto.serviceIds);
    if (serviceIds.length > 1) {
      const services = await this.prisma.service.findMany({
        where: {
          id: { in: serviceIds },
          status: ServiceStatus.ACTIVE,
          category: { status: ServiceCategoryStatus.ACTIVE },
        },
        select: { categoryId: true },
      });
      if (
        services.length !== serviceIds.length ||
        (!allowMixedCategories &&
          new Set(services.map((item) => item.categoryId)).size !== 1)
      ) {
        throw new BadRequestException(
          'Các dịch vụ phải đang hoạt động và cùng danh mục.',
        );
      }
    }
    const origin = await this.resolveOrigin(userId, dto);
    return this.searchIndividuals(
      userId,
      dto,
      origin,
      serviceIds,
      excludedProviderIds,
    );
  }

  private async searchIndividuals(
    userId: string,
    dto: ProviderSearchDto,
    origin: { latitude: number; longitude: number },
    serviceIds: string[],
    excludedProviderIds?: ReadonlySet<string>,
  ) {
    const radiusKm = dto.radiusKm ?? 10;
    const limit = dto.limit ?? 20;
    const now = new Date();
    const bookingType = dto.bookingType ?? BookingType.ASAP;
    const requestedTime = resolveOrderTime(bookingType, dto.scheduledAt, now);
    const candidates =
      bookingType === BookingType.SCHEDULED
        ? await this.scheduled.find(
            serviceIds.length === 1 ? serviceIds[0] : serviceIds,
            origin.latitude,
            origin.longitude,
            radiusKm,
          )
        : await this.locations.findNearby(
            origin.latitude,
            origin.longitude,
            radiusKm,
            300,
          );
    const eligibleCandidates = excludedProviderIds
      ? candidates.filter(
          (candidate) => !excludedProviderIds.has(candidate.providerId),
        )
      : candidates;
    if (!eligibleCandidates.length) {
      return {
        success: true,
        data: [],
        meta: {
          radiusKm,
          count: 0,
          bookingType,
          candidateLimit: 300,
          searchLimited: false,
        },
      };
    }

    const providers = await this.prisma.providerProfile.findMany({
      where: {
        id: { in: eligibleCandidates.map((item) => item.providerId) },
        providerType: 'INDIVIDUAL',
        AND: [
          ...(dto.providerId ? [{ id: dto.providerId }] : []),
          ...serviceIds.map((serviceId) => ({
            services: {
              some: {
                serviceId,
                status: ProviderServiceStatus.ACTIVE,
                service: {
                  status: ServiceStatus.ACTIVE,
                  category: { status: ServiceCategoryStatus.ACTIVE },
                },
              },
            },
          })),
        ],
        status: ProviderProfileStatus.ACTIVE,
        setupCompletedAt: { not: null },
        user: { status: UserStatus.ACTIVE },
        userId: { not: userId },
        orders: { none: { status: 'SAFETY_HOLD' } },
      },
      select: {
        id: true,
        providerType: true,
        displayName: true,
        avatarUrl: true,
        biography: true,
        experienceYears: true,
        serviceAreaName: true,
        serviceRadiusKm: true,
        workingHours: {
          select: { dayOfWeek: true, startMinute: true, endMinute: true },
        },
        wallet: { select: { balanceAmount: true, heldAmount: true } },
        services: {
          where: {
            serviceId: { in: serviceIds },
            status: ProviderServiceStatus.ACTIVE,
            service: {
              status: ServiceStatus.ACTIVE,
              category: { status: ServiceCategoryStatus.ACTIVE },
            },
          },
          select: {
            id: true,
            priceAmount: true,
            durationMinutes: true,
            description: true,
            service: {
              select: {
                id: true,
                name: true,
                slug: true,
                currencyCode: true,
                targetAudience: true,
                defaultDurationMinutes: true,
              },
            },
          },
        },
      },
    });
    const providerMap = new Map(
      providers.map((provider) => [provider.id, provider]),
    );
    const calendars = await this.calendar.read(
      providers.map((provider) => provider.id),
      bookingType === BookingType.ASAP ? now : requestedTime,
      new Date(requestedTime.getTime() + DAY),
      now,
    );

    const ranked = eligibleCandidates
      .flatMap((candidate) => {
        const provider = providerMap.get(candidate.providerId);
        if (
          !provider ||
          serviceIds.some(
            (id) =>
              !provider.services.some((offering) => offering.service.id === id),
          ) ||
          provider.serviceRadiusKm === null ||
          candidate.distanceKm > provider.serviceRadiusKm
        ) {
          return [];
        }

        const services = serviceIds.map((id) =>
          provider.services.find((offering) => offering.service.id === id)!,
        );
        const servicePriceAmount = services.reduce(
          (sum, offering) => sum + offering.priceAmount,
          0,
        );
        if (
          !this.eligibility.canReceiveNewOrder(
            provider.wallet,
            calculateCommission(servicePriceAmount),
          )
        )
          return [];
        const durationMinutes = services.reduce(
          (sum, offering) =>
            sum +
            (offering.durationMinutes ??
              offering.service.defaultDurationMinutes ??
              60),
          0,
        );
        const blocks = calendars.get(provider.id) ?? [];
        const startAt =
          bookingType === BookingType.ASAP
            ? asapStartAt(now, candidate.distanceKm)
            : requestedTime;
        const assessment = assessSlot({
          startAt,
          durationMinutes,
          point: origin,
          hours: provider.workingHours,
          blocks,
          reservationStartAt:
            bookingType === BookingType.ASAP ? now : undefined,
        });
        const available =
          assessment.available &&
          !(
            bookingType === BookingType.ASAP &&
            blocks.some((block) => block.executing)
          );
        const suggestionInput = available
          ? null
          : {
              startAt: new Date(
                Math.max(
                  startAt.getTime(),
                  now.getTime() + SCHEDULE_LEAD_MINUTES * MINUTE,
                ),
              ),
              until: new Date(
                Math.min(
                  now.getTime() + 30 * DAY,
                  requestedTime.getTime() + DAY,
                ),
              ),
              durationMinutes,
              point: origin,
              hours: provider.workingHours,
              blocks,
              limit: 3,
            };

        return [
          {
            ...presentProviderVisit(
              provider,
              candidate.distanceKm,
              startAt,
              durationMinutes,
              available,
              assessment.reason,
            ),
            suggestionInput,
            service: services[0],
            services,
            servicePriceAmount,
            durationMinutes,
          },
        ];
      })
      .sort(compareAvailability)
      .slice(0, limit);
    const reviewSummaries = await this.reviews.providerSummaries(
      ranked.map((provider) => provider.id),
    );
    const data = ranked.map(({ suggestionInput, ...provider }) => ({
      ...provider,
      reviewSummary: reviewSummaries.get(provider.id) ?? {
        count: 0,
        averageRating: null,
      },
      suggestedSlots: suggestionInput ? suggestSlots(suggestionInput) : [],
    }));

    return {
      success: true,
      data,
      meta: {
        radiusKm,
        count: data.length,
        bookingType,
        candidateLimit: 300,
        searchLimited: candidates.length >= 300,
      },
    };
  }

  async nearby(userId: string, dto: NearbyProvidersDto) {
    const origin = await this.resolveOrigin(userId, dto);
    const radiusKm = dto.radiusKm ?? 30;
    const limit = dto.limit ?? 10;
    const now = new Date();

    const [onboarding, onlineCandidates, areaCandidates] = await Promise.all([
      this.loadCustomerOnboarding(userId),
      this.locations
        .findNearby(origin.latitude, origin.longitude, radiusKm, 300)
        .catch(() => []),
      this.loadAreaCandidates(origin.latitude, origin.longitude, radiusKm),
    ]);

    const mergedById = new Map<
      string,
      { providerId: string; distanceKm: number; liveOnline: boolean }
    >();
    for (const item of onlineCandidates) {
      mergedById.set(item.providerId, {
        providerId: item.providerId,
        distanceKm: item.distanceKm,
        liveOnline: true,
      });
    }
    for (const item of areaCandidates) {
      if (mergedById.has(item.providerId)) continue;
      const distanceKm = calculateDistanceKm(origin, {
        latitude: item.serviceAreaLatitude,
        longitude: item.serviceAreaLongitude,
      });
      if (distanceKm <= radiusKm && distanceKm <= item.serviceRadiusKm) {
        mergedById.set(item.providerId, {
          providerId: item.providerId,
          distanceKm,
          liveOnline: false,
        });
      }
    }

    if (!mergedById.size) {
      return {
        success: true,
        data: [],
        meta: {
          radiusKm,
          count: 0,
          personalized: false,
          onboardingMatchedCount: 0,
          backfilledCount: 0,
        },
      };
    }

    const summaryMap = await this.loadProviderSummaries([...mergedById.keys()]);
    const hasOnboarding = hasActiveOnboarding(onboarding);

    const eligible = [...mergedById.values()].flatMap((candidate) => {
      const summary = summaryMap.get(candidate.providerId);
      if (
        !summary ||
        summary.userId === userId ||
        summary.services.length === 0 ||
        summary.serviceRadiusKm === null ||
        candidate.distanceKm > summary.serviceRadiusKm
      ) {
        return [];
      }

      const selection = selectOfferingForOnboarding(
        summary.services,
        onboarding,
        hasOnboarding,
      );
      if (
        !this.eligibility.canReceiveNewOrder(
          summary.wallet,
          calculateCommission(selection.offering.priceAmount),
        )
      ) {
        return [];
      }

      return [
        {
          candidate,
          summary,
          offering: selection.offering,
          matchedOnboarding: selection.matchedOnboarding,
        },
      ];
    });

    const onlineIds = eligible
      .filter((item) => item.candidate.liveOnline)
      .map((item) => item.summary.id);
    const calendars: Map<string, BusyInterval[]> = onlineIds.length
      ? await this.calendar.read(
          onlineIds,
          now,
          new Date(now.getTime() + DAY),
          now,
        )
      : new Map<string, BusyInterval[]>();

    const ranked = eligible
      .map(({ candidate, summary, offering, matchedOnboarding }) => {
        const durationMinutes =
          offering.durationMinutes ??
          offering.service.defaultDurationMinutes ??
          60;
        const startAt = asapStartAt(now, candidate.distanceKm);
        const blocks = calendars.get(summary.id) ?? [];
        const assessment = candidate.liveOnline
          ? assessSlot({
              startAt,
              durationMinutes,
              point: origin,
              hours: summary.workingHours,
              blocks,
              reservationStartAt: now,
            })
          : { available: false, reason: 'PROVIDER_OFFLINE' };
        const available =
          candidate.liveOnline &&
          assessment.available &&
          !blocks.some((block) => block.executing);
        const minServicePriceAmount = summary.services.reduce(
          (min, item) => Math.min(min, item.priceAmount),
          offering.priceAmount,
        );
        const categoryNames = Array.from(
          new Set(
            summary.services
              .map((item) => item.service.categoryName?.trim())
              .filter((name): name is string => Boolean(name)),
          ),
        );

        return {
          ...presentProviderVisit(
            summary,
            candidate.distanceKm,
            startAt,
            durationMinutes,
            available,
            assessment.reason,
          ),
          suggestedSlots: [],
          matchedOnboarding,
          minServicePriceAmount,
          categoryNames,
          service: {
            id: offering.id,
            priceAmount: offering.priceAmount,
            durationMinutes,
            description: offering.description,
            service: {
              id: offering.service.id,
              name: offering.service.name,
              slug: offering.service.slug,
              currencyCode: offering.service.currencyCode,
              targetAudience: offering.service.targetAudience,
              defaultDurationMinutes: offering.service.defaultDurationMinutes,
            },
          },
        };
      })
      .sort((a, b) => {
        if (hasOnboarding) {
          const matchCmp =
            Number(b.matchedOnboarding) - Number(a.matchedOnboarding);
          if (matchCmp !== 0) return matchCmp;
        }
        return compareAvailability(a, b);
      });
    const sliced = ranked.slice(0, limit);
    const reviewSummaries = await this.reviews.providerSummaries(
      sliced.map((item) => item.id),
    );
    const data = sliced.map((item) => ({
      ...item,
      reviewSummary: reviewSummaries.get(item.id) ?? {
        count: 0,
        averageRating: null,
      },
    }));

    const onboardingMatchedCount = data.filter(
      (item) => item.matchedOnboarding,
    ).length;

    return {
      success: true,
      data,
      meta: {
        radiusKm,
        count: data.length,
        personalized: hasOnboarding,
        onboardingMatchedCount,
        backfilledCount: data.length - onboardingMatchedCount,
      },
    };
  }

  private async loadCustomerOnboarding(
    userId: string,
  ): Promise<CachedCustomerOnboarding | null> {
    const cached = await this.discoveryCache?.getOnboarding(userId);
    if (cached) return cached;

    const profile = await this.prisma.customerProfile.findUnique({
      where: { userId },
      select: {
        onboardingStatus: true,
        preferredAudience: true,
        pricePreference: true,
        categoryInterests: { select: { categoryId: true } },
        serviceInterests: { select: { serviceId: true } },
      },
    });
    if (!profile) return null;

    const snapshot: CachedCustomerOnboarding = {
      onboardingStatus: profile.onboardingStatus,
      preferredAudience: profile.preferredAudience,
      pricePreference: profile.pricePreference,
      categoryIds: profile.categoryInterests.map((item) => item.categoryId),
      serviceIds: profile.serviceInterests.map((item) => item.serviceId),
    };
    await this.discoveryCache?.setOnboarding(userId, snapshot);
    return snapshot;
  }

  private async loadAreaCandidates(
    latitude: number,
    longitude: number,
    radiusKm: number,
  ): Promise<CachedAreaCandidate[]> {
    const cached = await this.discoveryCache?.getAreaCandidates(
      latitude,
      longitude,
      radiusKm,
    );
    if (cached) return cached;

    const rows = await this.scheduled.findAllInArea(
      latitude,
      longitude,
      radiusKm,
    );
    await this.discoveryCache?.setAreaCandidates(
      latitude,
      longitude,
      radiusKm,
      rows,
    );
    return rows;
  }

  private async loadProviderSummaries(
    providerIds: string[],
  ): Promise<Map<string, CachedProviderSummary>> {
    const cachedMap =
      (await this.discoveryCache?.getProviderSummaries(providerIds)) ??
      new Map<string, CachedProviderSummary>();
    const missingIds = providerIds.filter((id) => !cachedMap.has(id));
    if (!missingIds.length) return cachedMap;

    const providers = await this.prisma.providerProfile.findMany({
      where: {
        id: { in: missingIds },
        providerType: 'INDIVIDUAL',
        status: ProviderProfileStatus.ACTIVE,
        setupCompletedAt: { not: null },
        user: { status: UserStatus.ACTIVE },
        orders: { none: { status: 'SAFETY_HOLD' } },
      },
      select: {
        id: true,
        userId: true,
        providerType: true,
        displayName: true,
        avatarUrl: true,
        biography: true,
        experienceYears: true,
        serviceAreaName: true,
        serviceRadiusKm: true,
        workingHours: {
          select: { dayOfWeek: true, startMinute: true, endMinute: true },
        },
        wallet: { select: { balanceAmount: true, heldAmount: true } },
        services: {
          where: {
            status: ProviderServiceStatus.ACTIVE,
            service: {
              status: ServiceStatus.ACTIVE,
              category: { status: ServiceCategoryStatus.ACTIVE },
            },
          },
          select: {
            id: true,
            priceAmount: true,
            durationMinutes: true,
            description: true,
            service: {
              select: {
                id: true,
                name: true,
                slug: true,
                currencyCode: true,
                targetAudience: true,
                defaultDurationMinutes: true,
                categoryId: true,
                category: { select: { name: true } },
              },
            },
          },
        },
      },
    });

    const fetched: CachedProviderSummary[] = [];
    for (const provider of providers) {
      const summary: CachedProviderSummary = {
        id: provider.id,
        userId: provider.userId,
        providerType: provider.providerType,
        displayName: provider.displayName,
        avatarUrl: provider.avatarUrl,
        biography: provider.biography,
        experienceYears: provider.experienceYears,
        serviceAreaName: provider.serviceAreaName,
        serviceRadiusKm: provider.serviceRadiusKm,
        workingHours: provider.workingHours,
        wallet: provider.wallet,
        services: provider.services.map((offering) => ({
          id: offering.id,
          priceAmount: offering.priceAmount,
          durationMinutes: offering.durationMinutes,
          description: offering.description,
          service: {
            id: offering.service.id,
            name: offering.service.name,
            slug: offering.service.slug,
            currencyCode: offering.service.currencyCode,
            targetAudience: offering.service.targetAudience,
            defaultDurationMinutes:
              offering.service.defaultDurationMinutes ?? 60,
            categoryId: offering.service.categoryId,
            categoryName: offering.service.category?.name,
          },
        })),
      };
      cachedMap.set(provider.id, summary);
      fetched.push(summary);
    }
    await this.discoveryCache?.setProviderSummaries(fetched);
    return cachedMap;
  }

  private async resolveOrigin(
    userId: string,
    dto: Pick<
      ProviderSearchDto,
      'customerAddressId' | 'latitude' | 'longitude'
    >,
  ) {
    if (dto.customerAddressId) {
      const address = await this.prisma.customerAddress.findFirst({
        where: { id: dto.customerAddressId, userId },
        select: { latitude: true, longitude: true },
      });
      if (!address)
        throw new NotFoundException('Không tìm thấy địa chỉ của khách hàng.');
      return address;
    }

    if (dto.latitude === undefined || dto.longitude === undefined) {
      throw new BadRequestException(
        'Cần cung cấp customerAddressId hoặc đầy đủ latitude và longitude.',
      );
    }
    return { latitude: dto.latitude, longitude: dto.longitude };
  }
}
