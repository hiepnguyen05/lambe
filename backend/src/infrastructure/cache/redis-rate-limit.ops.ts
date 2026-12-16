import { ServiceUnavailableException } from '@nestjs/common';
import type { RedisClientType } from 'redis';

export interface RateLimitRecord {
  totalHits: number;
  timeToExpire: number;
  isBlocked: boolean;
  timeToBlockExpire: number;
}

export async function runRedisRateLimit(
  client: RedisClientType,
  observe: <T>(
    operation: 'rateLimit',
    work: () => Promise<T>,
    timeoutMs?: number,
  ) => Promise<T>,
  params: {
    key: string;
    ttl: number;
    limit: number;
    blockDuration: number;
    throttlerName: string;
    commandTimeoutMs: number;
    deadlineMs?: number;
  },
): Promise<RateLimitRecord> {
  const {
    key,
    ttl,
    limit,
    blockDuration,
    throttlerName,
    commandTimeoutMs,
    deadlineMs,
  } = params;
  const timeout = Math.min(commandTimeoutMs, deadlineMs ?? commandTimeoutMs);
  const namespace = `lambe:throttle:${throttlerName}:${key}`;
  const result: unknown = await observe(
    'rateLimit',
    () =>
      client.withCommandOptions({ timeout }).eval(
        `
      local blockTtl = redis.call('PTTL', KEYS[2])
      if blockTtl > 0 then
        local current = tonumber(redis.call('GET', KEYS[1]) or ARGV[2])
        local counterTtl = redis.call('PTTL', KEYS[1])
        return {current, counterTtl, 1, blockTtl}
      end

      local hits = redis.call('INCR', KEYS[1])
      if hits == 1 then redis.call('PEXPIRE', KEYS[1], ARGV[1]) end
      local counterTtl = redis.call('PTTL', KEYS[1])
      if hits > tonumber(ARGV[2]) then
        redis.call('SET', KEYS[2], '1', 'PX', ARGV[3])
        return {hits, counterTtl, 1, tonumber(ARGV[3])}
      end
      return {hits, counterTtl, 0, 0}
    `,
        {
          keys: [`${namespace}:count`, `${namespace}:block`],
          arguments: [String(ttl), String(limit), String(blockDuration)],
        },
      ),
    timeout,
  );
  if (!Array.isArray(result) || result.length !== 4) {
    throw new ServiceUnavailableException(
      'Redis trả về kết quả giới hạn truy cập không hợp lệ.',
    );
  }

  const [totalHits, timeToExpireMs, blocked, timeToBlockExpireMs] =
    result.map(Number);
  return {
    totalHits,
    timeToExpire: toSeconds(timeToExpireMs, ttl),
    isBlocked: blocked === 1,
    timeToBlockExpire: toSeconds(timeToBlockExpireMs, blockDuration),
  };
}

function toSeconds(milliseconds: number, fallback: number): number {
  const value = milliseconds > 0 ? milliseconds : fallback;
  return Math.max(1, Math.ceil(value / 1000));
}
