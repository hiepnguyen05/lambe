import {
  Injectable,
  Logger,
  NotFoundException,
  Optional,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { Interval } from '@nestjs/schedule';
import { Prisma, type PushOutbox } from '@prisma/client';
import { getMessaging } from 'firebase-admin/messaging';
import {
  currentRequestId,
  runWithRequestId,
} from '../../../common/http/request-context';
import { ObservabilityMetrics } from '../../../infrastructure/observability/observability-metrics.service';
import { FirebaseIdentityService } from '../../../infrastructure/firebase/firebase-identity.service';
import { PrismaService } from '../../../infrastructure/persistence/postgres/prisma.service';
import { pushContent } from './push-content';
import { findAccessibleChat } from '../../chat/application/chat.helpers';
import {
  canReceiveOrderPush,
  orderPushAudienceSelect,
} from '../../orders/application/notifications/order-notification-recipient.policy';
import { canReceiveProviderNotification } from '../../provider-notifications/application/provider-notification-push.policy';

const MAX_ATTEMPTS = 8;
const DELIVER_BATCH_SIZE = 20;
const DELIVER_CONCURRENCY = 8;

export interface PushEnqueueInput {
  userId: string;
  sourceId: string;
  event: string;
  entityType:
    | 'ORDER'
    | 'CHAT'
    | 'APPLICATION'
    | 'SERVICE_CHANGE'
    | 'FEED_NOTICE'
    | 'PROVIDER_NOTIFICATION';
  entityId: string;
  recipientRole: 'CUSTOMER' | 'PROVIDER' | 'PROVIDER_OWNER';
}

@Injectable()
export class PushOutboxService {
  private readonly logger = new Logger(PushOutboxService.name);
  private processing = false;

  constructor(
    private readonly prisma: PrismaService,
    private readonly firebase: FirebaseIdentityService,
    private readonly config: ConfigService,
    @Optional() private readonly metrics?: ObservabilityMetrics,
  ) {}

  async enqueue(
    tx: Prisma.TransactionClient,
    input: PushEnqueueInput,
  ): Promise<void> {
    await this.enqueueBatch(tx, [input]);
  }

  async enqueueBatch(
    tx: Prisma.TransactionClient,
    inputs: readonly PushEnqueueInput[],
  ): Promise<void> {
    if (!inputs.length) return;
    const uniqueUserIds = Array.from(new Set(inputs.map((i) => i.userId)));
    const devices = await tx.userPushDevice.findMany({
      where: {
        userId:
          uniqueUserIds.length === 1 ? uniqueUserIds[0] : { in: uniqueUserIds },
        revokedAt: null,
        user: { status: 'ACTIVE' },
      },
      orderBy: { lastSeenAt: 'desc' },
      ...(uniqueUserIds.length === 1 ? { take: 20 } : {}),
      select: { id: true, userId: true },
    });
    if (!devices.length) return;

    const devicesByUser = new Map<string, string[]>();
    for (const device of devices) {
      const ownerId =
        device.userId ??
        (uniqueUserIds.length === 1 ? uniqueUserIds[0] : undefined);
      if (!ownerId) continue;
      const list = devicesByUser.get(ownerId) ?? [];
      if (list.length < 20) {
        list.push(device.id);
        devicesByUser.set(ownerId, list);
      }
    }

    const data: Prisma.PushOutboxCreateManyInput[] = [];
    for (const input of inputs) {
      const userDevices = devicesByUser.get(input.userId);
      if (!userDevices?.length) continue;
      for (const deviceId of userDevices) {
        data.push({
          userId: input.userId,
          deviceId,
          deduplicationKey: `${input.entityType}:${input.sourceId}:${deviceId}`,
          event: input.event,
          entityType: input.entityType,
          entityId: input.entityId,
          sourceId: input.sourceId,
          recipientRole: input.recipientRole,
        });
      }
    }
    if (!data.length) return;
    await tx.pushOutbox.createMany({
      data,
      skipDuplicates: true,
    });
  }

  @Interval(5_000)
  async deliverPending(): Promise<void> {
    if (
      this.processing ||
      this.config.get<boolean>('firebase.enabled') !== true
    )
      return;
    this.processing = true;
    return runWithRequestId(undefined, async () => {
      const counts = { sent: 0, retry: 0, invalid: 0, failed: 0, errors: 0 };
      try {
        const rows = await this.prisma.$queryRaw<PushOutbox[]>(Prisma.sql`
          WITH candidate AS (
            SELECT "id" FROM "push_outbox"
            WHERE "sentAt" IS NULL AND "failedAt" IS NULL AND "availableAt" <= NOW()
              AND ("lockedUntil" IS NULL OR "lockedUntil" < NOW())
            ORDER BY "availableAt", "id" FOR UPDATE SKIP LOCKED LIMIT ${DELIVER_BATCH_SIZE}
          )
          UPDATE "push_outbox" AS push
          SET "lockedUntil" = NOW() + INTERVAL '2 minutes', "attempts" = push."attempts" + 1
          FROM candidate WHERE push."id" = candidate."id" RETURNING push.*
        `);
        for (let i = 0; i < rows.length; i += DELIVER_CONCURRENCY) {
          const chunk = rows.slice(i, i + DELIVER_CONCURRENCY);
          const outcomes = await Promise.allSettled(
            chunk.map((row) =>
              this.deliver(row).catch((error: unknown) => {
                this.metrics?.recordEvent('push', 'delivery-error');
                throw error;
              }),
            ),
          );
          for (const outcome of outcomes) {
            if (outcome.status === 'fulfilled') {
              counts[outcome.value]++;
              this.metrics?.recordPushOutcome(
                outcome.value === 'invalid' ? 'token-invalid' : outcome.value,
              );
            } else {
              counts.errors++;
            }
          }
        }
      } catch {
        counts.errors++;
      } finally {
        this.processing = false;
        this.metrics?.recordWorkerRun('push', counts.errors ? 'error' : 'ok');
        const summary = {
          event: 'push.poll',
          requestId: currentRequestId(),
          counts,
        };
        if (counts.errors) this.logger.warn(summary);
        else if (counts.sent || counts.retry || counts.invalid || counts.failed)
          this.logger.log(summary);
      }
    });
  }

  private async deliver(
    row: PushOutbox,
  ): Promise<'sent' | 'retry' | 'invalid' | 'failed'> {
    const lease = {
      id: row.id,
      attempts: row.attempts,
      lockedUntil: row.lockedUntil,
      sentAt: null,
      failedAt: null,
    };
    const fail = async (): Promise<'failed'> => {
      await this.prisma.pushOutbox.updateMany({
        where: lease,
        data: { failedAt: new Date(), lockedUntil: null },
      });
      return 'failed';
    };
    const device = await this.prisma.userPushDevice.findFirst({
      where: {
        id: row.deviceId,
        userId: row.userId,
        revokedAt: null,
        user: { status: 'ACTIVE' },
      },
      select: { token: true, sessionId: true },
    });
    const session = device
      ? await this.prisma.userSession.findFirst({
          where: {
            id: device.sessionId,
            userId: row.userId,
            revokedAt: null,
            expiresAt: { gt: new Date() },
          },
          select: { id: true },
        })
      : null;
    if (!device || !session) {
      return fail();
    }
    try {
      if (row.entityType === 'FEED_NOTICE') {
        return await fail();
      }
      const order =
        row.entityType === 'ORDER'
          ? await this.prisma.serviceOrder.findUnique({
              where: { id: row.entityId },
              select: orderPushAudienceSelect,
            })
          : null;
      if (
        row.entityType === 'ORDER' &&
        !canReceiveOrderPush(order, row.userId, row.event)
      ) {
        return await fail();
      }
      const incomingOrder =
        order &&
        row.event === 'ORDER_REQUESTED' &&
        row.recipientRole === 'PROVIDER';
      if (row.entityType === 'CHAT') {
        try {
          await findAccessibleChat(this.prisma, row.entityId, row.userId);
        } catch (error) {
          if (!(error instanceof NotFoundException)) throw error;
          return await fail();
        }
      }
      if (
        row.entityType === 'PROVIDER_NOTIFICATION' &&
        !(await canReceiveProviderNotification(
          this.prisma,
          row.entityId,
          row.userId,
          this.config.get<number>('provider.minReceivingBalanceAmount', 50_000),
        ))
      ) {
        return await fail();
      }
      const app = await this.firebase.getFirebaseApp();
      const content = pushContent(row.event);
      const messaging = getMessaging(app);
      try {
        let timer: ReturnType<typeof setTimeout> | undefined;
        await Promise.race([
          messaging.send({
            token: device.token,
            notification: content,
            ...(incomingOrder
              ? {
                  android: {
                    priority: 'high' as const,
                    ttl: Math.max(
                      0,
                      order.providerResponseDeadlineAt.getTime() - Date.now(),
                    ),
                    notification: {
                      channelId: 'lambe_provider_new_orders_v1',
                      priority: 'max' as const,
                      sound: 'default',
                      vibrateTimingsMillis: [
                        0, 700, 250, 700, 250, 700, 250, 1000,
                      ],
                    },
                  },
                  apns: {
                    headers: {
                      'apns-priority': '10',
                      'apns-expiration': String(
                        Math.floor(
                          order.providerResponseDeadlineAt.getTime() / 1000,
                        ),
                      ),
                    },
                    payload: { aps: { sound: 'default' } },
                  },
                }
              : {}),
            data: {
              notificationId: row.sourceId ?? row.id,
              event: row.event,
              entityType: row.entityType,
              entityId: row.entityId,
              recipientRole: row.recipientRole,
              deepLink: this.deepLink(row),
            },
          }),
          new Promise<never>((_, reject) => {
            timer = setTimeout(
              () => reject(new Error('FCM send timeout')),
              15_000,
            );
            timer.unref?.();
          }),
        ]).finally(() => {
          if (timer) clearTimeout(timer);
        });
        this.metrics?.recordFirebaseResult('ok');
      } catch (error) {
        this.metrics?.recordFirebaseResult('error');
        throw error;
      }
      await this.prisma.pushOutbox.updateMany({
        where: lease,
        data: { sentAt: new Date(), lockedUntil: null },
      });
      return 'sent';
    } catch (error: unknown) {
      const code =
        typeof error === 'object' && error !== null && 'code' in error
          ? String(error.code)
          : '';
      const invalid =
        code === 'messaging/registration-token-not-registered' ||
        code === 'messaging/invalid-registration-token';
      if (invalid) {
        await this.prisma.$transaction(async (tx) => {
          await tx.userPushDevice.updateMany({
            where: {
              id: row.deviceId,
              userId: row.userId,
              token: device.token,
              revokedAt: null,
            },
            data: { revokedAt: new Date() },
          });
          await tx.pushOutbox.updateMany({
            where: lease,
            data: { failedAt: new Date(), lockedUntil: null },
          });
        });
        return 'invalid';
      }
      const permanent =
        code === 'messaging/mismatched-credential' ||
        code === 'messaging/invalid-argument';
      const exhausted = permanent || row.attempts >= MAX_ATTEMPTS;
      await this.prisma.pushOutbox.updateMany({
        where: lease,
        data: {
          lockedUntil: null,
          failedAt: exhausted ? new Date() : null,
          availableAt: new Date(
            Date.now() + Math.min(3600, 15 * 2 ** (row.attempts - 1)) * 1000,
          ),
        },
      });
      return exhausted ? 'failed' : 'retry';
    }
  }

  private deepLink(row: PushOutbox): string {
    if (row.entityType === 'PROVIDER_NOTIFICATION')
      return `/provider/notifications/${row.entityId}`;
    if (row.entityType === 'CHAT')
      return `/chat/room?conversationId=${row.entityId}`;
    if (row.entityType === 'APPLICATION') return '/partner/status';
    if (row.entityType === 'SERVICE_CHANGE') return '/provider/account';
    return row.recipientRole === 'PROVIDER'
      ? `/provider/orders/${row.entityId}`
      : `/appointments/${row.entityId}`;
  }
}
