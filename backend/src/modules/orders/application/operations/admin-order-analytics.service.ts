import { Inject, Injectable, Optional } from '@nestjs/common';
import { InternalRole, Prisma, ServiceOrderStatus } from '@prisma/client';
import {
  CACHE_STORE,
  type CacheStore,
} from '../../../../infrastructure/cache/cache-store';
import { PrismaService } from '../../../../infrastructure/persistence/postgres/prisma.service';
import type { AuthenticatedInternalAccount } from '../../../internal-auth/types/authenticated-internal-account.type';
import type { AdminDashboardPeriod } from '../../dto/admin-order-query.dto';

const DAY_MS = 24 * 60 * 60_000;
const VN_OFFSET_MS = 7 * 60 * 60_000;
const ANALYTICS_CACHE_TTL_SECONDS = 45;

function vnLocal(date: Date): Date {
  return new Date(date.getTime() + VN_OFFSET_MS);
}

function startOfVnDay(date: Date): Date {
  const local = vnLocal(date);
  return new Date(
    Date.UTC(local.getUTCFullYear(), local.getUTCMonth(), local.getUTCDate()) -
      VN_OFFSET_MS,
  );
}

function growthPercentage(current: number, previous: number): number {
  if (previous === 0) return current === 0 ? 0 : 100;
  return Math.round(((current - previous) / previous) * 1000) / 10;
}

function resolvePeriodBounds(period: AdminDashboardPeriod, now: Date) {
  const todayStart = startOfVnDay(now);
  if (period === 'today') {
    return {
      currentFrom: todayStart,
      prevFrom: new Date(todayStart.getTime() - DAY_MS),
      prevTo: new Date(now.getTime() - DAY_MS),
    };
  }
  if (period === 'month') {
    const local = vnLocal(now);
    const currentFrom = new Date(
      Date.UTC(local.getUTCFullYear(), local.getUTCMonth(), 1) - VN_OFFSET_MS,
    );
    const prevFrom = new Date(
      Date.UTC(local.getUTCFullYear(), local.getUTCMonth() - 1, 1) -
        VN_OFFSET_MS,
    );
    const prevTo = new Date(
      prevFrom.getTime() + (now.getTime() - currentFrom.getTime()),
    );
    return { currentFrom, prevFrom, prevTo };
  }
  const days = period === '30d' ? 30 : 7;
  const currentFrom = new Date(now.getTime() - days * DAY_MS);
  return {
    currentFrom,
    prevFrom: new Date(now.getTime() - days * 2 * DAY_MS),
    prevTo: currentFrom,
  };
}

@Injectable()
export class AdminOrderAnalyticsService {
  constructor(
    private readonly prisma: PrismaService,
    @Optional() @Inject(CACHE_STORE) private readonly cache?: CacheStore,
  ) {}

  async analytics(
    period: AdminDashboardPeriod,
    actor: AuthenticatedInternalAccount,
  ) {
    const canReadAlerts = actor.roles.some(
      (role) => role === InternalRole.ADMIN || role === InternalRole.SUPPORT,
    );
    const cacheKey = `lambe:admin:order-analytics:v1:${period}:${canReadAlerts ? '1' : '0'}`;
    const cached = await this.cache
      ?.get<Record<string, unknown>>(cacheKey)
      .catch(() => null);
    if (cached) return cached;

    const now = new Date();
    const { currentFrom, prevFrom, prevTo } = resolvePeriodBounds(period, now);
    const growthStart = new Date(now.getTime() - 28 * DAY_MS);

    const [
      curGroups,
      prevGroups,
      topServices,
      completedServiceGmv,
      activeProviders,
      newProvidersInPeriod,
      urgentAlertsCount,
      recentAlerts,
      trendRows,
      growthRows,
    ] = await Promise.all([
      this.prisma.serviceOrder.groupBy({
        by: ['status'],
        where: { createdAt: { gte: currentFrom, lte: now } },
        _count: { id: true },
        _sum: { totalAmount: true },
      }),
      this.prisma.serviceOrder.groupBy({
        by: ['status'],
        where: { createdAt: { gte: prevFrom, lt: prevTo } },
        _count: { id: true },
        _sum: { totalAmount: true },
      }),
      this.prisma.serviceOrder.groupBy({
        by: ['serviceName'],
        where: { createdAt: { gte: currentFrom, lte: now } },
        _count: { id: true },
        orderBy: { _count: { id: 'desc' } },
        take: 5,
      }),
      this.prisma.serviceOrder.groupBy({
        by: ['serviceName'],
        where: {
          createdAt: { gte: currentFrom, lte: now },
          status: ServiceOrderStatus.COMPLETED,
        },
        _sum: { totalAmount: true },
      }),
      this.prisma.providerProfile.count({ where: { status: 'ACTIVE' } }),
      this.prisma.providerProfile.count({
        where: {
          status: 'ACTIVE',
          createdAt: { gte: currentFrom, lte: now },
        },
      }),
      canReadAlerts
        ? this.prisma.orderOperationalAlert.count({ where: { status: 'OPEN' } })
        : Promise.resolve(0),
      canReadAlerts
        ? this.prisma.orderOperationalAlert.findMany({
            where: { status: { not: 'RESOLVED' } },
            orderBy: { detectedAt: 'desc' },
            take: 5,
            select: {
              id: true,
              type: true,
              status: true,
              detectedAt: true,
              order: {
                select: {
                  id: true,
                  serviceName: true,
                  providerDisplayName: true,
                },
              },
            },
          })
        : Promise.resolve([]),
      period === 'today'
        ? this.prisma.$queryRaw<
            Array<{
              bucket: string;
              orders: bigint | number;
              revenue: bigint | number;
            }>
          >(Prisma.sql`
            SELECT lpad((floor(extract(hour from ("createdAt" AT TIME ZONE 'Asia/Ho_Chi_Minh')) / 2) * 2)::int::text, 2, '0') || ':00' AS bucket,
                   COUNT(*)::bigint AS orders,
                   COALESCE(SUM(CASE WHEN "status" = 'COMPLETED' THEN "totalAmount" ELSE 0 END), 0)::bigint AS revenue
            FROM "service_orders"
            WHERE "createdAt" >= ${currentFrom} AND "createdAt" <= ${now}
            GROUP BY 1
          `)
        : this.prisma.$queryRaw<
            Array<{
              bucket: string;
              orders: bigint | number;
              revenue: bigint | number;
            }>
          >(Prisma.sql`
            SELECT extract(day from ("createdAt" AT TIME ZONE 'Asia/Ho_Chi_Minh'))::int::text || '/' || extract(month from ("createdAt" AT TIME ZONE 'Asia/Ho_Chi_Minh'))::int::text AS bucket,
                   COUNT(*)::bigint AS orders,
                   COALESCE(SUM(CASE WHEN "status" = 'COMPLETED' THEN "totalAmount" ELSE 0 END), 0)::bigint AS revenue
            FROM "service_orders"
            WHERE "createdAt" >= ${currentFrom} AND "createdAt" <= ${now}
            GROUP BY 1
          `),
      canReadAlerts
        ? this.prisma.$queryRaw<
            Array<{
              week_index: number;
              customers: bigint | number;
              providers: bigint | number;
            }>
          >(Prisma.sql`
            WITH customer_buckets AS (
              SELECT LEAST(4, GREATEST(1, FLOOR(EXTRACT(EPOCH FROM (u."createdAt" - ${growthStart})) / 604800)::int + 1)) AS week_index,
                     COUNT(*)::bigint AS cnt
              FROM "users" u
              JOIN "user_role_assignments" r ON r."userId" = u."id" AND r."role" = 'CUSTOMER'
              WHERE u."createdAt" >= ${growthStart} AND u."createdAt" <= ${now}
              GROUP BY 1
            ),
            provider_buckets AS (
              SELECT LEAST(4, GREATEST(1, FLOOR(EXTRACT(EPOCH FROM (p."createdAt" - ${growthStart})) / 604800)::int + 1)) AS week_index,
                     COUNT(*)::bigint AS cnt
              FROM "provider_profiles" p
              WHERE p."createdAt" >= ${growthStart} AND p."createdAt" <= ${now}
              GROUP BY 1
            )
            SELECT w.week_index,
                   COALESCE(c.cnt, 0)::bigint AS customers,
                   COALESCE(p.cnt, 0)::bigint AS providers
            FROM generate_series(1, 4) AS w(week_index)
            LEFT JOIN customer_buckets c ON c.week_index = w.week_index
            LEFT JOIN provider_buckets p ON p.week_index = w.week_index
            ORDER BY w.week_index ASC
          `)
        : this.prisma.$queryRaw<
            Array<{
              week_index: number;
              customers: bigint | number;
              providers: bigint | number;
            }>
          >(Prisma.sql`
            WITH provider_buckets AS (
              SELECT LEAST(4, GREATEST(1, FLOOR(EXTRACT(EPOCH FROM (p."createdAt" - ${growthStart})) / 604800)::int + 1)) AS week_index,
                     COUNT(*)::bigint AS cnt
              FROM "provider_profiles" p
              WHERE p."createdAt" >= ${growthStart} AND p."createdAt" <= ${now}
              GROUP BY 1
            )
            SELECT w.week_index,
                   0::bigint AS customers,
                   COALESCE(p.cnt, 0)::bigint AS providers
            FROM generate_series(1, 4) AS w(week_index)
            LEFT JOIN provider_buckets p ON p.week_index = w.week_index
            ORDER BY w.week_index ASC
          `),
    ]);

    const summarizeOrders = (groups: typeof curGroups) => {
      let total = 0;
      let completed = 0;
      let gmv = 0;
      let active = 0;
      let pending = 0;
      let cancelled = 0;
      let disputed = 0;
      for (const row of groups) {
        const count = row._count.id;
        const amount = Number(row._sum.totalAmount ?? 0);
        total += count;
        if (row.status === ServiceOrderStatus.COMPLETED) {
          completed += count;
          gmv += amount;
        } else if (
          row.status === ServiceOrderStatus.EN_ROUTE ||
          row.status === ServiceOrderStatus.ARRIVED ||
          row.status === ServiceOrderStatus.IN_PROGRESS
        ) {
          active += count;
        } else if (
          row.status === ServiceOrderStatus.PENDING_PROVIDER ||
          row.status === ServiceOrderStatus.ACCEPTED
        ) {
          pending += count;
        } else if (
          row.status === ServiceOrderStatus.CANCELLED ||
          row.status === ServiceOrderStatus.REJECTED ||
          row.status === ServiceOrderStatus.EXPIRED
        ) {
          cancelled += count;
        } else {
          disputed += count;
        }
      }
      const completionRate =
        total > 0 ? Math.round((completed / total) * 100) : 0;
      return {
        total,
        completed,
        gmv,
        completionRate,
        counts: { completed, active, pending, cancelled, disputed },
      };
    };

    const currentSummary = summarizeOrders(curGroups);
    const prevSummary = summarizeOrders(prevGroups);

    const trendLookup = new Map(
      trendRows.map((row) => [
        row.bucket,
        { orders: Number(row.orders), revenue: Number(row.revenue) },
      ]),
    );
    const revenueTrend: Array<{
      date: string;
      rawDate: string;
      revenue: number;
      orders: number;
    }> = [];
    if (period === 'today') {
      for (let h = 0; h <= 22; h += 2) {
        const label = `${String(h).padStart(2, '0')}:00`;
        const hit = trendLookup.get(label);
        revenueTrend.push({
          date: label,
          rawDate: label,
          revenue: hit?.revenue ?? 0,
          orders: hit?.orders ?? 0,
        });
      }
    } else {
      const startDay = startOfVnDay(currentFrom);
      const endDay = startOfVnDay(now);
      for (let ts = startDay.getTime(); ts <= endDay.getTime(); ts += DAY_MS) {
        const local = vnLocal(new Date(ts));
        const key = `${local.getUTCDate()}/${local.getUTCMonth() + 1}`;
        const hit = trendLookup.get(key);
        revenueTrend.push({
          date: key,
          rawDate: key,
          revenue: hit?.revenue ?? 0,
          orders: hit?.orders ?? 0,
        });
      }
    }

    const totalStatus = currentSummary.total || 1;
    const statusDistribution = [
      {
        status: 'COMPLETED',
        label: 'Hoàn tất',
        count: currentSummary.counts.completed,
        percentage: Math.round(
          (currentSummary.counts.completed / totalStatus) * 100,
        ),
        color: '#10b981',
      },
      {
        status: 'ACTIVE',
        label: 'Đang thực hiện',
        count: currentSummary.counts.active,
        percentage: Math.round(
          (currentSummary.counts.active / totalStatus) * 100,
        ),
        color: '#06b6d4',
      },
      {
        status: 'PENDING',
        label: 'Chờ tiếp nhận',
        count: currentSummary.counts.pending,
        percentage: Math.round(
          (currentSummary.counts.pending / totalStatus) * 100,
        ),
        color: '#f59e0b',
      },
      {
        status: 'CANCELLED',
        label: 'Đã hủy',
        count: currentSummary.counts.cancelled,
        percentage: Math.round(
          (currentSummary.counts.cancelled / totalStatus) * 100,
        ),
        color: '#94a3b8',
      },
      {
        status: 'DISPUTED',
        label: 'Tranh chấp',
        count: currentSummary.counts.disputed,
        percentage: Math.round(
          (currentSummary.counts.disputed / totalStatus) * 100,
        ),
        color: '#f43f5e',
      },
    ];

    const serviceRevenueMap = new Map(
      completedServiceGmv.map((row) => [
        row.serviceName,
        Number(row._sum.totalAmount ?? 0),
      ]),
    );
    const categoryBreakdown = topServices.map((row) => ({
      name: row.serviceName || 'Dịch vụ khác',
      orders: row._count.id,
      revenue: serviceRevenueMap.get(row.serviceName) ?? 0,
      percentage:
        currentSummary.total > 0
          ? Math.round((row._count.id / currentSummary.total) * 100)
          : 0,
    }));

    const growthMap = new Map(
      growthRows.map((row) => [Number(row.week_index), row]),
    );
    const growthTrend = [1, 2, 3, 4].map((index) => {
      const row = growthMap.get(index);
      return {
        period: `Tuần ${index}`,
        newCustomers: canReadAlerts ? Number(row?.customers ?? 0) : 0,
        newProviders: Number(row?.providers ?? 0),
      };
    });

    const payload = {
      success: true,
      data: {
        period,
        kpis: {
          gmv: currentSummary.gmv,
          gmvGrowth: growthPercentage(currentSummary.gmv, prevSummary.gmv),
          totalBookings: currentSummary.total,
          bookingGrowth: growthPercentage(
            currentSummary.total,
            prevSummary.total,
          ),
          completionRate: currentSummary.completionRate,
          completionRateDelta:
            currentSummary.completionRate - prevSummary.completionRate,
          activeProviders,
          activeProvidersDelta: newProvidersInPeriod,
          urgentAlertsCount,
        },
        revenueTrend,
        statusDistribution,
        categoryBreakdown,
        growthTrend,
        recentAlerts: recentAlerts.map((alert) => ({
          id: alert.id,
          type: alert.type,
          status: alert.status,
          orderId: alert.order?.id,
          serviceName: alert.order?.serviceName,
          providerDisplayName: alert.order?.providerDisplayName ?? undefined,
          detectedAt: alert.detectedAt.toISOString(),
        })),
      },
    };
    void this.cache
      ?.set(cacheKey, payload, ANALYTICS_CACHE_TTL_SECONDS)
      .catch(() => undefined);
    return payload;
  }
}
