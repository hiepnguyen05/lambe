import {
  Inject,
  Injectable,
  Optional,
  UnauthorizedException,
} from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import type { InternalRole } from '@prisma/client';
import {
  INTERNAL_SESSION_CACHE_TTL_SECONDS,
  internalSessionCacheKey,
  internalSessionRevokedAfterKey,
} from '../../../common/cache/session-cache.constants';
import {
  CACHE_STORE,
  type CacheStore,
} from '../../../infrastructure/cache/cache-store';
import { PrismaService } from '../../../infrastructure/persistence/postgres/prisma.service';
import type { AuthenticatedInternalAccount } from '../types/authenticated-internal-account.type';

interface InternalAccessTokenPayload {
  sub: string;
  username: string;
  roles: InternalRole[];
  sessionId: string;
  tokenVersion: number;
  purpose: 'internal_access';
}

interface CachedInternalSession {
  accountId: string;
  username: string;
  roles: InternalRole[];
  tokenVersion: number;
  expiresAtMs: number;
  cachedAtMs: number;
}

const INVALID_INTERNAL_SESSION =
  'Phiên đăng nhập nội bộ không hợp lệ hoặc đã hết hạn.';

@Injectable()
export class InternalAccessVerifierService {
  constructor(
    private readonly jwtService: JwtService,
    private readonly prisma: PrismaService,
    @Optional() @Inject(CACHE_STORE) private readonly cache?: CacheStore,
  ) {}

  async verify(token: string): Promise<AuthenticatedInternalAccount> {
    try {
      const payload =
        await this.jwtService.verifyAsync<InternalAccessTokenPayload>(token);

      if (
        payload.purpose !== 'internal_access' ||
        !payload.sub ||
        !payload.sessionId
      ) {
        throw new Error('Invalid internal token payload');
      }

      const nowMs = Date.now();
      if (this.cache) {
        const [cached, revokedAfter] = await this.cache
          .getMany<CachedInternalSession | number>([
            internalSessionCacheKey(payload.sessionId),
            internalSessionRevokedAfterKey(payload.sub),
          ])
          .catch(() => [null, null]);
        const cachedSession =
          cached && typeof cached === 'object' ? cached : null;
        const revokedAtMs =
          typeof revokedAfter === 'number' ? revokedAfter : null;
        if (
          cachedSession &&
          cachedSession.accountId === payload.sub &&
          cachedSession.tokenVersion === payload.tokenVersion &&
          cachedSession.expiresAtMs > nowMs &&
          cachedSession.roles.length > 0 &&
          (revokedAtMs === null || cachedSession.cachedAtMs > revokedAtMs)
        ) {
          return {
            accountId: cachedSession.accountId,
            username: cachedSession.username,
            roles: cachedSession.roles,
            sessionId: payload.sessionId,
          };
        }
      }

      const session = await this.prisma.internalSession.findUnique({
        where: { id: payload.sessionId },
        select: {
          id: true,
          accountId: true,
          revokedAt: true,
          expiresAt: true,
          account: {
            select: {
              id: true,
              username: true,
              status: true,
              tokenVersion: true,
              roles: {
                where: { revokedAt: null },
                select: { role: true },
              },
            },
          },
        },
      });

      if (
        !session ||
        session.accountId !== payload.sub ||
        session.revokedAt ||
        session.expiresAt.getTime() <= nowMs ||
        session.account.status !== 'ACTIVE' ||
        session.account.tokenVersion !== payload.tokenVersion
      ) {
        throw new Error('Inactive internal session');
      }

      const roles = session.account.roles.map((assignment) => assignment.role);
      if (roles.length === 0) {
        throw new Error('Internal account has no active role');
      }

      const expiresAtMs = session.expiresAt.getTime();
      const remainingSeconds = Math.floor((expiresAtMs - nowMs) / 1000);
      if (this.cache && remainingSeconds > 0) {
        void this.cache
          .set<CachedInternalSession>(
            internalSessionCacheKey(session.id),
            {
              accountId: session.account.id,
              username: session.account.username,
              roles,
              tokenVersion: session.account.tokenVersion,
              expiresAtMs,
              cachedAtMs: nowMs,
            },
            Math.min(INTERNAL_SESSION_CACHE_TTL_SECONDS, remainingSeconds),
          )
          .catch(() => undefined);
      }

      return {
        accountId: session.account.id,
        username: session.account.username,
        roles,
        sessionId: session.id,
      };
    } catch {
      throw new UnauthorizedException(INVALID_INTERNAL_SESSION);
    }
  }
}
