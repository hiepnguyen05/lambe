import type { Prisma } from '@prisma/client';
import { OrderQueryService } from './order-query.service';

describe('incoming provider orders', () => {
  const findMany = jest.fn<
    Promise<{ id: string }[]>,
    [Prisma.ServiceOrderFindManyArgs]
  >();
  const service = new OrderQueryService({
    serviceOrder: { findMany },
  } as never);

  it('reads one live order owned by the worker and limits the projection', async () => {
    findMany.mockResolvedValue([]);
    const page = await service.findIncomingOrders('worker', {
      orderId: 'order',
    });
    const query = findMany.mock.lastCall![0];
    expect(query.where).toEqual({
      id: 'order',
      provider: { userId: 'worker' },
      status: 'PENDING_PROVIDER',
      providerResponseDeadlineAt: { gt: expect.any(Date) as unknown },
    });
    expect(query.take).toBe(1);
    expect(query.select?.customer).toEqual({ select: { fullName: true } });
    expect(query.select).toMatchObject({
      scheduledAt: true,
      expectedStartAt: true,
      expectedEndAt: true,
      addressWardName: true,
      addressDistrictName: true,
      addressProvinceName: true,
      travelDistanceKm: true,
    });
    for (const field of [
      'addressLine',
      'addressStreetLine',
      'addressLatitude',
      'addressLongitude',
      'customerNote',
      'contactPhone',
      'statusHistory',
      'walletHold',
    ]) {
      expect(query.select).not.toHaveProperty(field);
    }
    expect(page).toEqual({
      success: true,
      data: [],
      meta: { nextCursor: null },
    });
  });

  it('continues after the last returned id when checking for missed orders', async () => {
    findMany.mockResolvedValue(
      Array.from({ length: 11 }, (_, i) => ({ id: String(i) })),
    );
    const page = await service.findIncomingOrders('worker', {
      cursor: 'previous',
    });
    expect(findMany.mock.lastCall![0].where?.id).toEqual({ gt: 'previous' });
    expect(page.data).toHaveLength(10);
    expect(page.meta.nextCursor).toBe('9');
  });
});
