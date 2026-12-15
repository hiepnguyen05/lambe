import { Injectable } from '@nestjs/common';
import { ServiceCategoryStatus, ServiceStatus } from '@prisma/client';
import { normalizeName } from '../../../common/utils/text-normalizer';
import { PrismaService } from '../../../infrastructure/persistence/postgres/prisma.service';

@Injectable()
export class AiRecommendationsService {
  constructor(private readonly prisma: PrismaService) {}

  async services(terms: string[], message: string) {
    const queries = [...terms, message]
      .map(normalizeName)
      .filter((value) => value.length >= 3);
    const tokens = [
      ...new Set(queries.flatMap((value) => value.split(/[^a-z0-9]+/))),
    ]
      .filter((value) => value.length >= 3)
      .slice(0, 12);
    if (!tokens.length) return [];
    const candidates = await this.prisma.service.findMany({
      where: {
        status: ServiceStatus.ACTIVE,
        category: { status: ServiceCategoryStatus.ACTIVE },
        OR: tokens.map((token) => ({ normalizedName: { contains: token } })),
      },
      select: {
        id: true,
        name: true,
        slug: true,
        normalizedName: true,
        minPriceAmount: true,
        maxPriceAmount: true,
        currencyCode: true,
      },
      take: 100,
    });
    return candidates
      .map((item) => ({
        item,
        score: queries.reduce((score, query) => {
          const overlap = item.normalizedName
            .split(/[^a-z0-9]+/)
            .filter(
              (word) =>
                word.length >= 3 && query.split(/[^a-z0-9]+/).includes(word),
            ).length;
          return (
            score + overlap + (query.includes(item.normalizedName) ? 3 : 0)
          );
        }, 0),
      }))
      .filter(({ score }) => score > 0)
      .sort((a, b) => b.score - a.score)
      .slice(0, 3)
      .map(({ item: { normalizedName, ...service } }) => {
        void normalizedName;
        return service;
      });
  }
}
