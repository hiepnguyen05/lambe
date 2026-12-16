import {
  Injectable,
  Logger,
  OnModuleDestroy,
  OnModuleInit,
  Optional,
  ServiceUnavailableException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { performance } from 'node:perf_hooks';
import { createClient, TimeoutError, type RedisClientType } from 'redis';
import { MARKETPLACE_CACHE_KEYS } from '../../common/cache/marketplace-cache.constants';
import {
  ObservabilityMetrics,
  type CacheDomain,
  type RedisCommandGroup,
} from '../observability/observability-metrics.service';
import type { CacheSetEntry, CacheStatus, CacheStore } from './cache-store';
import type {
  ProviderLocationPoint,
  ProviderLocationStore,
  ProviderPosition,
} from '../location/provider-location.store';

import {
  cleanupStaleProviders,
  findNearbyProviders,
  getProviderPosition,
  isProviderOnline,
  removeProviderPosition,
  upsertProviderPosition,
} from './redis-location.ops';
import {
  runRedisRateLimit,
  type RateLimitRecord,
} from './redis-rate-limit.ops';

export type { RateLimitRecord };

@Injectable()
export class RedisCacheService
  implements CacheStore, ProviderLocationStore, OnModuleInit, OnModuleDestroy
{
  private readonly logger = new Logger(RedisCacheService.name);
  private client?: RedisClientType;
  private trackingSubscriber?: RedisClientType;
  private trackingSubscriberConnect?: Promise<void>;
  private shuttingDown = false;
  private commandGeneration = 0;
  private subscriberGeneration = 0;
  private readonly trackingListeners = new Map<
    string,
    { callbacks: Set<() => void>; ready: Promise<void> }
  >();
  private readonly trackingUnsubscribes = new Map<string, Promise<void>>();
  private readonly enabled: boolean;
  private readonly defaultTtlSeconds: number;
  private readonly providerLocationTtlSeconds: number;
  private readonly commandTimeoutMs: number;
  private readonly lastFailureLogAt = new Map<string, number>();
  private lastProviderCleanupAt = 0;

  constructor(
    private readonly configService: ConfigService,
    @Optional() private readonly metrics?: ObservabilityMetrics,
  ) {
    this.enabled = this.configService.get<boolean>('cache.enabled', false);
    this.defaultTtlSeconds = this.configService.get<number>(
      'cache.defaultTtlSeconds',
      300,
    );
    this.providerLocationTtlSeconds = this.configService.get<number>(
      'cache.providerLocationTtlSeconds',
      120,
    );
    this.commandTimeoutMs = this.configService.get<number>(
      'cache.commandTimeoutMs',
      1000,
    );
  }

  async onModuleInit(): Promise<void> {
    if (!this.enabled) {
      this.logger.log(
        'Redis cache is disabled; PostgreSQL will be used directly.',
      );
      return;
    }

    this.client = createClient({
      url: this.configService.getOrThrow<string>('cache.url'),
      disableOfflineQueue: true,
      commandsQueueMaxLength: 1000,
      socket: {
        connectTimeout: this.configService.get<number>(
          'cache.connectTimeoutMs',
          5000,
        ),
        reconnectStrategy: (retries) =>
          Math.min(3000, 100 * 2 ** Math.min(retries, 5)),
      },
    });
    this.client.on('error', () => {
      if (!this.shuttingDown) {
        this.metrics?.recordRedisConnection('commands', 'errors');
        this.logOperationFailure('connection');
      }
    });
    this.client.on('reconnecting', () => {
      if (!this.shuttingDown)
        this.metrics?.recordRedisConnection('commands', 'reconnects');
    });
    this.client.on('ready', () =>
      this.logger.log('Redis cache connected successfully.'),
    );

    try {
      await this.waitForConnection(this.client.connect(), 'commands');
    } catch {
      this.logger.warn(
        'Redis startup deadline reached; continuing while reconnect runs in background.',
      );
    }
  }

  onModuleDestroy(): Promise<void> {
    this.shuttingDown = true;
    for (const client of [this.trackingSubscriber, this.client]) {
      if (!client?.isOpen) continue;
      // close() waits for replies forever when a peer keeps the socket open.
      client.destroy();
    }
    this.trackingListeners.clear();
    return Promise.resolve();
  }

  async get<T>(key: string): Promise<T | null> {
    const client = this.client;
    if (!client?.isReady) {
      if (this.enabled) this.recordCacheLookup(key, 'errors');
      return null;
    }

    try {
      const value = await this.observeCommand('read', () =>
        client.withCommandOptions({ timeout: this.commandTimeoutMs }).get(key),
      );
      if (value === null) {
        this.recordCacheLookup(key, 'misses');
        return null;
      }
      try {
        const parsed = JSON.parse(value) as T;
        this.recordCacheLookup(key, parsed === null ? 'misses' : 'hits');
        return parsed;
      } catch {
        this.recordCacheLookup(key, 'misses');
        return null;
      }
    } catch {
      this.recordCacheLookup(key, 'errors');
      this.logOperationFailure('read');
      return null;
    }
  }

  async getMany<T>(keys: string[]): Promise<(T | null)[]> {
    if (!keys.length) return [];
    const client = this.client;
    if (!client?.isReady) {
      if (this.enabled)
        for (const key of keys) this.recordCacheLookup(key, 'errors');
      return keys.map(() => null);
    }
    try {
      const values = await this.observeCommand('batchRead', () =>
        client
          .withCommandOptions({ timeout: this.commandTimeoutMs })
          .mGet(keys),
      );
      return values.map((value, index) => {
        if (value === null) {
          this.recordCacheLookup(keys[index], 'misses');
          return null;
        }
        try {
          const parsed = JSON.parse(value) as T;
          this.recordCacheLookup(
            keys[index],
            parsed === null ? 'misses' : 'hits',
          );
          return parsed;
        } catch {
          this.recordCacheLookup(keys[index], 'misses');
          return null;
        }
      });
    } catch {
      for (const key of keys) this.recordCacheLookup(key, 'errors');
      this.logOperationFailure('batch_read');
      return keys.map(() => null);
    }
  }

  private recordCacheLookup(
    key: string,
    outcome: 'hits' | 'misses' | 'errors',
  ) {
    const domain: CacheDomain = key.startsWith('lambe:discovery:v1:')
      ? 'discovery'
      : key === MARKETPLACE_CACHE_KEYS.activeCategories
        ? 'categories'
        : key === MARKETPLACE_CACHE_KEYS.activeServices
          ? 'services'
          : 'other';
    this.metrics?.recordCacheLookup(domain, outcome);
  }

  async deleteMany(keys: string[]): Promise<boolean> {
    const client = this.client;
    if (!client?.isReady) return false;
    if (!keys.length) return true;
    try {
      await this.observeCommand('write', () => client.del(keys));
      return true;
    } catch {
      this.logOperationFailure('batch_delete');
      return false;
    }
  }

  async getTracking<T>(orderId: string): Promise<T | null> {
    const client = this.requireRealtimeClient();
    const value = await this.observeCommand('tracking', () =>
      client.hGet(`lambe:orders:tracking:${orderId}`, 'payload'),
    );
    return value ? (JSON.parse(value) as T) : null;
  }

  async saveTrackingIfNewer(
    orderId: string,
    snapshot: { capturedAtMs: number },
  ): Promise<boolean> {
    const client = this.requireRealtimeClient();
    const result = await this.observeCommand('tracking', () =>
      client.eval(
        `
      local previous = redis.call('HGET', KEYS[1], 'capturedAtMs')
      if previous and tonumber(previous) >= tonumber(ARGV[1]) then return 0 end
      redis.call('HSET', KEYS[1], 'capturedAtMs', ARGV[1], 'payload', ARGV[2])
      redis.call('EXPIRE', KEYS[1], 120)
      return 1
      `,
        {
          keys: [`lambe:orders:tracking:${orderId}`],
          arguments: [String(snapshot.capturedAtMs), JSON.stringify(snapshot)],
        },
      ),
    );
    if (result !== 1) return false;
    try {
      await this.observeCommand('publish', () =>
        client.publish(`lambe:orders:tracking:events:${orderId}`, 'updated'),
      );
    } catch {
      this.logger.warn('Redis tracking notification unavailable.');
    }
    return true;
  }

  async subscribeTracking(
    orderId: string,
    listener: () => void,
  ): Promise<() => Promise<void>> {
    return this.subscribeChannel(
      `lambe:orders:tracking:events:${orderId}`,
      listener,
    );
  }

  async publishOrderNotification(userId: string): Promise<void> {
    await this.observeCommand('publish', () =>
      this.requireRealtimeClient().publish(
        `lambe:orders:notifications:${userId}`,
        'updated',
      ),
    );
  }

  async subscribeOrderNotifications(
    userId: string,
    listener: () => void,
  ): Promise<() => Promise<void>> {
    return this.subscribeChannel(
      `lambe:orders:notifications:${userId}`,
      listener,
    );
  }

  async publishChatUpdate(conversationId: string): Promise<void> {
    try {
      await this.observeCommand('publish', () =>
        this.requireRealtimeClient().publish(
          `lambe:chat:events:${conversationId}`,
          'updated',
        ),
      );
    } catch {
      this.logger.warn('Redis chat notification unavailable.');
    }
  }

  async subscribeChatUpdates(
    conversationId: string,
    listener: () => void,
  ): Promise<() => Promise<void>> {
    return this.subscribeChannel(
      `lambe:chat:events:${conversationId}`,
      listener,
    );
  }

  private async subscribeChannel(
    channel: string,
    listener: () => void,
  ): Promise<() => Promise<void>> {
    const client = this.requireRealtimeClient();
    if (!this.trackingSubscriber) {
      // Queue subscription cleanup across reconnect; business commands never queue offline.
      const subscriber = client.duplicate({
        disableOfflineQueue: false,
      });
      subscriber.on('error', () => {
        if (!this.shuttingDown) {
          this.metrics?.recordRedisConnection('subscriber', 'errors');
          this.logOperationFailure('subscription');
        }
      });
      // Catch up active streams after Redis has restored its subscriptions.
      subscriber.on('ready', () => {
        for (const entry of this.trackingListeners.values()) {
          for (const callback of entry.callbacks) {
            this.invokeListener(callback);
          }
        }
      });
      subscriber.on('reconnecting', () => {
        if (!this.shuttingDown)
          this.metrics?.recordRedisConnection('subscriber', 'reconnects');
      });
      const connectPromise = subscriber.connect().then(() => undefined);
      // Prevent unhandled rejection if waitForConnection times out before connect() rejects.
      connectPromise.catch(() => undefined);
      this.trackingSubscriber = subscriber;
      this.trackingSubscriberConnect = connectPromise;
    }
    const subscriber = this.trackingSubscriber;
    const connectPromise = this.trackingSubscriberConnect!;
    try {
      await this.waitForConnection(connectPromise, 'subscriber');
    } catch (error: unknown) {
      if (this.trackingSubscriberConnect === connectPromise) {
        this.trackingSubscriber = undefined;
        this.trackingSubscriberConnect = undefined;
        if (typeof subscriber.destroy === 'function') subscriber.destroy();
      }
      throw error;
    }
    await this.trackingUnsubscribes.get(channel);
    let entry = this.trackingListeners.get(channel);
    if (!entry) {
      const callbacks = new Set<() => void>();
      const ready = this.observeSubscriberCommand(() =>
        subscriber
          .subscribe(channel, () => {
            for (const callback of this.trackingListeners.get(channel)
              ?.callbacks ?? []) {
              this.invokeListener(callback);
            }
          })
          .then(() => undefined),
      );
      entry = { callbacks, ready };
      this.trackingListeners.set(channel, entry);
    }
    entry.callbacks.add(listener);
    try {
      await entry.ready;
    } catch (error: unknown) {
      entry.callbacks.delete(listener);
      if (
        this.trackingListeners.get(channel) === entry &&
        !entry.callbacks.size
      ) {
        this.trackingListeners.delete(channel);
      }
      throw error;
    }
    return async () => {
      entry.callbacks.delete(listener);
      if (
        this.trackingListeners.get(channel) === entry &&
        !entry.callbacks.size
      ) {
        this.trackingListeners.delete(channel);
        if (subscriber.isOpen) {
          const pending = this.observeSubscriberCommand(() =>
            subscriber.unsubscribe(channel),
          );
          this.trackingUnsubscribes.set(channel, pending);
          try {
            await pending;
          } finally {
            if (this.trackingUnsubscribes.get(channel) === pending) {
              this.trackingUnsubscribes.delete(channel);
            }
          }
        }
      }
    };
  }

  async set<T>(key: string, value: T, ttlSeconds?: number): Promise<void> {
    const client = this.client;
    if (!client?.isReady) return;

    try {
      await this.observeCommand('write', () =>
        client.set(key, JSON.stringify(value), {
          expiration: {
            type: 'EX',
            value: ttlSeconds ?? this.defaultTtlSeconds,
          },
        }),
      );
    } catch {
      this.logOperationFailure('write');
    }
  }

  async setMany(entries: ReadonlyArray<CacheSetEntry>): Promise<void> {
    if (!entries.length) return;
    const client = this.client;
    if (!client?.isReady) return;

    try {
      await this.observeCommand('write', async () => {
        const multi = client.multi();
        for (const entry of entries) {
          multi.set(entry.key, JSON.stringify(entry.value), {
            expiration: {
              type: 'EX',
              value: entry.ttlSeconds ?? this.defaultTtlSeconds,
            },
          });
        }
        await multi.exec();
      });
    } catch {
      this.logOperationFailure('batch_write');
    }
  }

  async acquireSseSlot(
    key: string,
    maxSlots: number,
    ttlSeconds: number,
  ): Promise<boolean | null> {
    const client = this.client;
    if (!client?.isReady) return null;

    try {
      const acquired = await this.observeCommand('write', () =>
        client.eval(
          `
          local current = tonumber(redis.call('GET', KEYS[1]) or '0')
          if current >= tonumber(ARGV[1]) then return 0 end
          redis.call('INCR', KEYS[1])
          redis.call('EXPIRE', KEYS[1], tonumber(ARGV[2]))
          return 1
          `,
          {
            keys: [key],
            arguments: [String(maxSlots), String(ttlSeconds)],
          },
        ),
      );
      return acquired === 1;
    } catch {
      this.logOperationFailure('sse_slot_acquire');
      return null;
    }
  }

  async releaseSseSlot(key: string): Promise<void> {
    const client = this.client;
    if (!client?.isReady) return;

    try {
      await this.observeCommand('write', () =>
        client.eval(
          `
          local current = tonumber(redis.call('GET', KEYS[1]) or '0')
          if current <= 1 then
            redis.call('DEL', KEYS[1])
            return 0
          end
          return redis.call('DECR', KEYS[1])
          `,
          {
            keys: [key],
            arguments: [],
          },
        ),
      );
    } catch {
      this.logOperationFailure('sse_slot_release');
    }
  }

  async delete(key: string): Promise<void> {
    const client = this.client;
    if (!client?.isReady) return;

    try {
      await this.observeCommand('write', () => client.del(key));
    } catch {
      this.logOperationFailure('delete');
    }
  }

  getStatus(): CacheStatus {
    if (!this.enabled) return 'disabled';
    return this.client?.isReady ? 'up' : 'down';
  }

  async upsert(position: ProviderPosition): Promise<boolean> {
    const client = this.requireRealtimeClient();
    return upsertProviderPosition(
      client,
      (op, work) => this.observeCommand(op, work),
      position,
      this.providerLocationTtlSeconds,
    );
  }

  async remove(providerId: string): Promise<void> {
    const client = this.requireRealtimeClient();
    return removeProviderPosition(
      client,
      (op, work) => this.observeCommand(op, work),
      providerId,
    );
  }

  async isOnline(providerId: string): Promise<boolean> {
    const client = this.requireRealtimeClient();
    return isProviderOnline(
      client,
      (op, work) => this.observeCommand(op, work),
      providerId,
      this.providerLocationTtlSeconds,
    );
  }

  async findNearby(
    latitude: number,
    longitude: number,
    radiusKm: number,
    limit: number,
  ): Promise<ProviderLocationPoint[]> {
    const client = this.requireRealtimeClient();
    const now = Date.now();
    if (now - this.lastProviderCleanupAt >= 15_000) {
      await cleanupStaleProviders(
        client,
        (op, work) => this.observeCommand(op, work),
        now - this.providerLocationTtlSeconds * 1000,
      );
      this.lastProviderCleanupAt = now;
    }
    return findNearbyProviders(
      client,
      (op, work) => this.observeCommand(op, work),
      latitude,
      longitude,
      radiusKm,
      limit,
      this.providerLocationTtlSeconds,
    );
  }

  private requireRealtimeClient(
    message = 'Dịch vụ vị trí thời gian thực đang tạm thời không khả dụng.',
  ): RedisClientType {
    if (!this.client?.isReady) {
      throw new ServiceUnavailableException(message);
    }
    return this.client;
  }

  async getPosition(
    providerId: string,
  ): Promise<{ latitude: number; longitude: number } | null> {
    const client = this.requireRealtimeClient();
    return getProviderPosition(
      client,
      (op, work) => this.observeCommand(op, work),
      providerId,
      this.providerLocationTtlSeconds,
    );
  }

  async incrementRateLimit(
    key: string,
    ttl: number,
    limit: number,
    blockDuration: number,
    throttlerName: string,
    deadlineMs?: number,
  ): Promise<RateLimitRecord> {
    const client = this.requireRealtimeClient(
      'Dịch vụ giới hạn truy cập đang tạm thời không khả dụng.',
    );
    return runRedisRateLimit(
      client,
      (op, work, timeout) => this.observeCommand(op, work, timeout),
      {
        key,
        ttl,
        limit,
        blockDuration,
        throttlerName,
        commandTimeoutMs: this.commandTimeoutMs,
        deadlineMs,
      },
    );
  }

  private logOperationFailure(operation: string): void {
    const now = Date.now();
    if (now - (this.lastFailureLogAt.get(operation) ?? -Infinity) < 30_000)
      return;
    this.lastFailureLogAt.set(operation, now);
    this.logger.warn(`Redis cache ${operation} failed.`);
  }

  private async observeCommand<T>(
    group: RedisCommandGroup,
    work: () => Promise<T>,
    deadlineMs = this.commandTimeoutMs,
  ): Promise<T> {
    const started = performance.now();
    const client = this.client;
    const generation = this.commandGeneration;
    let timer: ReturnType<typeof setTimeout> | undefined;
    let failed = true;
    let timedOut = false;
    try {
      // node-redis's native timeout stops once the command is written to its
      // socket. Bound the reply wait too; never replay an ambiguous mutation.
      const result = await Promise.race([
        work(),
        new Promise<never>((_, reject) => {
          timer = setTimeout(() => {
            reject(new TimeoutError());
            if (client?.isOpen && generation === this.commandGeneration) {
              this.commandGeneration++;
              client.destroy();
              if (!this.shuttingDown) {
                this.metrics?.recordRedisConnection('commands', 'reconnects');
                void client
                  .connect()
                  .catch(() => this.logOperationFailure('connection'));
              }
            }
          }, deadlineMs);
        }),
      ]);
      failed = false;
      return result;
    } catch (error: unknown) {
      if (error instanceof TimeoutError) {
        timedOut = true;
        throw new ServiceUnavailableException(
          'Redis command deadline exceeded.',
        );
      }
      if (group === 'rateLimit')
        throw new ServiceUnavailableException(
          'Redis rate limiting unavailable.',
        );
      throw error;
    } finally {
      clearTimeout(timer);
      this.metrics?.recordRedisCommand(
        group,
        performance.now() - started,
        failed,
        timedOut,
      );
    }
  }

  private async waitForConnection(
    connection: Promise<unknown>,
    role: 'commands' | 'subscriber',
  ) {
    let timer: ReturnType<typeof setTimeout> | undefined;
    try {
      await Promise.race([
        connection,
        new Promise<never>((_, reject) => {
          timer = setTimeout(
            () => {
              this.metrics?.recordRedisConnection(role, 'timeouts');
              reject(new Error('Redis connection deadline'));
            },
            this.configService.get<number>('cache.connectTimeoutMs', 5000),
          );
        }),
      ]);
    } finally {
      clearTimeout(timer);
    }
  }

  private invokeListener(callback: () => void): void {
    try {
      callback();
    } catch {
      this.logOperationFailure('subscription');
    }
  }

  private async observeSubscriberCommand<T>(
    work: () => Promise<T>,
  ): Promise<T> {
    const subscriber = this.trackingSubscriber;
    const generation = this.subscriberGeneration;
    let timer: ReturnType<typeof setTimeout> | undefined;
    try {
      return await Promise.race([
        work(),
        new Promise<never>((_, reject) => {
          timer = setTimeout(() => {
            this.metrics?.recordRedisConnection('subscriber', 'timeouts');
            reject(
              new ServiceUnavailableException(
                'Redis subscriber deadline exceeded.',
              ),
            );
            if (
              subscriber?.isOpen &&
              generation === this.subscriberGeneration
            ) {
              this.subscriberGeneration++;
              subscriber.destroy();
              if (!this.shuttingDown) {
                this.metrics?.recordRedisConnection('subscriber', 'reconnects');
                this.trackingSubscriberConnect = subscriber
                  .connect()
                  .then(() => undefined)
                  .catch(() => this.logOperationFailure('subscription'));
              }
            }
          }, this.commandTimeoutMs);
        }),
      ]);
    } finally {
      clearTimeout(timer);
    }
  }
}
