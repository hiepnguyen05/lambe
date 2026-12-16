import {
  Inject,
  Injectable,
  NotFoundException,
  Optional,
} from '@nestjs/common';
import {
  BookingType,
  ProviderProfileStatus,
  ProviderServiceStatus,
  ServiceCategoryStatus,
  ServiceOrderStatus,
  ServiceStatus,
  UserStatus,
} from '@prisma/client';
import {
  PROVIDER_LOCATION_STORE,
  type ProviderLocationStore,
} from '../../../infrastructure/location/provider-location.store';
import { PrismaService } from '../../../infrastructure/persistence/postgres/prisma.service';
import {
  presentReview,
  publicReviewSelect,
} from '../../orders/application/reviews/order-review.presenter';
import { ACCEPTED_OVERDUE_MINUTES } from '../../orders/domain/order-time.policy';
import { DiscoveryCacheService } from './discovery-cache.service';

@Injectable()
export class PublicProviderProfileService {
  constructor(
    private readonly prisma: PrismaService,
    @Inject(PROVIDER_LOCATION_STORE)
    private readonly locations: ProviderLocationStore,
    @Optional() private readonly discoveryCache?: DiscoveryCacheService,
  ) {}

  async findPublicProfile(providerId: string) {
    const provider = await this.prisma.providerProfile.findFirst({
      where: {
        id: providerId,
        providerType: 'INDIVIDUAL',
        status: ProviderProfileStatus.ACTIVE,
        user: { status: UserStatus.ACTIVE },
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
        _count: { select: { orders: { where: { status: 'SAFETY_HOLD' } } } },
        workingHours: {
          orderBy: [{ dayOfWeek: 'asc' }, { startMinute: 'asc' }],
          select: { dayOfWeek: true, startMinute: true, endMinute: true },
        },
        services: {
          where: {
            status: ProviderServiceStatus.ACTIVE,
            service: {
              status: ServiceStatus.ACTIVE,
              category: { status: ServiceCategoryStatus.ACTIVE },
            },
          },
          orderBy: { createdAt: 'asc' },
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
                iconUrl: true,
                coverImageUrl: true,
                currencyCode: true,
                targetAudience: true,
                category: {
                  select: { name: true, slug: true, iconUrl: true },
                },
              },
            },
          },
        },
      },
    });
    if (!provider) {
      throw new NotFoundException(
        'Không tìm thấy nhà cung cấp đang hoạt động.',
      );
    }
    const { _count, ...publicProvider } = provider;
    const [online, stats, recentReviews] = await Promise.all([
      _count.orders === 0
        ? this.locations.isOnline(provider.id).catch(() => false)
        : Promise.resolve(false),
      this.loadPublicProviderStats(providerId),
      this.prisma.orderReview.findMany({
        where: { providerId },
        orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
        take: 5,
        select: {
          ...publicReviewSelect,
          customer: {
            select: {
              id: true,
              fullName: true,
              avatarUrl: true,
            },
          },
        },
      }),
    ]);

    return {
      success: true,
      data: {
        ...publicProvider,
        serviceRadiusKm: provider.serviceRadiusKm ?? 5,
        online,
        stats,
        reviews: recentReviews.map((r) => ({
          ...presentReview(r),
          createdAt: r.createdAt.toISOString(),
          customerName: r.customer?.fullName ?? 'Khách hàng',
          customerAvatar: r.customer?.avatarUrl,
        })),
      },
    };
  }

  private async loadPublicProviderStats(providerId: string) {
    const cached =
      await this.discoveryCache?.getPublicProviderStats(providerId);
    if (cached) return cached;

    const [reviewSummary, completedOrdersCount, orderStats] = await Promise.all(
      [
        this.prisma.orderReview.aggregate({
          where: { providerId },
          _count: { id: true },
          _avg: { rating: true },
        }),
        this.prisma.serviceOrder
          ? this.prisma.serviceOrder
              .count({
                where: { providerId, status: ServiceOrderStatus.COMPLETED },
              })
              .catch(() => null)
          : Promise.resolve(null),
        this.prisma.serviceOrder?.findMany
          ? this.prisma.serviceOrder
              .findMany({
                where: {
                  providerId,
                  OR: [
                    { acceptedAt: { not: null } },
                    {
                      status: {
                        in: [
                          ServiceOrderStatus.REJECTED,
                          ServiceOrderStatus.EXPIRED,
                        ],
                      },
                    },
                  ],
                },
                select: {
                  bookingType: true,
                  acceptedAt: true,
                  arrivedAt: true,
                  expectedStartAt: true,
                },
                orderBy: { createdAt: 'desc' },
                take: 200,
              })
              .catch(() => null)
          : Promise.resolve(null),
      ],
    );
    const rows = orderStats ?? [];
    const acceptedCount = rows.filter((o) => o.acceptedAt !== null).length;
    const acceptanceRate =
      rows.length > 0
        ? Math.round((acceptedCount / rows.length) * 1000) / 10
        : null;
    const scheduledArrived = rows.filter(
      (o) => o.bookingType === BookingType.SCHEDULED && o.arrivedAt !== null,
    );
    const onTimeCount = scheduledArrived.filter(
      (o) =>
        o.arrivedAt!.getTime() <=
        o.expectedStartAt.getTime() + ACCEPTED_OVERDUE_MINUTES * 60_000,
    ).length;
    const onTimeRate =
      scheduledArrived.length > 0
        ? Math.round((onTimeCount / scheduledArrived.length) * 1000) / 10
        : null;

    const stats = {
      rating: reviewSummary._avg.rating,
      reviewCount: reviewSummary._count.id,
      completedOrdersCount: completedOrdersCount ?? 0,
      acceptanceRate,
      onTimeRate,
    };
    if (completedOrdersCount !== null && orderStats !== null) {
      await this.discoveryCache?.setPublicProviderStats(providerId, stats);
    }
    return stats;
  }
}
