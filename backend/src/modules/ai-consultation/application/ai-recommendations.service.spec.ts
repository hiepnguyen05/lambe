import { Prisma, ServiceCategoryStatus, ServiceStatus } from '@prisma/client';
import { AiRecommendationsService } from './ai-recommendations.service';

describe('AiRecommendationsService', () => {
  const prisma = {
    service: { findMany: jest.fn() },
  };
  const service = new AiRecommendationsService(prisma as never);

  beforeEach(() => jest.resetAllMocks());

  it('resolves only active catalog services by normalized name', async () => {
    prisma.service.findMany.mockResolvedValue([
      {
        id: 'hair',
        name: 'Cắt tóc nam',
        normalizedName: 'cat toc nam',
        minPriceAmount: 100000,
        maxPriceAmount: 200000,
        currencyCode: 'VND',
      },
    ]);
    const result = await service.services(['Cắt tóc nam'], 'Tư vấn đi date');
    expect(result).toEqual([
      {
        id: 'hair',
        name: 'Cắt tóc nam',
        minPriceAmount: 100000,
        maxPriceAmount: 200000,
        currencyCode: 'VND',
      },
    ]);
    const calls = prisma.service.findMany.mock.calls as unknown as [
      Prisma.ServiceFindManyArgs,
    ][];
    const query = calls[0][0];
    expect(query.where?.status).toBe(ServiceStatus.ACTIVE);
    expect(query.where?.category).toEqual({
      status: ServiceCategoryStatus.ACTIVE,
    });
    expect(query.where?.OR).toContainEqual({
      normalizedName: { contains: 'cat' },
    });
    expect(query.take).toBe(100);
  });
});
