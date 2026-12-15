import { registerAs } from '@nestjs/config';

export default registerAs('cache', () => ({
  enabled: process.env.REDIS_ENABLED === 'true',
  url: process.env.REDIS_URL ?? 'redis://localhost:6379',
  defaultTtlSeconds: Number(process.env.REDIS_DEFAULT_TTL_SECONDS ?? 300),
  connectTimeoutMs: Number(process.env.REDIS_CONNECT_TIMEOUT_MS ?? 5000),
  commandTimeoutMs: Number(process.env.REDIS_COMMAND_TIMEOUT_MS ?? 1000),
  providerLocationTtlSeconds: Number(
    process.env.PROVIDER_LOCATION_TTL_SECONDS ?? 120,
  ),
}));
