import { Inject, Injectable } from '@nestjs/common';
import {
  CACHE_STORE,
  type CacheStore,
} from '../../../infrastructure/cache/cache-store';
import {
  MARKETPLACE_CACHE_KEYS,
  serviceReviewSummaryCacheKey,
} from '../../../common/cache/marketplace-cache.constants';

const REVIEW_SUMMARY_TTL_SECONDS = 90;

export interface ServiceReviewSummary {
  count: number;
  averageRating: number | null;
}

function isReviewSummary(value: unknown): value is ServiceReviewSummary {
  if (typeof value !== 'object' || value === null) return false;
  const { count, averageRating } = value as Partial<ServiceReviewSummary>;
  return (
    typeof count === 'number' &&
    Number.isSafeInteger(count) &&
    (count === 0
      ? averageRating === null
      : count > 0 &&
        typeof averageRating === 'number' &&
        averageRating >= 1 &&
        averageRating <= 5)
  );
}

@Injectable()
export class ServiceCacheService {
  constructor(@Inject(CACHE_STORE) private readonly cache: CacheStore) {}

  getActive<T>(): Promise<T | null> {
    return this.cache.get<T>(MARKETPLACE_CACHE_KEYS.activeServices);
  }

  setActive<T>(services: T): Promise<void> {
    return this.cache.set(MARKETPLACE_CACHE_KEYS.activeServices, services);
  }

  invalidateActive(): Promise<void> {
    return this.cache.delete(MARKETPLACE_CACHE_KEYS.activeServices);
  }

  async getReviewSummaries(
    serviceIds: readonly string[],
  ): Promise<Map<string, ServiceReviewSummary>> {
    if (!serviceIds.length) return new Map();
    const values = await this.cache
      .getMany<unknown>(serviceIds.map(serviceReviewSummaryCacheKey))
      .catch(() => []);
    const summaries = new Map<string, ServiceReviewSummary>();
    serviceIds.forEach((id, index) => {
      const value = values[index];
      if (isReviewSummary(value)) summaries.set(id, value);
    });
    return summaries;
  }

  async setReviewSummaries(
    summaries: ReadonlyMap<string, ServiceReviewSummary>,
  ): Promise<void> {
    if (!summaries.size) return;
    const entries = Array.from(summaries, ([id, summary]) => ({
      key: serviceReviewSummaryCacheKey(id),
      value: summary,
      ttlSeconds: REVIEW_SUMMARY_TTL_SECONDS,
    }));
    if (this.cache.setMany) {
      await this.cache.setMany(entries).catch(() => undefined);
    } else {
      await Promise.allSettled(
        entries.map((entry) =>
          this.cache.set(entry.key, entry.value, entry.ttlSeconds),
        ),
      );
    }
  }
}
