import {
  CanActivate,
  ExecutionContext,
  Inject,
  Injectable,
  Optional,
  UnauthorizedException,
} from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { Request } from 'express';
import {
  USER_SESSION_CACHE_TTL_SECONDS,
  userSessionCacheKey,
  userSessionRevokedAfterKey,
} from '../../../common/cache/session-cache.constants';
import {
  CACHE_STORE,
  type CacheStore,
} from '../../../infrastructure/cache/cache-store';
import { PrismaService } from '../../../infrastructure/persistence/postgres/prisma.service';
import { AuthenticatedUser } from '../types/authenticated-user.type';

interface CachedUserSession {
  userId: string;
  phone: string;
  expiresAtMs: number;
  cachedAtMs: number;
}

interface AccessTokenPayload {
  sub: string;
  phone: string;
  sessionId: string;
  exp?: number;
  purpose: 'access';
}

type AuthenticatedRequest = Request & { user?: AuthenticatedUser };

@Injectable()
export class JwtAuthGuard implements CanActivate {
  constructor(
    private readonly jwtService: JwtService,
    private readonly prisma: PrismaService,
    @Optional() @Inject(CACHE_STORE) private readonly cache?: CacheStore,
  ) {}

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const request = context.switchToHttp().getRequest<AuthenticatedRequest>();
    const [scheme, token] = request.headers.authorization?.split(' ') ?? [];

    if (scheme !== 'Bearer' || !token) {
      throw new UnauthorizedException('Access token không hợp lệ.');
    }

    try {
      const payload =
        await this.jwtService.verifyAsync<AccessTokenPayload>(token);

      if (
        payload.purpose !== 'access' ||
        !payload.sub ||
        !payload.phone ||
        !payload.sessionId
      ) {
        throw new UnauthorizedException('Access token không hợp lệ.');
      }

      const nowMs = Date.now();
      let expiresAtMs: number | null = null;

      if (this.cache) {
        const [cached, revokedAfter] = await this.cache
          .getMany<CachedUserSession | number>([
            userSessionCacheKey(payload.sessionId),
            userSessionRevokedAfterKey(payload.sub),
          ])
          .catch(() => [null, null]);
        const cachedSession =
          cached && typeof cached === 'object' ? cached : null;
        const revokedAtMs =
          typeof revokedAfter === 'number' ? revokedAfter : null;
        if (
          cachedSession &&
          cachedSession.userId === payload.sub &&
          cachedSession.phone === payload.phone &&
          cachedSession.expiresAtMs > nowMs &&
          (revokedAtMs === null || cachedSession.cachedAtMs > revokedAtMs)
        ) {
          expiresAtMs = cachedSession.expiresAtMs;
        }
      }

      if (expiresAtMs === null) {
        const session = await this.prisma.userSession.findUnique({
          where: { id: payload.sessionId },
          select: {
            userId: true,
            expiresAt: true,
            revokedAt: true,
            user: { select: { phone: true, status: true } },
          },
        });

        if (
          !session ||
          session.userId !== payload.sub ||
          session.revokedAt ||
          session.expiresAt.getTime() <= nowMs ||
          session.user.status !== 'ACTIVE' ||
          session.user.phone !== payload.phone
        ) {
          throw new UnauthorizedException('Tài khoản hiện không hoạt động.');
        }

        expiresAtMs = session.expiresAt.getTime();
        const remainingSeconds = Math.floor((expiresAtMs - nowMs) / 1000);
        if (this.cache && remainingSeconds > 0) {
          void this.cache
            .set<CachedUserSession>(
              userSessionCacheKey(payload.sessionId),
              {
                userId: session.userId,
                phone: session.user.phone,
                expiresAtMs,
                cachedAtMs: nowMs,
              },
              Math.min(USER_SESSION_CACHE_TTL_SECONDS, remainingSeconds),
            )
            .catch(() => undefined);
        }
      }

      request.user = {
        userId: payload.sub,
        phone: payload.phone,
        sessionId: payload.sessionId,
        ...(payload.exp
          ? {
              authExpiresAt: Math.min(expiresAtMs, payload.exp * 1000),
            }
          : {}),
      };
      return true;
    } catch {
      throw new UnauthorizedException(
        'Access token không hợp lệ hoặc đã hết hạn.',
      );
    }
  }
}
