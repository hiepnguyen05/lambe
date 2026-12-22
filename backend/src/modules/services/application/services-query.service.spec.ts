import { NotFoundException } from '@nestjs/common';
import { ServicesQueryService } from './services-query.service';
import { ServiceCacheService } from './service-cache.service';
import { serviceReviewSummaryCacheKey } from '../../../common/cache/marketplace-cache.constants';
import {
  ServiceCategoryStatus,
  ServiceStatus,
  ServiceTargetAudience,
} from '@prisma/client';
import {
  ADMIN_SERVICE,
  PUBLIC_SERVICE,
  createServicesTestContext,
} from '../testing/services-test.factory';

describe('ServicesQueryService', () => {
  beforeEach(() => jest.clearAllMocks());

  it('returns a filtered paginated admin list', async () => {
    const { queryService, service } = createServicesTestContext();
    await expect(
      queryService.findAllForAdmin({
        categoryId: ADMIN_SERVICE.categoryId,
        status: ServiceStatus.ACTIVE,
        search: ' tóc ',
        page: 2,
        limit: 10,
      }),
    ).resolves.toMatchObject({
      success: true,
      meta: { page: 2, limit: 10, total: 1, totalPages: 1 },
    });
    expect(service.findMany).toHaveBeenCalledWith(
      expect.objectContaining({ skip: 10, take: 10 }),
    );
  });

  it('uses pagination defaults and returns admin detail', async () => {
    const { queryService } = createServicesTestContext();
    await expect(queryService.findAllForAdmin({})).resolves.toMatchObject({
      meta: { page: 1, limit: 20 },
    });
    await expect(
      queryService.findOneForAdmin(ADMIN_SERVICE.id),
    ).resolves.toEqual({ success: true, data: expect.any(Object) as object });
  });

  it('rejects missing admin detail', async () => {
    const { queryService, service } = createServicesTestContext();
    service.findUnique.mockResolvedValue(null);
    await expect(
      queryService.findOneForAdmin('missing'),
    ).rejects.toBeInstanceOf(NotFoundException);
  });

  it('returns and caches only active services under active categories', async () => {
    const { queryService, service, cache } = createServicesTestContext();
    service.findMany.mockResolvedValue([PUBLIC_SERVICE]);
    await expect(queryService.findActive({})).resolves.toEqual({
      success: true,
      data: [PUBLIC_SERVICE],
    });
    expect(service.findMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: {
          status: ServiceStatus.ACTIVE,
          category: { status: ServiceCategoryStatus.ACTIVE },
        },
      }),
    );
    expect(cache.set).toHaveBeenCalledWith('services:active:v2', [
      PUBLIC_SERVICE,
    ]);
  });

  it('filters the cached public list by category slug', async () => {
    const { queryService, service, cache } = createServicesTestContext();
    cache.get.mockResolvedValue([
      PUBLIC_SERVICE,
      { ...PUBLIC_SERVICE, id: 'other', category: { slug: 'nail' } },
    ]);
    await expect(
      queryService.findActive({ categorySlug: 'toc' }),
    ).resolves.toEqual({ success: true, data: [PUBLIC_SERVICE] });
    expect(service.findMany).not.toHaveBeenCalled();
  });

  it('filters public services by audience, search and affordable minimum', async () => {
    const { queryService, cache } = createServicesTestContext();
    const universal = {
      ...PUBLIC_SERVICE,
      id: 'universal',
      targetAudience: ServiceTargetAudience.ALL,
    };
    const womenOnly = {
      ...PUBLIC_SERVICE,
      id: 'women-only',
      targetAudience: ServiceTargetAudience.WOMEN,
    };
    const expensive = {
      ...PUBLIC_SERVICE,
      id: 'expensive',
      minPriceAmount: 500000,
    };
    cache.get.mockResolvedValue([
      PUBLIC_SERVICE,
      universal,
      womenOnly,
      expensive,
    ]);

    await expect(
      queryService.findActive({
        targetAudience: ServiceTargetAudience.MEN,
        search: 'cắt tóc',
        maxPriceAmount: 300000,
      }),
    ).resolves.toEqual({
      success: true,
      data: [PUBLIC_SERVICE, universal],
    });
  });

  it('returns an active service by slug and hides missing ones', async () => {
    const { queryService, service } = createServicesTestContext();
    service.findFirst.mockResolvedValue(PUBLIC_SERVICE);
    await expect(queryService.findActiveBySlug('cat-toc-nam')).resolves.toEqual(
      { success: true, data: PUBLIC_SERVICE },
    );

    service.findFirst.mockResolvedValue(null);
    await expect(
      queryService.findActiveBySlug('hidden-service'),
    ).rejects.toBeInstanceOf(NotFoundException);
  });

  it('enriches active service list and detail with real order reviews when available', async () => {
    const prisma = {
      service: {
        findMany: jest.fn().mockResolvedValue([PUBLIC_SERVICE]),
        findFirst: jest.fn().mockResolvedValue(PUBLIC_SERVICE),
      },
      $queryRaw: jest.fn().mockResolvedValue([
        {
          serviceId: PUBLIC_SERVICE.id,
          count: 4,
          averageRating: 4.75,
        },
      ]),
      orderReview: {
        aggregate: jest.fn().mockResolvedValue({
          _count: { id: 4 },
          _avg: { rating: 4.75 },
        }),
        findMany: jest.fn().mockResolvedValue([
          {
            id: 'rev-1',
            rating: 5,
            comment: 'Rất hài lòng',
            createdAt: new Date('2026-11-20T10:00:00.000Z'),
            memberId: null,
            memberDisplayName: null,
            memberAvatarUrl: null,
            customer: { fullName: 'Thu Hà', avatarUrl: null },
          },
        ]),
      },
    };
    const cache = {
      getActive: jest.fn().mockResolvedValue(null),
      setActive: jest.fn().mockResolvedValue(undefined),
      getReviewSummaries: jest.fn().mockResolvedValue(new Map()),
      setReviewSummaries: jest.fn().mockResolvedValue(undefined),
    };
    const richService = new ServicesQueryService(
      prisma as never,
      cache as never,
    );

    const listRes = await richService.findActive({});
    expect(listRes.data[0]).toMatchObject({
      id: PUBLIC_SERVICE.id,
      reviewSummary: { count: 4, averageRating: 4.75 },
    });

    const detailRes = await richService.findActiveBySlug('cat-toc-nam');
    expect(detailRes.data).toMatchObject({
      id: PUBLIC_SERVICE.id,
      reviewSummary: { count: 4, averageRating: 4.75 },
      reviews: [
        expect.objectContaining({
          id: 'rev-1',
          rating: 5,
          comment: 'Rất hài lòng',
          customerName: 'Thu Hà',
        }),
      ],
    });

    const reviewsPage = await richService.findReviewsBySlug('cat-toc-nam');
    expect(reviewsPage.data).toMatchObject({
      count: 4,
      averageRating: 4.75,
      nextCursor: null,
      reviews: [
        expect.objectContaining({
          id: 'rev-1',
          rating: 5,
          comment: 'Rất hài lòng',
          customerName: 'Thu Hà',
        }),
      ],
    });
  });

  describe('cached public review summaries', () => {
    const reviewed = PUBLIC_SERVICE;
    const unrated = {
      ...PUBLIC_SERVICE,
      id: 'unrated',
      category: { slug: 'nail' },
    };
    const summary = { count: 4, averageRating: 4.75 };
    const empty = { count: 0, averageRating: null };
    const key = serviceReviewSummaryCacheKey;

    function setup() {
      const values = new Map<string, unknown>();
      const cache = {
        get: jest.fn().mockResolvedValue([reviewed, unrated]),
        getMany: jest.fn((keys: string[]) =>
          Promise.resolve(keys.map((id) => values.get(id) ?? null)),
        ),
        setMany: jest.fn((entries: { key: string; value: unknown }[]) => {
          for (const entry of entries) values.set(entry.key, entry.value);
          return Promise.resolve();
        }),
      };
      const query = jest
        .fn()
        .mockResolvedValue([{ serviceId: reviewed.id, ...summary }]);
      const findFirst = jest.fn().mockResolvedValue(reviewed);
      const findManyReviews = jest.fn().mockResolvedValue([]);
      const service = new ServicesQueryService(
        {
          $queryRaw: query,
          service: { findFirst },
          orderReview: { findMany: findManyReviews },
        } as never,
        new ServiceCacheService(cache as never),
      );
      return { values, cache, query, service, findFirst, findManyReviews };
    }

    it('queries cold entries once and reuses both results across filters', async () => {
      const { service, cache, query } = setup();
      const result = await service.findActive({});
      expect(result.data).toMatchObject([
        { id: reviewed.id, reviewSummary: summary },
        { id: unrated.id, reviewSummary: empty },
      ]);
      expect(query).toHaveBeenCalledTimes(1);
      expect(cache.setMany).toHaveBeenCalledWith([
        { key: key(reviewed.id), value: summary, ttlSeconds: 90 },
        { key: key(unrated.id), value: empty, ttlSeconds: 90 },
      ]);

      await expect(service.findActive({})).resolves.toEqual(result);
      await expect(
        service.findActive({ categorySlug: 'nail' }),
      ).resolves.toMatchObject({
        data: [{ id: unrated.id, reviewSummary: empty }],
      });
      expect(query).toHaveBeenCalledTimes(1);
    });

    it('shares the list summary with detail and reviews while checking visibility live', async () => {
      const { service, query, findFirst, findManyReviews } = setup();
      await service.findActive({});
      await expect(
        service.findActiveBySlug('cat-toc-nam'),
      ).resolves.toMatchObject({
        data: { reviewSummary: summary, reviews: [] },
      });
      await expect(
        service.findReviewsBySlug('cat-toc-nam'),
      ).resolves.toMatchObject({
        data: { ...summary, reviews: [] },
      });
      expect(query).toHaveBeenCalledTimes(1);
      expect(findManyReviews).toHaveBeenCalledTimes(2);
      expect(findFirst).toHaveBeenCalledWith(
        expect.objectContaining({
          where: {
            slug: 'cat-toc-nam',
            status: ServiceStatus.ACTIVE,
            category: { status: ServiceCategoryStatus.ACTIVE },
          },
        }),
      );
      findFirst.mockResolvedValueOnce(null);
      await expect(
        service.findActiveBySlug('cat-toc-nam'),
      ).rejects.toBeInstanceOf(NotFoundException);
      expect(findManyReviews).toHaveBeenCalledTimes(2);
    });

    it('queries only missing or invalid entries in a partial hit', async () => {
      const { values, query, service } = setup();
      values.set(key(reviewed.id), summary);
      values.set(key(unrated.id), { count: 0, averageRating: 5 });
      query.mockResolvedValueOnce([]);

      await expect(service.findActive({})).resolves.toMatchObject({
        data: [
          { id: reviewed.id, reviewSummary: summary },
          { id: unrated.id, reviewSummary: empty },
        ],
      });
      expect(query).toHaveBeenCalledTimes(1);
      expect(query).toHaveBeenCalledWith(
        expect.objectContaining({ values: [unrated.id] }),
      );
      expect(values.get(key(unrated.id))).toEqual(empty);
    });

    it('reads PostgreSQL if Redis fails and skips both stores for an empty filter', async () => {
      const { cache, query, service } = setup();
      cache.getMany.mockRejectedValueOnce(new Error('Redis unavailable'));
      cache.setMany.mockRejectedValue(new Error('Redis unavailable'));
      await expect(service.findActive({})).resolves.toMatchObject({
        data: [{ reviewSummary: summary }, { reviewSummary: empty }],
      });
      expect(query).toHaveBeenCalledTimes(1);
      await expect(
        service.findActive({ categorySlug: 'missing' }),
      ).resolves.toEqual({
        success: true,
        data: [],
      });
      expect(query).toHaveBeenCalledTimes(1);
      expect(cache.getMany).toHaveBeenCalledTimes(1);
    });
  });
});
