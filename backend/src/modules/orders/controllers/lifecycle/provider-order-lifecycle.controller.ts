import {
  Body,
  Controller,
  HttpCode,
  HttpStatus,
  Param,
  Post,
  UseGuards,
} from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { CurrentRequestMetadata } from '../../../../common/http/decorators/current-request-metadata.decorator';
import {
  ApiAuthenticationErrors,
  ApiConflictError,
  ApiStandardOk,
  ApiValidationError,
} from '../../../../common/openapi/api-response.decorators';
import type { RequestMetadata } from '../../../../common/http/types/request-metadata.type';
import { CurrentUser } from '../../../auth/decorators/current-user.decorator';
import { JwtAuthGuard } from '../../../auth/guards/jwt-auth.guard';
import type { AuthenticatedUser } from '../../../auth/types/authenticated-user.type';
import { OrdersService } from '../../application/orders.service';
import { OrderPaymentDisputeService } from '../../application/payments/order-payment-dispute.service';
import { OrderLocationDto } from '../../dto/order-location.dto';
import {
  CompleteOrderDto,
  OpenPaymentDisputeDto,
  OrderParamDto,
} from '../../dto/order.dto';

@ApiTags('Provider Orders')
@ApiBearerAuth('user-token')
@UseGuards(JwtAuthGuard)
@Controller('me/provider/orders')
export class ProviderOrderLifecycleController {
  constructor(
    private readonly orders: OrdersService,
    private readonly paymentDisputes: OrderPaymentDisputeService,
  ) {}

  @Post(':id/en-route')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Báo đang di chuyển tới địa chỉ khách hàng' })
  @ApiStandardOk({
    description: 'Chuyển ACCEPTED sang EN_ROUTE.',
    data: { id: 'order-uuid', status: 'EN_ROUTE' },
  })
  @ApiAuthenticationErrors()
  @ApiConflictError('Đơn không ở trạng thái đã nhận.')
  markEnRoute(
    @CurrentUser() user: AuthenticatedUser,
    @Param() params: OrderParamDto,
    @CurrentRequestMetadata() request: RequestMetadata,
  ) {
    return this.orders.markEnRoute(user.userId, params.id, request);
  }

  @Post(':id/arrive')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Báo đã đến địa chỉ khách hàng bằng GPS hiện tại' })
  @ApiStandardOk({
    description: 'Chuyển EN_ROUTE sang ARRIVED.',
    data: { id: 'order-uuid', status: 'ARRIVED' },
  })
  @ApiAuthenticationErrors()
  @ApiValidationError()
  @ApiConflictError('Đơn không ở trạng thái đang di chuyển.')
  markArrived(
    @CurrentUser() user: AuthenticatedUser,
    @Param() params: OrderParamDto,
    @Body() location: OrderLocationDto,
    @CurrentRequestMetadata() request: RequestMetadata,
  ) {
    return this.orders.markArrived(user.userId, params.id, location, request);
  }

  @Post(':id/start')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Bắt đầu thực hiện dịch vụ' })
  @ApiStandardOk({
    description: 'Chuyển ARRIVED sang IN_PROGRESS.',
    data: { id: 'order-uuid', status: 'IN_PROGRESS' },
  })
  @ApiAuthenticationErrors()
  @ApiConflictError('Đơn không ở trạng thái đã đến nơi.')
  start(
    @CurrentUser() user: AuthenticatedUser,
    @Param() params: OrderParamDto,
    @CurrentRequestMetadata() request: RequestMetadata,
  ) {
    return this.orders.start(user.userId, params.id, request);
  }

  @Post(':id/work/pause')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({
    summary: 'Tạm dừng đồng hồ làm việc khi đang thực hiện dịch vụ',
  })
  @ApiStandardOk({
    description: 'Giữ trạng thái IN_PROGRESS và ghi nhận workPausedAt.',
    data: { id: 'order-uuid', status: 'IN_PROGRESS' },
  })
  @ApiAuthenticationErrors()
  @ApiConflictError('Đơn chưa ở trạng thái đang làm việc hoặc đã tạm dừng.')
  pauseWork(
    @CurrentUser() user: AuthenticatedUser,
    @Param() params: OrderParamDto,
    @CurrentRequestMetadata() request: RequestMetadata,
  ) {
    return this.orders.pauseWork(user.userId, params.id, request);
  }

  @Post(':id/work/resume')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Tiếp tục đồng hồ làm việc sau khi tạm dừng' })
  @ApiStandardOk({
    description: 'Cộng dồn thời gian tạm dừng và xóa workPausedAt.',
    data: { id: 'order-uuid', status: 'IN_PROGRESS' },
  })
  @ApiAuthenticationErrors()
  @ApiConflictError('Đơn chưa tạm dừng hoặc không ở trạng thái đang làm việc.')
  resumeWork(
    @CurrentUser() user: AuthenticatedUser,
    @Param() params: OrderParamDto,
    @CurrentRequestMetadata() request: RequestMetadata,
  ) {
    return this.orders.resumeWork(user.userId, params.id, request);
  }

  @Post(':id/complete')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Xác nhận đã thu tiền mặt và hoàn thành đơn' })
  @ApiStandardOk({
    description: 'Hoàn thành đơn và trừ hoa hồng khỏi ví thợ.',
    message: 'Đơn đã hoàn thành và hoa hồng đã được trừ.',
    data: { id: 'order-uuid', status: 'COMPLETED' },
  })
  @ApiAuthenticationErrors()
  @ApiValidationError()
  @ApiConflictError('Đơn chưa ở trạng thái đang thực hiện.')
  complete(
    @CurrentUser() user: AuthenticatedUser,
    @Param() params: OrderParamDto,
    @Body() _dto: CompleteOrderDto,
    @CurrentRequestMetadata() request: RequestMetadata,
  ) {
    return this.orders.complete(user.userId, params.id, request);
  }

  @Post(':id/payment-dispute')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Báo đã làm xong nhưng chưa nhận đủ tiền mặt' })
  @ApiStandardOk({
    description: 'Đơn chuyển sang PAYMENT_DISPUTE; hoa hồng vẫn tạm giữ.',
    data: {
      id: 'order-uuid',
      status: 'PAYMENT_DISPUTE',
      totalAmount: 200000,
      currencyCode: 'VND',
      paymentDisputeReason: 'Khách chưa thanh toán đủ tiền mặt.',
      paymentDisputeOpenedAt: '2026-11-02T08:00:00.000Z',
      paymentDisputeDecidedAt: null,
      commissionHold: { amount: 30000, status: 'ACTIVE' },
    },
  })
  @ApiAuthenticationErrors()
  @ApiValidationError()
  @ApiConflictError(
    'Đơn chưa đang thực hiện, thiếu ảnh AFTER_WORK hoặc đang chờ hủy.',
  )
  openPaymentDispute(
    @CurrentUser() user: AuthenticatedUser,
    @Param() params: OrderParamDto,
    @Body() dto: OpenPaymentDisputeDto,
    @CurrentRequestMetadata() request: RequestMetadata,
  ) {
    return this.paymentDisputes.open(
      user.userId,
      params.id,
      dto.reason,
      request,
    );
  }
}
