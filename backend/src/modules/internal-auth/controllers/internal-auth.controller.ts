import {
  Body,
  Controller,
  Get,
  Header,
  HttpCode,
  HttpStatus,
  Post,
  Req,
  Res,
  UnauthorizedException,
  UseGuards,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Throttle } from '@nestjs/throttler';
import { parse } from 'cookie';
import type { Request, Response } from 'express';
import { CurrentRequestMetadata } from '../../../common/http/decorators/current-request-metadata.decorator';
import {
  internalAccountExample,
  internalAuthExample,
} from '../../../common/openapi/api-examples';
import {
  ApiAuthenticationErrors,
  ApiRateLimitError,
  ApiStandardOk,
  ApiValidationError,
} from '../../../common/openapi/api-response.decorators';
import type { RequestMetadata } from '../../../common/http/types/request-metadata.type';
import { InternalAuthenticationService } from '../application/internal-authentication.service';
import { InternalAccountSetupService } from '../application/internal-account-setup.service';
import { InternalSessionService } from '../application/internal-session.service';
import { CurrentInternalAccount } from '../decorators/current-internal-account.decorator';
import { InternalLoginDto } from '../dto/internal-login.dto';
import {
  ActivateInternalAccountDto,
  ChangeInternalPasswordDto,
} from '../dto/internal-password.dto';
import { InternalJwtAuthGuard } from '../guards/internal-jwt-auth.guard';
import type { AuthenticatedInternalAccount } from '../types/authenticated-internal-account.type';

@ApiTags('Internal Authentication')
@Controller('admin/auth')
export class InternalAuthController {
  constructor(
    private readonly authenticationService: InternalAuthenticationService,
    private readonly sessionService: InternalSessionService,
    private readonly configService: ConfigService,
    private readonly accountSetup: InternalAccountSetupService,
  ) {}

  private get cookieName(): string {
    return this.configService.get<string>(
      'internalAuth.refreshCookieName',
      'lambe_internal_refresh',
    );
  }

  private setRefreshCookie(response: Response, refreshToken: string): void {
    const days = this.configService.get<number>(
      'internalAuth.refreshTokenExpiresDays',
      7,
    );
    const isProduction =
      this.configService.get<string>('app.nodeEnv') === 'production';

    response.cookie(this.cookieName, refreshToken, {
      httpOnly: true,
      secure: isProduction,
      sameSite: 'strict',
      path: '/api/admin/auth',
      maxAge: days * 24 * 60 * 60 * 1000,
    });
  }

  private getRefreshToken(request: Request): string | undefined {
    const cookies = parse(request.headers.cookie ?? '');
    return cookies[this.cookieName];
  }

  private clearRefreshCookie(response: Response): void {
    response.clearCookie(this.cookieName, {
      httpOnly: true,
      secure: this.configService.get<string>('app.nodeEnv') === 'production',
      sameSite: 'strict',
      path: '/api/admin/auth',
    });
  }

  @Post('login')
  @HttpCode(HttpStatus.OK)
  @Header('Cache-Control', 'no-store')
  @Throttle({
    short: { limit: 2, ttl: 1000 },
    medium: { limit: 10, ttl: 60_000 },
  })
  @ApiOperation({ summary: 'Sign in an internal account' })
  @ApiStandardOk({
    description:
      'Đăng nhập tài khoản nội bộ, trả access token và set refresh token trong HTTP-only cookie.',
    data: internalAuthExample,
  })
  @ApiValidationError()
  @ApiAuthenticationErrors()
  @ApiRateLimitError()
  async login(
    @Body() dto: InternalLoginDto,
    @CurrentRequestMetadata() requestMetadata: RequestMetadata,
    @Res({ passthrough: true }) response: Response,
  ) {
    const result = await this.authenticationService.login(dto, requestMetadata);
    this.setRefreshCookie(response, result.refreshToken);
    return result.response;
  }

  @Post('refresh')
  @HttpCode(HttpStatus.OK)
  @Header('Cache-Control', 'no-store')
  @Throttle({ medium: { limit: 30, ttl: 60_000 } })
  @ApiOperation({ summary: 'Rotate an internal refresh session' })
  @ApiStandardOk({
    description:
      'Làm mới access token bằng refresh token trong cookie HTTP-only.',
    data: internalAuthExample,
  })
  @ApiAuthenticationErrors()
  @ApiRateLimitError()
  async refresh(
    @Req() request: Request,
    @CurrentRequestMetadata() requestMetadata: RequestMetadata,
    @Res({ passthrough: true }) response: Response,
  ) {
    const refreshToken = this.getRefreshToken(request);

    if (!refreshToken) {
      throw new UnauthorizedException('Không tìm thấy refresh session.');
    }

    const result = await this.sessionService.refresh(
      refreshToken,
      requestMetadata,
    );
    this.setRefreshCookie(response, result.refreshToken);
    return result.response;
  }

  @Post('logout')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Revoke the current internal session' })
  @ApiStandardOk({
    description: 'Đăng xuất và thu hồi refresh session hiện tại.',
    message: 'Đã đăng xuất.',
    data: null,
  })
  async logout(
    @Req() request: Request,
    @CurrentRequestMetadata() requestMetadata: RequestMetadata,
    @Res({ passthrough: true }) response: Response,
  ) {
    const result = await this.sessionService.logout(
      this.getRefreshToken(request),
      requestMetadata,
    );
    this.clearRefreshCookie(response);
    return result;
  }

  @Get('me')
  @UseGuards(InternalJwtAuthGuard)
  @Header('Cache-Control', 'no-store')
  @ApiBearerAuth('internal-token')
  @ApiOperation({ summary: 'Get the current internal account' })
  @ApiStandardOk({
    description: 'Thông tin tài khoản nội bộ hiện tại.',
    data: internalAccountExample,
  })
  @ApiAuthenticationErrors()
  async me(@CurrentInternalAccount() account: AuthenticatedInternalAccount) {
    return this.authenticationService.getCurrentAccount(account.accountId);
  }

  @Post('activate')
  @HttpCode(HttpStatus.OK)
  @Header('Cache-Control', 'no-store')
  @Throttle({
    short: { limit: 2, ttl: 1000 },
    medium: { limit: 5, ttl: 60_000 },
  })
  @ApiOperation({
    summary: 'Set an internal password with a one-time email token',
  })
  @ApiStandardOk({
    description: 'Mat khau da thiet lap; token email bi vo hieu hoa.',
    data: null,
    message: 'Mat khau da duoc thiet lap. Vui long dang nhap.',
  })
  activate(
    @Body() dto: ActivateInternalAccountDto,
    @CurrentRequestMetadata() request: RequestMetadata,
  ) {
    return this.accountSetup.activate(dto.token, dto.password, request);
  }

  @Post('change-password')
  @HttpCode(HttpStatus.OK)
  @Throttle({
    short: { limit: 1, ttl: 1000 },
    medium: { limit: 5, ttl: 60_000 },
  })
  @Header('Cache-Control', 'no-store')
  @UseGuards(InternalJwtAuthGuard)
  @ApiBearerAuth('internal-token')
  @ApiOperation({ summary: 'Change own password and revoke sessions' })
  @ApiStandardOk({
    description: 'Mat khau da doi; moi session cu bi thu hoi.',
    data: null,
    message: 'Mat khau da doi. Vui long dang nhap lai.',
  })
  async changePassword(
    @Body() dto: ChangeInternalPasswordDto,
    @CurrentInternalAccount() account: AuthenticatedInternalAccount,
    @CurrentRequestMetadata() request: RequestMetadata,
    @Res({ passthrough: true }) response: Response,
  ) {
    const result = await this.accountSetup.changePassword(
      account,
      dto.currentPassword,
      dto.newPassword,
      request,
    );
    this.clearRefreshCookie(response);
    return result;
  }
}
