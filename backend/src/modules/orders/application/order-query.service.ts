import {
  BadRequestException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { Prisma, ServiceOrderStatus } from '@prisma/client';
import { PrismaService } from '../../../infrastructure/persistence/postgres/prisma.service';
import type { IncomingOrdersQueryDto, OrderQueryDto } from '../dto/order.dto';
import { scheduledOrderOverdueAt } from '../domain/order-time.policy';
import { providerOrderReadWhere } from './persistence/order-actor.policy';
import {
  orderListInclude,
  orderViewInclude,
  pendingOrderInclude,
  presentForCustomer,
  presentForProvider,
  providerOrderListInclude,
  providerOrderViewInclude,
} from './persistence/order.presenter';

@Injectable()
export class OrderQueryService {
  constructor(private readonly prisma: PrismaService) {}

  async findMine(customerId: string, query: OrderQueryDto) {
    const limit = query.limit ?? 50;
    const cursor = await this.resolveCursor(query.cursor, { customerId });
    const orders = await this.prisma.serviceOrder.findMany({
      where: {
        customerId,
        status: query.status,
        ...(cursor
          ? {
              OR: [
                { createdAt: { lt: cursor.createdAt } },
                { createdAt: cursor.createdAt, id: { lt: cursor.id } },
              ],
            }
          : {}),
      },
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
      take: limit + 1,
      include: orderListInclude,
    });
    const page = orders.slice(0, limit);
    return {
      success: true,
      data: page.map((item) => presentForCustomer(item)),
      meta: { nextCursor: orders.length > limit ? page.at(-1)?.id : null },
    };
  }

  async findMineById(customerId: string, id: string) {
    const order = await this.prisma.serviceOrder.findFirst({
      where: { id, customerId },
      include: orderViewInclude,
    });
    if (!order) throw new NotFoundException('Không tìm thấy đơn dịch vụ.');
    return { success: true, data: presentForCustomer(order) };
  }

  async findProviderOrders(userId: string, query: OrderQueryDto) {
    const scope = providerOrderReadWhere(userId);
    const limit = query.limit ?? 50;
    const cursor = await this.resolveCursor(query.cursor, scope);
    const orders = await this.prisma.serviceOrder.findMany({
      where: {
        ...scope,
        status: query.status,
        ...(cursor
          ? {
              AND: [
                {
                  OR: [
                    { createdAt: { lt: cursor.createdAt } },
                    { createdAt: cursor.createdAt, id: { lt: cursor.id } },
                  ],
                },
              ],
            }
          : {}),
      },
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
      take: limit + 1,
      include:
        query.status === ServiceOrderStatus.PENDING_PROVIDER
          ? pendingOrderInclude
          : providerOrderListInclude,
    });
    const page = orders.slice(0, limit);
    return {
      success: true,
      data: page.map((item) => presentForProvider(item)),
      meta: { nextCursor: orders.length > limit ? page.at(-1)?.id : null },
    };
  }

  async findIncomingOrders(userId: string, query: IncomingOrdersQueryDto) {
    const limit = query.orderId ? 1 : 10;
    const rows = await this.prisma.serviceOrder.findMany({
      where: {
        ...providerOrderReadWhere(userId),
        id: query.orderId ?? (query.cursor ? { gt: query.cursor } : undefined),
        status: 'PENDING_PROVIDER',
        providerResponseDeadlineAt: { gt: new Date() },
      },
      orderBy: { id: 'asc' },
      take: query.orderId ? 1 : limit + 1,
      select: {
        id: true,
        bookingType: true,
        serviceName: true,
        items: {
          select: {
            serviceName: true,
            priceAmount: true,
            durationMinutes: true,
          },
        },
        totalAmount: true,
        commissionAmount: true,
        platformFundedAmount: true,
        durationMinutes: true,
        scheduledAt: true,
        expectedStartAt: true,
        expectedEndAt: true,
        addressWardName: true,
        addressDistrictName: true,
        addressProvinceName: true,
        travelDistanceKm: true,
        providerResponseDeadlineAt: true,
        customer: { select: { fullName: true } },
      },
    });
    const data = rows.slice(0, limit);
    return {
      success: true,
      data,
      meta: { nextCursor: rows.length > limit ? data.at(-1)?.id : null },
    };
  }

  async findUpcomingProviderOrders(userId: string) {
    const data = await this.prisma.serviceOrder.findMany({
      where: {
        ...providerOrderReadWhere(userId),
        status: ServiceOrderStatus.ACCEPTED,
      },
      orderBy: [{ expectedStartAt: 'asc' }, { id: 'asc' }],
      take: 5,
      select: {
        id: true,
        bookingType: true,
        status: true,
        scheduledAt: true,
        expectedStartAt: true,
        serviceName: true,
        addressLine: true,
        addressLabel: true,
        contactName: true,
        contactPhone: true,
        totalAmount: true,
        travelDistanceKm: true,
        customer: {
          select: { id: true, fullName: true, avatarUrl: true, phone: true },
        },
      },
    });
    return {
      success: true,
      data: data.map((order) => ({
        ...order,
        scheduleOverdueAt: scheduledOrderOverdueAt(order),
      })),
    };
  }

  async findProviderOrder(userId: string, id: string) {
    const order = await this.prisma.serviceOrder.findFirst({
      where: { id, ...providerOrderReadWhere(userId) },
      include: providerOrderViewInclude,
    });
    if (!order) throw new NotFoundException('Không tìm thấy đơn dịch vụ.');
    return { success: true, data: presentForProvider(order) };
  }

  private async resolveCursor(
    cursorId: string | undefined,
    scope: Prisma.ServiceOrderWhereInput,
  ) {
    if (!cursorId) return null;
    const cursor = await this.prisma.serviceOrder.findFirst({
      where: { id: cursorId, AND: [scope] },
      select: { id: true, createdAt: true },
    });
    if (!cursor) throw new BadRequestException('Cursor không hợp lệ.');
    return cursor;
  }
}
