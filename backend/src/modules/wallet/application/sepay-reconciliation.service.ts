import { Injectable, Logger } from '@nestjs/common';
import { Cron } from '@nestjs/schedule';
import { Prisma, type WalletTopUpRequest } from '@prisma/client';
import { SePayPaymentGateway } from '../../../infrastructure/payment/sepay-payment.gateway';
import { PrismaService } from '../../../infrastructure/persistence/postgres/prisma.service';
import { recordPaymentEvent } from './top-up-review';
import {
  SEPAY_REVIEW_RESULT_CODE,
  WalletTopUpSettlementService,
} from './wallet-top-up-settlement.service';

type Candidate = Pick<
  WalletTopUpRequest,
  'id' | 'orderId' | 'amount' | 'checkoutData' | 'expiresAt'
>;
type ClaimedCandidate = Candidate & {
  nextReconcileAt: Date;
  reconcileFailures: number;
};
const BATCH_SIZE = 20;
const PARALLEL_REQUESTS = 4;
const LEASE_SECONDS = 120;
const MINUTE = 60_000;
const DAY = 24 * 60 * MINUTE;

// Older unpaid invoices remain discoverable instead of disappearing after a
// fixed cutoff. The cadence is lower for old/expired invoices.
export function reconciliationDelay(
  expiresAt: Date,
  failures: number,
  now = Date.now(),
): number {
  if (failures > 0)
    return Math.min(30 * MINUTE, 30_000 * 2 ** Math.min(failures - 1, 6));
  const elapsed = now - expiresAt.getTime();
  if (elapsed < 0) return 30_000;
  if (elapsed < DAY) return 5 * MINUTE;
  if (elapsed < 7 * DAY) return 60 * MINUTE;
  if (elapsed < 30 * DAY) return DAY;
  return 7 * DAY;
}

function object(value: unknown): Record<string, unknown> | null {
  return value && typeof value === 'object' && !Array.isArray(value)
    ? (value as Record<string, unknown>)
    : null;
}
function exactAmount(value: unknown, amount: number): boolean {
  return (
    (typeof value === 'string' || typeof value === 'number') &&
    /^\d+(?:\.0{1,2})?$/.test(String(value)) &&
    Number(value) === amount
  );
}
function transactionId(value: unknown): string | undefined {
  if (typeof value !== 'string' && typeof value !== 'number') return;
  const id = String(value);
  return id.length > 0 && id.length <= 100 && id.trim() === id ? id : undefined;
}

@Injectable()
export class SePayReconciliationService {
  private readonly logger = new Logger(SePayReconciliationService.name);

  constructor(
    private readonly prisma: PrismaService,
    private readonly sepay: SePayPaymentGateway,
    private readonly settlement: WalletTopUpSettlementService,
  ) {}

  @Cron('*/15 * * * * *', {
    name: 'reconcile-sepay-top-ups',
    waitForCompletion: true,
  })
  async scan(): Promise<void> {
    if (!this.sepay.isEnabled()) return;
    // Claim and lease jobs atomically. A crashed worker leaves a durable
    // deadline; another worker can reclaim it after the lease expires.
    const candidates = await this.prisma.$queryRaw<
      ClaimedCandidate[]
    >(Prisma.sql`
      WITH due AS (
        SELECT "id"
        FROM "wallet_top_up_requests"
        WHERE "provider" = 'SEPAY'
          AND "status" IN ('CREATED', 'PENDING_PAYMENT', 'EXPIRED', 'FAILED')
          AND "resultCode" IS DISTINCT FROM ${SEPAY_REVIEW_RESULT_CODE}
          AND "nextReconcileAt" <= CURRENT_TIMESTAMP
        ORDER BY "nextReconcileAt", "id"
        LIMIT ${BATCH_SIZE}
        FOR UPDATE SKIP LOCKED
      )
      UPDATE "wallet_top_up_requests" AS t
      SET "nextReconcileAt" = CURRENT_TIMESTAMP + ${LEASE_SECONDS} * INTERVAL '1 second'
      FROM due WHERE t."id" = due."id"
      RETURNING t."id", t."orderId", t."amount", t."checkoutData", t."expiresAt",
                t."nextReconcileAt", t."reconcileFailures"
    `);
    // No locks are held during remote I/O. The settlement transaction is the
    // shared exactly-once boundary, including when a late IPN races this scan.
    for (let i = 0; i < candidates.length; i += PARALLEL_REQUESTS) {
      const group = candidates.slice(i, i + PARALLEL_REQUESTS);
      const results = await Promise.allSettled(
        group.map((row) => this.runClaim(row)),
      );
      if (results.every((result) => result.status === 'rejected')) {
        this.logger.warn(
          'SePay reconciliation batch unavailable; remaining claims will retry after their lease.',
        );
        return;
      }
    }
  }

  private async runClaim(row: ClaimedCandidate): Promise<void> {
    let failures = 0;
    let delay: number;
    let error: unknown;
    try {
      const outcome = await this.reconcile(row);
      delay =
        outcome === 'environment' ? DAY : reconciliationDelay(row.expiresAt, 0);
    } catch (err) {
      error = err;
      failures = Math.min(row.reconcileFailures + 1, 20);
      delay = reconciliationDelay(row.expiresAt, failures);
    }
    // Compare the original lease: a late worker must not overwrite a newer
    // claim or a successful IPN. Settled/review rows are never rescheduled.
    await this.prisma.walletTopUpRequest.updateMany({
      where: {
        id: row.id,
        nextReconcileAt: row.nextReconcileAt,
        status: { in: ['CREATED', 'PENDING_PAYMENT', 'EXPIRED', 'FAILED'] },
        OR: [
          { resultCode: null },
          { resultCode: { not: SEPAY_REVIEW_RESULT_CODE } },
        ],
      },
      data: {
        nextReconcileAt: new Date(Date.now() + delay),
        reconcileFailures: failures,
      },
    });
    if (error) {
      // No customer payload or credentials in logs.
      this.logger.warn(
        'SePay order reconciliation will retry after an upstream or database failure.',
      );
      throw error;
    }
  }

  async reconcile(row: Candidate): Promise<'environment' | 'checked'> {
    if (!this.sepay.isCheckoutForCurrentEnvironment(row.checkoutData))
      return 'environment';
    const response = await this.sepay.getOrderDetail(row.orderId);
    if (response === null) return 'checked';
    const order = object(object(response)?.data);
    if (!order || typeof order.order_status !== 'string') {
      throw new Error('Invalid SePay order detail response');
    }
    if (order.order_status !== 'CAPTURED') return 'checked';
    const transactions = Array.isArray(order.transactions)
      ? order.transactions
          .map(object)
          .filter((tx): tx is Record<string, unknown> => tx !== null)
      : [];
    const approved = transactions.filter(
      (tx) =>
        tx.transaction_status === 'APPROVED' &&
        ['PAYMENT', 'CAPTURE'].includes(String(tx.transaction_type)),
    );
    const payment = approved[0];
    const id =
      transactionId(payment?.id) ?? transactionId(payment?.transaction_id);
    if (
      order.order_invoice_number !== row.orderId ||
      !exactAmount(order.order_amount, row.amount) ||
      order.order_currency !== 'VND' ||
      approved.length !== 1 ||
      !payment ||
      !id ||
      !exactAmount(payment.transaction_amount, row.amount) ||
      payment.transaction_currency !== 'VND' ||
      !['BANK_TRANSFER', 'NAPAS_BANK_TRANSFER'].includes(
        String(payment.payment_method),
      ) ||
      transactions.some(
        (tx) =>
          ['VOID', 'REFUND'].includes(String(tx.transaction_type)) &&
          tx.transaction_status === 'APPROVED',
      )
    ) {
      await recordPaymentEvent(
        this.prisma,
        row.id,
        id ?? 'unresolved',
        'RECONCILIATION_MISMATCH',
        true,
        row.amount,
      );
      return 'checked';
    }
    const alternate = transactionId(payment.transaction_id);
    await this.settlement.succeed({
      topUpId: row.id,
      externalTransactionId: id,
      ...(alternate && alternate !== id
        ? { alternateTransactionId: alternate }
        : {}),
      resultMessage: 'SePay payment verified by reconciliation.',
    });
    return 'checked';
  }
}
