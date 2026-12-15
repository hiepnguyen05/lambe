import {
  CanActivate,
  ExecutionContext,
  Injectable,
  UnauthorizedException,
} from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { Request } from 'express';
import { PrismaService } from '../../../infrastructure/persistence/postgres/prisma.service';
import { AuthenticatedUser } from '../types/authenticated-user.type';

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
        session.expiresAt <= new Date() ||
        session.user.status !== 'ACTIVE' ||
        session.user.phone !== payload.phone
      ) {
        throw new UnauthorizedException('Tài khoản hiện không hoạt động.');
      }

      request.user = {
        userId: payload.sub,
        phone: payload.phone,
        sessionId: payload.sessionId,
        ...(payload.exp
          ? {
              authExpiresAt: Math.min(
                session.expiresAt.getTime(),
                payload.exp * 1000,
              ),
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
