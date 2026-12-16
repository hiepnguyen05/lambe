export const USER_SESSION_CACHE_TTL_SECONDS = 30;
export const INTERNAL_SESSION_CACHE_TTL_SECONDS = 30;
export const SESSION_REVOKED_AFTER_TTL_SECONDS = 60;

export const userSessionCacheKey = (sessionId: string) =>
  `lambe:auth:user-session:v1:${sessionId}`;

export const userSessionRevokedAfterKey = (userId: string) =>
  `lambe:auth:user-revoked-after:v1:${userId}`;

export const internalSessionCacheKey = (sessionId: string) =>
  `lambe:auth:internal-session:v1:${sessionId}`;

export const internalSessionRevokedAfterKey = (accountId: string) =>
  `lambe:auth:internal-revoked-after:v1:${accountId}`;
