import { ServiceOrderStatus } from '@prisma/client';
import { discoveryPublicProviderStatsCacheKey } from '../../../../common/cache/discovery-cache.keys';
import { serviceReviewSummaryCacheKey } from '../../../../common/cache/marketplace-cache.constants';
import { OrderReviewService } from './order-review.service';

describe('OrderReviewService review summary invalidation', () => {
  function setup() {
    const events: string[] = [];
    const transaction = {
      $queryRaw: jest.fn().mockResolvedValue([]),
      serviceOrder: {
        findFirst: jest.fn().mockResolvedValue({
          status: ServiceOrderStatus.COMPLETED,
          providerId: 'provider-1',
          providerService: { serviceId: 'service-1' },
          review: null,
        }),
      },
      orderReview: {
        create: jest.fn().mockResolvedValue({
          id: 'review-1',
          rating: 5,
          memberId: null,
        }),
      },
    };
    const prisma = {
      $transaction: jest.fn(
        async (operation: (tx: typeof transaction) => Promise<unknown>) => {
          const result = await operation(transaction);
          events.push('commit');
          return result;
        },
      ),
    };
    const audit = { record: jest.fn().mockResolvedValue(undefined) };
    const cache = {
      deleteMany: jest.fn(() => {
        events.push('invalidate');
        return Promise.resolve(true);
      }),
    };
    const service = new OrderReviewService(
      prisma as never,
      audit as never,
      cache as never,
    );
    return { service, audit, cache, events };
  }

  it('removes only the affected service and provider keys after the transaction commits', async () => {
    const { service, cache, events } = setup();
    await expect(
      service.create('customer-1', 'order-1', { rating: 5 }, {}),
    ).resolves.toMatchObject({ success: true, data: { id: 'review-1' } });
    expect(cache.deleteMany).toHaveBeenCalledTimes(1);
    expect(cache.deleteMany).toHaveBeenCalledWith([
      serviceReviewSummaryCacheKey('service-1'),
      discoveryPublicProviderStatsCacheKey('provider-1'),
    ]);
    expect(events).toEqual(['commit', 'invalidate']);
  });

  it('does not invalidate after a failed transaction', async () => {
    const { service, audit, cache } = setup();
    audit.record.mockRejectedValueOnce(new Error('audit failed'));
    await expect(
      service.create('customer-1', 'order-1', { rating: 5 }, {}),
    ).rejects.toThrow('audit failed');
    expect(cache.deleteMany).not.toHaveBeenCalled();
  });

  it('returns the committed review even when Redis is unavailable', async () => {
    const { service, cache } = setup();
    cache.deleteMany.mockRejectedValueOnce(new Error('Redis unavailable'));
    await expect(
      service.create('customer-1', 'order-1', { rating: 5 }, {}),
    ).resolves.toMatchObject({ success: true, data: { id: 'review-1' } });
  });
});
