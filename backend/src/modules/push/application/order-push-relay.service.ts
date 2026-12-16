import { Injectable, Logger } from '@nestjs/common';
import { Interval } from '@nestjs/schedule';
import { PrismaService } from '../../../infrastructure/persistence/postgres/prisma.service';
import { PushOutboxService } from './push-outbox.service';
import {
  canReceiveOrderPush,
  orderPushAudienceSelect,
} from '../../orders/application/notifications/order-notification-recipient.policy';

@Injectable()
export class OrderPushRelayService {
  private readonly logger = new Logger(OrderPushRelayService.name);
  private processing = false;
  private rerunRequested = false;

  constructor(
    private readonly prisma: PrismaService,
    private readonly outbox: PushOutboxService,
  ) {}

  async enqueueAndDeliverNow(): Promise<void> {
    await this.enqueuePending();
    await this.outbox.deliverPending();
  }

  @Interval(2_000)
  async enqueuePending(): Promise<void> {
    if (this.processing) {
      this.rerunRequested = true;
      return;
    }
    this.processing = true;
    try {
      do {
        this.rerunRequested = false;
        const rows = await this.prisma.orderNotification.findMany({
          where: { pushQueuedAt: null },
          select: {
            id: true,
            userId: true,
            orderId: true,
            event: true,
            order: { select: orderPushAudienceSelect },
          },
          orderBy: [{ createdAt: 'asc' }, { id: 'asc' }],
          take: 100,
        });
        if (!rows.length) continue;
        const eligible = rows
          .filter((row) =>
            canReceiveOrderPush(row.order, row.userId, row.event),
          )
          .map((row) => ({
            userId: row.userId,
            sourceId: row.id,
            event: row.event,
            entityType: 'ORDER' as const,
            entityId: row.orderId,
            recipientRole: (row.order.customerId === row.userId
              ? 'CUSTOMER'
              : 'PROVIDER') as 'CUSTOMER' | 'PROVIDER',
          }));
        const ids = rows.map((row) => row.id);
        await this.prisma.$transaction(async (tx) => {
          if (eligible.length) {
            await this.outbox.enqueueBatch(tx, eligible);
          }
          await tx.orderNotification.updateMany({
            where: { id: { in: ids }, pushQueuedAt: null },
            data: { pushQueuedAt: new Date() },
          });
        });
      } while (this.rerunRequested);
    } catch (error: unknown) {
      this.logger.warn(
        `Order push relay paused: ${error instanceof Error ? error.message : 'unknown'}`,
      );
    } finally {
      this.processing = false;
    }
  }
}
