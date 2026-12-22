import {
  Body,
  Controller,
  Get,
  Param,
  ParseUUIDPipe,
  Post,
  Query,
  UseGuards,
} from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { Throttle } from '@nestjs/throttler';
import { InternalRole } from '@prisma/client';
import { CurrentRequestMetadata } from '../../../common/http/decorators/current-request-metadata.decorator';
import type { RequestMetadata } from '../../../common/http/types/request-metadata.type';
import { CurrentUser } from '../../auth/decorators/current-user.decorator';
import { JwtAuthGuard } from '../../auth/guards/jwt-auth.guard';
import type { AuthenticatedUser } from '../../auth/types/authenticated-user.type';
import { CurrentInternalAccount } from '../../internal-auth/decorators/current-internal-account.decorator';
import { InternalRoles } from '../../internal-auth/decorators/internal-roles.decorator';
import { InternalJwtAuthGuard } from '../../internal-auth/guards/internal-jwt-auth.guard';
import { InternalRolesGuard } from '../../internal-auth/guards/internal-roles.guard';
import type { AuthenticatedInternalAccount } from '../../internal-auth/types/authenticated-internal-account.type';
import { WalletIncidentService } from '../application/wallet-incident.service';
import {
  ReportWalletIncidentDto,
  ResolveWalletIncidentDto,
  WalletIncidentQueryDto,
} from '../dto/wallet-incident.dto';

@ApiTags('Provider Wallet')
@ApiBearerAuth('user-token')
@UseGuards(JwtAuthGuard)
@Controller('me/provider/wallet')
export class ProviderWalletIncidentController {
  constructor(private readonly incidents: WalletIncidentService) {}

  @Post('top-ups/:id/incidents')
  @Throttle({ medium: { limit: 10, ttl: 600_000 } })
  report(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: ReportWalletIncidentDto,
  ) {
    return this.incidents.report(user.userId, id, dto);
  }

  @Get('incidents')
  list(
    @CurrentUser() user: AuthenticatedUser,
    @Query() query: WalletIncidentQueryDto,
  ) {
    return this.incidents.mine(user.userId, query);
  }

  @Get('incidents/:id')
  detail(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id', ParseUUIDPipe) id: string,
  ) {
    return this.incidents.mine(user.userId, {}, id);
  }
}

@ApiTags('Admin Payments & Wallets')
@ApiBearerAuth('internal-token')
@UseGuards(InternalJwtAuthGuard, InternalRolesGuard)
@InternalRoles(InternalRole.ADMIN, InternalRole.SUPPORT)
@Controller('admin/payments/incidents')
export class AdminWalletIncidentController {
  constructor(private readonly incidents: WalletIncidentService) {}

  @Get()
  list(@Query() query: WalletIncidentQueryDto) {
    return this.incidents.list(query);
  }

  @Get(':id')
  detail(@Param('id', ParseUUIDPipe) id: string) {
    return this.incidents.detail(id);
  }

  @Post(':id/claim')
  claim(
    @Param('id', ParseUUIDPipe) id: string,
    @CurrentInternalAccount() actor: AuthenticatedInternalAccount,
    @CurrentRequestMetadata() request: RequestMetadata,
  ) {
    return this.incidents.claim(id, actor.accountId, request);
  }

  @Post(':id/reconcile')
  @InternalRoles(InternalRole.ADMIN)
  reconcile(
    @Param('id', ParseUUIDPipe) id: string,
    @CurrentInternalAccount() actor: AuthenticatedInternalAccount,
    @CurrentRequestMetadata() request: RequestMetadata,
  ) {
    return this.incidents.reconcile(id, actor.accountId, request);
  }

  @Post(':id/resolve')
  @InternalRoles(InternalRole.ADMIN)
  resolve(
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: ResolveWalletIncidentDto,
    @CurrentInternalAccount() actor: AuthenticatedInternalAccount,
    @CurrentRequestMetadata() request: RequestMetadata,
  ) {
    return this.incidents.resolve(id, dto, actor.accountId, request);
  }
}
