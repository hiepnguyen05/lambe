const REQUIRED_SECRET_LENGTH = 32;

function toStringValue(value: unknown, fallback = ''): string {
  if (typeof value === 'string') {
    return value;
  }

  if (typeof value === 'number' || typeof value === 'boolean') {
    return String(value);
  }

  return fallback;
}

function requireValue(config: Record<string, unknown>, key: string): string {
  const value = toStringValue(config[key]).trim();

  if (!value) {
    throw new Error(`Missing required environment variable: ${key}`);
  }

  return value;
}

function requireSecret(config: Record<string, unknown>, key: string): void {
  const value = requireValue(config, key);

  if (value.length < REQUIRED_SECRET_LENGTH || value.startsWith('CHANGE_ME')) {
    throw new Error(
      `${key} must contain at least 32 non-placeholder characters`,
    );
  }
}

function requireBase64Key(
  config: Record<string, unknown>,
  key: string,
  byteLength: number,
): void {
  const value = requireValue(config, key);
  const decoded = Buffer.from(value, 'base64');
  if (
    decoded.length !== byteLength ||
    decoded.toString('base64').replace(/=+$/, '') !== value.replace(/=+$/, '')
  ) {
    throw new Error(
      `${key} must be a valid base64-encoded ${byteLength}-byte key`,
    );
  }
}

function requirePositiveIntegerInRange(
  config: Record<string, unknown>,
  key: string,
  fallback: number,
  maximum: number,
): void {
  const value = Number(config[key] ?? fallback);
  if (!Number.isInteger(value) || value < 1 || value > maximum) {
    throw new Error(`${key} must be an integer between 1 and ${maximum}`);
  }
}

function validateProductionCorsOrigins(value: string): void {
  for (const origin of value.split(',').map((item) => item.trim())) {
    let url: URL;
    try {
      url = new URL(origin);
    } catch {
      throw new Error('CORS_ORIGIN must contain only HTTPS origins');
    }
    if (
      url.protocol !== 'https:' ||
      url.origin !== origin ||
      url.username ||
      url.password ||
      origin.includes('*')
    ) {
      throw new Error('CORS_ORIGIN must contain only HTTPS origins');
    }
  }
}

function requireHttpsUrl(config: Record<string, unknown>, key: string): URL {
  const value = requireValue(config, key);
  let url: URL;
  try {
    url = new URL(value);
  } catch {
    throw new Error(`${key} must be a valid HTTPS URL`);
  }
  if (url.protocol !== 'https:' || url.username || url.password) {
    throw new Error(`${key} must be a valid HTTPS URL`);
  }
  return url;
}

function validateRedisUrl(
  config: Record<string, unknown>,
  nodeEnv: string,
): void {
  const value = requireValue(config, 'REDIS_URL');
  let url: URL;
  try {
    url = new URL(value);
  } catch {
    throw new Error('REDIS_URL must be a valid redis:// or rediss:// URL');
  }
  if (!['redis:', 'rediss:'].includes(url.protocol)) {
    throw new Error('REDIS_URL must use redis:// or rediss://');
  }
  if (!url.hostname) {
    throw new Error('REDIS_URL must include a hostname');
  }
  if (nodeEnv === 'production') {
    if (url.protocol !== 'rediss:') {
      throw new Error('REDIS_URL must use rediss:// TLS in production');
    }
    if (!url.username || !url.password) {
      throw new Error(
        'REDIS_URL must include the Upstash username and password in production',
      );
    }
  }
}

export function validateEnvironment(
  config: Record<string, unknown>,
): Record<string, unknown> {
  const nodeEnv = toStringValue(config.NODE_ENV, 'development');
  const port = Number(config.PORT ?? 5000);
  const redisEnabled = toStringValue(config.REDIS_ENABLED, 'false');
  const cloudinaryEnabled = toStringValue(config.CLOUDINARY_ENABLED, 'false');
  const mailEnabled = toStringValue(config.MAIL_ENABLED, 'false');
  const firebaseEnabled = toStringValue(config.FIREBASE_ENABLED, 'false');
  const sepayEnabled = toStringValue(config.SEPAY_ENABLED, 'false');
  const geminiEnabled = toStringValue(config.GEMINI_ENABLED, 'false');
  const geminiSearchEnabled = toStringValue(
    config.GEMINI_WEB_SEARCH_ENABLED,
    'false',
  );
  const smtpSecure = toStringValue(config.SMTP_SECURE, 'true');
  const smtpPort = Number(config.SMTP_PORT ?? 465);
  const smtpConnectionTimeoutMs = Number(
    config.SMTP_CONNECTION_TIMEOUT_MS ?? 10000,
  );
  const privateUrlTtlSeconds = Number(
    config.CLOUDINARY_PRIVATE_URL_TTL_SECONDS ?? 300,
  );
  const providerLocationTtlSeconds = Number(
    config.PROVIDER_LOCATION_TTL_SECONDS ?? 120,
  );
  const providerMinReceivingBalance = Number(
    config.PROVIDER_MIN_RECEIVING_BALANCE ?? 50_000,
  );
  const trustProxy = toStringValue(config.TRUST_PROXY, 'false').trim();

  if (!['development', 'test', 'production'].includes(nodeEnv)) {
    throw new Error('NODE_ENV must be development, test, or production');
  }

  if (!Number.isInteger(port) || port < 1 || port > 65535) {
    throw new Error('PORT must be a valid TCP port');
  }

  for (const [key, value] of [
    ['REDIS_ENABLED', redisEnabled],
    ['CLOUDINARY_ENABLED', cloudinaryEnabled],
    ['MAIL_ENABLED', mailEnabled],
    ['FIREBASE_ENABLED', firebaseEnabled],
    ['SEPAY_ENABLED', sepayEnabled],
    ['GEMINI_ENABLED', geminiEnabled],
    ['GEMINI_WEB_SEARCH_ENABLED', geminiSearchEnabled],
  ]) {
    if (value !== 'true' && value !== 'false') {
      throw new Error(`${key} must be true or false`);
    }
  }
  requirePositiveIntegerInRange(config, 'REDIS_COMMAND_TIMEOUT_MS', 1000, 5000);
  if (geminiEnabled === 'true') {
    requireValue(config, 'GEMINI_API_KEY');
    requireValue(config, 'GEMINI_MODEL');
  }

  if (!['true', 'false'].includes(smtpSecure)) {
    throw new Error('SMTP_SECURE must be true or false');
  }

  if (!Number.isInteger(smtpPort) || smtpPort < 1 || smtpPort > 65535) {
    throw new Error('SMTP_PORT must be a valid TCP port');
  }

  if (
    !Number.isInteger(smtpConnectionTimeoutMs) ||
    smtpConnectionTimeoutMs < 1000 ||
    smtpConnectionTimeoutMs > 60000
  ) {
    throw new Error(
      'SMTP_CONNECTION_TIMEOUT_MS must be between 1000 and 60000',
    );
  }

  if (
    !Number.isInteger(privateUrlTtlSeconds) ||
    privateUrlTtlSeconds < 60 ||
    privateUrlTtlSeconds > 900
  ) {
    throw new Error(
      'CLOUDINARY_PRIVATE_URL_TTL_SECONDS must be between 60 and 900',
    );
  }

  if (
    !Number.isInteger(providerLocationTtlSeconds) ||
    providerLocationTtlSeconds < 30 ||
    providerLocationTtlSeconds > 600
  ) {
    throw new Error('PROVIDER_LOCATION_TTL_SECONDS must be between 30 and 600');
  }

  if (
    !Number.isInteger(providerMinReceivingBalance) ||
    providerMinReceivingBalance < 1 ||
    providerMinReceivingBalance > 1_000_000_000
  ) {
    throw new Error(
      'PROVIDER_MIN_RECEIVING_BALANCE must be an integer between 1 and 1000000000',
    );
  }

  if (
    !['false', 'loopback', 'linklocal', 'uniquelocal'].includes(trustProxy) &&
    !/^\d+$/.test(trustProxy)
  ) {
    throw new Error(
      'TRUST_PROXY must be false, a trusted subnet name, or a hop count',
    );
  }

  if (cloudinaryEnabled === 'true') {
    requireValue(config, 'CLOUDINARY_CLOUD_NAME');
    requireValue(config, 'CLOUDINARY_UPLOAD_PRESET');
    requireValue(config, 'CLOUDINARY_API_KEY');
    requireValue(config, 'CLOUDINARY_API_SECRET');
  }

  if (redisEnabled === 'true') {
    validateRedisUrl(config, nodeEnv);
  }

  if (mailEnabled === 'true') {
    requireValue(config, 'SMTP_HOST');
    const smtpUser = requireValue(config, 'SMTP_USER');
    const appPassword = requireValue(config, 'SMTP_APP_PASSWORD').replace(
      /\s+/g,
      '',
    );
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(smtpUser)) {
      throw new Error('SMTP_USER must be a valid email address');
    }
    if (appPassword.length < 16) {
      throw new Error('SMTP_APP_PASSWORD must contain at least 16 characters');
    }
  }

  if (firebaseEnabled === 'true') {
    requireValue(config, 'FIREBASE_PROJECT_ID');
    const emulatorHost = toStringValue(
      config.FIREBASE_AUTH_EMULATOR_HOST,
    ).trim();

    if (
      !emulatorHost &&
      !toStringValue(config.GOOGLE_APPLICATION_CREDENTIALS).trim() &&
      !toStringValue(config.FIREBASE_SERVICE_ACCOUNT_JSON).trim()
    ) {
      throw new Error(
        'Set GOOGLE_APPLICATION_CREDENTIALS or FIREBASE_SERVICE_ACCOUNT_JSON when Firebase Auth is enabled',
      );
    }
  }

  if (sepayEnabled === 'true') {
    const environment = requireValue(config, 'SEPAY_ENVIRONMENT');
    if (!['sandbox', 'production'].includes(environment)) {
      throw new Error('SEPAY_ENVIRONMENT must be sandbox or production');
    }
    requireValue(config, 'SEPAY_MERCHANT_ID');
    const merchantSecret = requireValue(config, 'SEPAY_SECRET_KEY');
    const ipnSecret = requireValue(config, 'SEPAY_IPN_SECRET_KEY');
    if (merchantSecret === ipnSecret) {
      throw new Error('SEPAY_IPN_SECRET_KEY must differ from SEPAY_SECRET_KEY');
    }
    requireHttpsUrl(config, 'SEPAY_PUBLIC_BASE_URL');
    requireHttpsUrl(config, 'SEPAY_IPN_URL');
  }

  requirePositiveIntegerInRange(
    config,
    'USER_REFRESH_TOKEN_EXPIRES_DAYS',
    30,
    90,
  );
  requirePositiveIntegerInRange(
    config,
    'INTERNAL_REFRESH_TOKEN_EXPIRES_DAYS',
    7,
    30,
  );
  requirePositiveIntegerInRange(config, 'INTERNAL_MAX_FAILED_ATTEMPTS', 5, 20);
  requirePositiveIntegerInRange(
    config,
    'INTERNAL_LOCK_DURATION_MINUTES',
    15,
    1440,
  );

  requireValue(config, 'DATABASE_URL');
  requireSecret(config, 'JWT_SECRET');
  requireSecret(config, 'INTERNAL_JWT_SECRET');

  if (config.INTERNAL_JWT_SECRET === config.JWT_SECRET) {
    throw new Error('INTERNAL_JWT_SECRET must be different from JWT_SECRET');
  }

  if (nodeEnv === 'production') {
    requireBase64Key(config, 'KYC_ENCRYPTION_KEY', 32);
    validateProductionCorsOrigins(requireValue(config, 'CORS_ORIGIN'));
    if (firebaseEnabled !== 'true') {
      throw new Error('FIREBASE_ENABLED must be true in production');
    }
    if (toStringValue(config.FIREBASE_AUTH_EMULATOR_HOST).trim()) {
      throw new Error(
        'FIREBASE_AUTH_EMULATOR_HOST must be empty in production',
      );
    }
    if (redisEnabled !== 'true') {
      throw new Error('REDIS_ENABLED must be true in production');
    }
  }

  return {
    ...config,
    NODE_ENV: nodeEnv,
    PORT: port,
    REDIS_ENABLED: redisEnabled,
    CLOUDINARY_ENABLED: cloudinaryEnabled,
    MAIL_ENABLED: mailEnabled,
    FIREBASE_ENABLED: firebaseEnabled,
    SEPAY_ENABLED: sepayEnabled,
    GEMINI_ENABLED: geminiEnabled,
    GEMINI_WEB_SEARCH_ENABLED: geminiSearchEnabled,
    SMTP_PORT: smtpPort,
    SMTP_SECURE: smtpSecure,
    SMTP_CONNECTION_TIMEOUT_MS: smtpConnectionTimeoutMs,
    CLOUDINARY_PRIVATE_URL_TTL_SECONDS: privateUrlTtlSeconds,
    PROVIDER_LOCATION_TTL_SECONDS: providerLocationTtlSeconds,
    PROVIDER_MIN_RECEIVING_BALANCE: providerMinReceivingBalance,
    TRUST_PROXY: trustProxy,
  };
}
