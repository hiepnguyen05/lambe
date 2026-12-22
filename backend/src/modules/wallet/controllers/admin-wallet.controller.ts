import {
  Body,
  Controller,
  Get,
  HttpCode,
  Param,
  ParseUUIDPipe,
  Post,
  Query,
  UseGuards,
} from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { InternalRole } from '@prisma/client';
import { CurrentRequestMetadata } from '../../../common/http/decorators/current-request-metadata.decorator';
import type { RequestMetadata } from '../../../common/http/types/request-metadata.type';
import {
  ApiConflictError,
  ApiInternalAuthorizationErrors,
  ApiNotFoundError,
  ApiStandardOk,
  ApiValidationError,
} from '../../../common/openapi/api-response.decorators';
import { CurrentInternalAccount } from '../../internal-auth/decorators/current-internal-account.decorator';
import { InternalRoles } from '../../internal-auth/decorators/internal-roles.decorator';
import { InternalJwtAuthGuard } from '../../internal-auth/guards/internal-jwt-auth.guard';
import { InternalRolesGuard } from '../../internal-auth/guards/internal-roles.guard';
import type { AuthenticatedInternalAccount } from '../../internal-auth/types/authenticated-internal-account.type';
import { AdminWalletService } from '../application/admin-wallet.service';
import {
  AdminProviderWalletQueryDto,
  AdminTopUpQueryDto,
  AdminWalletAdjustmentDto,
  AdminWalletTransactionQueryDto,
} from '../dto/admin-wallet.dto';

@ApiTags('Admin Payments & Wallets')
@ApiBearerAuth('internal-token')
@UseGuards(InternalJwtAuthGuard, InternalRolesGuard)
@InternalRoles(InternalRole.ADMIN, InternalRole.SUPPORT)
@ApiInternalAuthorizationErrors()
@Controller('admin/payments')
export class AdminWalletController {
  constructor(private readonly adminWallet: AdminWalletService) {}

  @Get('summary')
  @ApiOperation({
    summary: 'Tổng hợp chỉ số nạp tiền, ví đối tác và hoa hồng nền tảng',
  })
  @ApiStandardOk({
    description: 'Thống kê thanh toán, giao dịch nạp tiền và ví đối tác.',
    data: {
      sepayEnabled: true,
      topUps: {
        succeededAmount: 5000000,
        succeededCount: 25,
        last30DaysAmount: 2000000,
        last30DaysCount: 10,
        pendingAmount: 200000,
        pendingCount: 2,
        reviewRequiredCount: 0,
      },
      wallets: {
        totalCount: 18,
        totalBalanceAmount: 4200000,
        totalHeldAmount: 350000,
        totalAvailableAmount: 3850000,
        lowBalanceCount: 3,
      },
      commission: {
        totalAmount: 1200000,
        transactionCount: 40,
      },
    },
  })
  getSummary() {
    return this.adminWallet.getSummary();
  }

  @Get('top-ups')
  @ApiOperation({
    summary: 'Danh sách yêu cầu nạp tiền ví đối tác (SePay & MoMo lịch sử)',
  })
  @ApiStandardOk({
    description: 'Danh sách phân trang các giao dịch nạp tiền.',
    data: [],
    meta: { page: 1, limit: 20, total: 0, totalPages: 1 },
  })
  @ApiValidationError()
  listTopUps(@Query() query: AdminTopUpQueryDto) {
    return this.adminWallet.listTopUps(query);
  }

  @Get('top-ups/:id')
  @ApiOperation({
    summary:
      'Xem chi tiết yêu cầu nạp tiền, bút toán sổ cái và sự kiện đối soát',
  })
  @ApiStandardOk({
    description: 'Chi tiết giao dịch nạp tiền.',
    data: { id: 'top-up-uuid', status: 'SUCCEEDED', amount: 200000 },
  })
  @ApiNotFoundError('Yêu cầu nạp tiền')
  getTopUpDetail(@Param('id', new ParseUUIDPipe({ version: '4' })) id: string) {
    return this.adminWallet.getTopUpDetail(id);
  }

  @Post('top-ups/:id/reconcile')
  @HttpCode(200)
  @InternalRoles(InternalRole.ADMIN)
  @ApiOperation({
    summary: 'Đối soát thủ công một giao dịch nạp tiền SePay chưa hoàn tất',
  })
  @ApiStandardOk({
    description: 'Kết quả đối soát từ SePay và trạng thái giao dịch mới nhất.',
    data: { id: 'top-up-uuid', status: 'SUCCEEDED', amount: 200000 },
  })
  @ApiNotFoundError('Yêu cầu nạp tiền')
  @ApiConflictError('Giao dịch đã thành công trước đó.')
  reconcileTopUp(
    @Param('id', new ParseUUIDPipe({ version: '4' })) id: string,
    @CurrentInternalAccount() account: AuthenticatedInternalAccount,
    @CurrentRequestMetadata() request: RequestMetadata,
  ) {
    return this.adminWallet.reconcileTopUp(id, account.accountId, request);
  }

  @Get('transactions')
  @ApiOperation({
    summary:
      'Tra cứu sổ cái giao dịch ví đối tác (nạp tiền, hoa hồng, tạm giữ, điều chỉnh)',
  })
  @ApiStandardOk({
    description: 'Danh sách phân trang các bút toán sổ cái ví.',
    data: [],
    meta: { page: 1, limit: 20, total: 0, totalPages: 1 },
  })
  @ApiValidationError()
  listTransactions(@Query() query: AdminWalletTransactionQueryDto) {
    return this.adminWallet.listTransactions(query);
  }

  @Get('wallets')
  @ApiOperation({
    summary: 'Danh sách ví đối tác kèm số dư khả dụng và số tiền đang tạm giữ',
  })
  @ApiStandardOk({
    description: 'Danh sách phân trang ví đối tác.',
    data: [],
    meta: { page: 1, limit: 20, total: 0, totalPages: 1 },
  })
  @ApiValidationError()
  listWallets(@Query() query: AdminProviderWalletQueryDto) {
    return this.adminWallet.listWallets(query);
  }

  @Post('wallets/:id/adjust')
  @HttpCode(200)
  @InternalRoles(InternalRole.ADMIN)
  @ApiOperation({
    summary:
      'Điều chỉnh số dư ví đối tác có ghi sổ cái và audit log (chỉ ADMIN)',
  })
  @ApiStandardOk({
    description: 'Bút toán điều chỉnh ví đã được ghi nhận.',
    data: {
      id: 'tx-uuid',
      walletId: 'wallet-uuid',
      amount: 50000,
      balanceBeforeAmount: 100000,
      balanceAfterAmount: 150000,
    },
  })
  @ApiValidationError()
  @ApiNotFoundError('Ví đối tác')
  @ApiConflictError('Số dư sau điều chỉnh thấp hơn số tiền đang tạm giữ.')
  adjustWallet(
    @Param('id', new ParseUUIDPipe({ version: '4' })) walletId: string,
    @Body() dto: AdminWalletAdjustmentDto,
    @CurrentInternalAccount() account: AuthenticatedInternalAccount,
    @CurrentRequestMetadata() request: RequestMetadata,
  ) {
    return this.adminWallet.adjustWallet(
      walletId,
      dto,
      account.accountId,
      request,
    );
  }
}
