import { Injectable, Logger, OnModuleInit, Optional } from '@nestjs/common';
import { Interval } from '@nestjs/schedule';
import { Prisma } from '@prisma/client';
import {
  currentRequestId,
  runWithRequestId,
} from '../../../../common/http/request-context';
import { ObservabilityMetrics } from '../../../../infrastructure/observability/observability-metrics.service';
import { PrismaService } from '../../../../infrastructure/persistence/postgres/prisma.service';
import { RedisCacheService } from '../../../../infrastructure/cache/redis-cache.service';
import { OrderPushRelayService } from '../../../push/application/order-push-relay.service';

@Injectable()
export class OrderNotificationRelayService implements OnModuleInit {
  private readonly logger = new Logger(OrderNotificationRelayService.name);
  private running = false;

  constructor(
    private readonly prisma: PrismaService,
    private readonly cache: RedisCacheService,
    @Optional() private readonly metrics?: ObservabilityMetrics,
    @Optional() private readonly pushRelay?: OrderPushRelayService,
  ) {}

  onModuleInit() {
    void this.tick();
  }

  @Interval(1_000)
  tick() {
    return this.publishNew();
  }

  async publishNow(
    userId: string,
    notificationId?: string,
    orderId?: string,
  ): Promise<void> {
    if (this.cache.getStatus() === 'up') {
      try {
        await this.cache.publishOrderNotification(userId);
        if (orderId)
          this.logger.debug({
            event: 'booking.published',
            orderId,
            at: Date.now(),
          });
        if (notificationId) {
          await this.prisma.orderNotification.updateMany({
            where: { id: notificationId, publishedAt: null },
            data: { publishedAt: new Date() },
          });
        }
      } catch {
        // Fall back to the 1s interval relay if immediate publish fails.
      }
    }
    void this.pushRelay?.enqueueAndDeliverNow();
  }

  private async publishNew() {
    if (this.running || this.cache.getStatus() !== 'up') return;
    this.running = true;
    return runWithRequestId(undefined, async () => {
      const counts = { published: 0, errors: 0 };
      try {
        const published = await this.prisma.$transaction(async (tx) => {
          const rows = await tx.$queryRaw<
            Array<{ id: string; userId: string }>
          >(Prisma.sql`
            SELECT "id", "userId"
            FROM "order_notifications"
            WHERE "publishedAt" IS NULL
            ORDER BY "createdAt" ASC, "id" ASC
            LIMIT 100
            FOR UPDATE SKIP LOCKED
          `);
          let batchCount = 0;
          for (const row of rows) {
            await this.cache.publishOrderNotification(row.userId);
            await tx.orderNotification.updateMany({
              where: { id: row.id, publishedAt: null },
              data: { publishedAt: new Date() },
            });
            batchCount++;
          }
          return batchCount;
        });
        counts.published = published;
      } catch {
        counts.errors++;
      } finally {
        this.running = false;
        this.metrics?.recordWorkerRun(
          'order-notice-relay',
          counts.errors ? 'error' : 'ok',
        );
        const summary = {
          event: 'order-notice-relay.poll',
          requestId: currentRequestId(),
          counts,
        };
        if (counts.errors) this.logger.warn(summary);
        else if (counts.published) this.logger.log(summary);
      }
    });
  }
}
