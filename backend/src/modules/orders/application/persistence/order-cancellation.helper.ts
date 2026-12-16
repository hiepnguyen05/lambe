import { Prisma, ServiceOrderStatus, WalletHoldStatus } from '@prisma/client';
import type { OrderWalletService } from '../payments/order-wallet.service';
import type { BookingCalendarService } from '../scheduling/booking-calendar.service';

export interface CancellableOrderRecord {
  id: string;
  status: ServiceOrderStatus;
  walletHold?: {
    id: string;
    walletId: string;
    amount: number;
    status: WalletHoldStatus;
  } | null;
}

export async function cancelAndReleaseOrder(
  tx: Prisma.TransactionClient,
  deps: {
    wallet: Pick<OrderWalletService, 'release'>;
    calendar: Pick<BookingCalendarService, 'release'>;
  },
  params: {
    order: CancellableOrderRecord;
    reason: string | null | undefined;
    walletReason?: string;
    actorUserId?: string | null;
    onlyIfActiveHold?: boolean;
    resolveOpenAlerts?: boolean;
    alertResolutionNote?: string;
  },
): Promise<void> {
  const {
    order,
    reason,
    walletReason = reason ?? 'ORDER_CANCELLED',
    actorUserId,
    onlyIfActiveHold = false,
    resolveOpenAlerts = true,
    alertResolutionNote = 'AUTO_ORDER_CANCELLED',
  } = params;

  if (
    !onlyIfActiveHold ||
    order.walletHold?.status === WalletHoldStatus.ACTIVE
  ) {
    await deps.wallet.release(tx, order as never, walletReason);
  }
  await deps.calendar.release(tx, order.id);
  await tx.voucherRedemption.updateMany({
    where: { orderId: order.id, status: 'RESERVED' },
    data: { status: 'RELEASED' },
  });
  await tx.serviceOrder.update({
    where: { id: order.id },
    data: {
      status: ServiceOrderStatus.CANCELLED,
      cancelledAt: new Date(),
      statusHistory: {
        create: {
          fromStatus: order.status,
          toStatus: ServiceOrderStatus.CANCELLED,
          ...(actorUserId !== undefined ? { actorUserId } : {}),
          reason: reason ?? undefined,
        },
      },
    },
  });
  if (resolveOpenAlerts) {
    await tx.orderOperationalAlert.updateMany({
      where: { orderId: order.id, status: { in: ['OPEN', 'ACKNOWLEDGED'] } },
      data: {
        status: 'RESOLVED',
        resolvedAt: new Date(),
        resolutionNote: alertResolutionNote,
      },
    });
  }
}
