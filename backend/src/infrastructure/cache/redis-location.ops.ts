import type { RedisClientType } from 'redis';
import type {
  ProviderLocationPoint,
  ProviderPosition,
} from '../location/provider-location.store';

export const PROVIDER_GEO_KEY = 'lambe:providers:online:geo';
export const PROVIDER_HEARTBEAT_KEY = 'lambe:providers:online:heartbeat';

type CommandObserver = <T>(
  operation: 'tracking',
  work: () => Promise<T>,
) => Promise<T>;

export async function upsertProviderPosition(
  client: RedisClientType,
  observe: CommandObserver,
  position: ProviderPosition,
  ttlSeconds: number,
): Promise<boolean> {
  const result = await observe('tracking', () =>
    client.eval(
      `
      local previousSequence = tonumber(redis.call('HGET', KEYS[3], 'sequence') or '-1')
      local previousCaptured = tonumber(redis.call('HGET', KEYS[3], 'capturedAtMs') or '-1')
      if previousSequence >= tonumber(ARGV[7]) or previousCaptured >= tonumber(ARGV[6]) then return 0 end
      if tonumber(ARGV[6]) < tonumber(ARGV[8]) - 60000 or tonumber(ARGV[6]) > tonumber(ARGV[8]) + 15000 then return 0 end
      redis.call('GEOADD', KEYS[1], ARGV[4], ARGV[5], ARGV[1])
      redis.call('ZADD', KEYS[2], ARGV[8], ARGV[1])
      redis.call('HSET', KEYS[3], 'sessionId', ARGV[2], 'accuracyMeters', ARGV[3], 'capturedAtMs', ARGV[6], 'sequence', ARGV[7])
      redis.call('EXPIRE', KEYS[3], ARGV[9])
      return 1
      `,
      {
        keys: [
          PROVIDER_GEO_KEY,
          PROVIDER_HEARTBEAT_KEY,
          `lambe:providers:online:state:${position.providerId}`,
        ],
        arguments: [
          position.providerId,
          position.sessionId,
          String(position.accuracyMeters),
          String(position.longitude),
          String(position.latitude),
          String(position.capturedAtMs),
          String(position.sequence),
          String(Date.now()),
          String(ttlSeconds + 120),
        ],
      },
    ),
  );
  return result === 1;
}

export async function removeProviderPosition(
  client: RedisClientType,
  observe: CommandObserver,
  providerId: string,
): Promise<void> {
  await observe('tracking', () =>
    client
      .multi()
      .zRem(PROVIDER_GEO_KEY, providerId)
      .zRem(PROVIDER_HEARTBEAT_KEY, providerId)
      .del(`lambe:providers:online:state:${providerId}`)
      .exec(),
  );
}

export async function isProviderOnline(
  client: RedisClientType,
  observe: CommandObserver,
  providerId: string,
  ttlSeconds: number,
): Promise<boolean> {
  const lastHeartbeat = await observe('tracking', () =>
    client.zScore(PROVIDER_HEARTBEAT_KEY, providerId),
  );
  return (
    lastHeartbeat !== null && lastHeartbeat >= Date.now() - ttlSeconds * 1000
  );
}

export async function cleanupStaleProviders(
  client: RedisClientType,
  observe: CommandObserver,
  cutoffMs: number,
): Promise<void> {
  // Atomic cleanup avoids deleting a location refreshed concurrently by a heartbeat.
  await observe('tracking', () =>
    client.eval(
      `
      local ids = redis.call('ZRANGEBYSCORE', KEYS[2], '-inf', ARGV[1], 'LIMIT', 0, 1000)
      for _, id in ipairs(ids) do
        redis.call('ZREM', KEYS[1], id)
        redis.call('ZREM', KEYS[2], id)
        redis.call('DEL', 'lambe:providers:online:state:' .. id)
      end
      return #ids
    `,
      {
        keys: [PROVIDER_GEO_KEY, PROVIDER_HEARTBEAT_KEY],
        arguments: [String(cutoffMs)],
      },
    ),
  );
}

export async function findNearbyProviders(
  client: RedisClientType,
  observe: CommandObserver,
  latitude: number,
  longitude: number,
  radiusKm: number,
  limit: number,
  ttlSeconds: number,
): Promise<ProviderLocationPoint[]> {
  const candidates = await observe('tracking', () =>
    client.geoSearchWith(
      PROVIDER_GEO_KEY,
      { latitude, longitude },
      { radius: radiusKm, unit: 'km' },
      ['WITHDIST'],
      { SORT: 'ASC', COUNT: Math.min(limit * 3, 300) },
    ),
  );
  if (!candidates.length) return [];

  const providerIds = candidates.map((candidate) => String(candidate.member));
  const heartbeats = await observe('tracking', () =>
    client.zmScore(PROVIDER_HEARTBEAT_KEY, providerIds),
  );
  const freshAfter = Date.now() - ttlSeconds * 1000;

  return candidates
    .filter((_, index) => {
      const heartbeat = heartbeats[index];
      return heartbeat !== null && heartbeat >= freshAfter;
    })
    .slice(0, limit)
    .map((candidate) => ({
      providerId: String(candidate.member),
      distanceKm: Number(candidate.distance ?? 0),
    }));
}

export async function getProviderPosition(
  client: RedisClientType,
  observe: CommandObserver,
  providerId: string,
  ttlSeconds: number,
): Promise<{ latitude: number; longitude: number } | null> {
  const result: unknown = await observe('tracking', () =>
    client.eval(
      `
      local heartbeat = redis.call('ZSCORE', KEYS[2], ARGV[1])
      if not heartbeat or tonumber(heartbeat) < tonumber(ARGV[2]) then return nil end
      return redis.call('GEOPOS', KEYS[1], ARGV[1])[1]
    `,
      {
        keys: [PROVIDER_GEO_KEY, PROVIDER_HEARTBEAT_KEY],
        arguments: [providerId, String(Date.now() - ttlSeconds * 1000)],
      },
    ),
  );
  if (!Array.isArray(result) || result.length !== 2) return null;
  return { longitude: Number(result[0]), latitude: Number(result[1]) };
}
