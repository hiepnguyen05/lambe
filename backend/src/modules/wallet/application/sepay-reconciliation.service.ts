import {
  BadRequestException,
  Injectable,
  Logger,
  NotFoundException,
} from '@nestjs/common';
import { Cron } from '@nestjs/schedule';
import { Prisma, type WalletTopUpRequest } from '@prisma/client';
import {
  isSePayBankTransferMethod,
  SePayPaymentGateway,
} from '../../../infrastructure/payment/sepay-payment.gateway';
import { PrismaService } from '../../../infrastructure/persistence/postgres/prisma.service';
import { recordPaymentEvent } from './top-up-review';
import {
  SEPAY_REVIEW_RESULT_CODE,
  WalletTopUpSettlementService,
  type SettlementOutcome,
} from './wallet-top-up-settlement.service';

type Candidate = Pick<
  WalletTopUpRequest,
  'id' | 'orderId' | 'amount' | 'checkoutData' | 'expiresAt'
>;
type ClaimedCandidate = Candidate & {
  nextReconcileAt: Date;
  reconcileLeaseUntil: Date;
  reconcileFailures: number;
};
export type ReconcileOutcome = 'environment' | 'not_paid' | SettlementOutcome;
export const RECONCILE_COOLDOWN_MS = 30_000;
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
          AND ("resultCode" IS DISTINCT FROM ${SEPAY_REVIEW_RESULT_CODE} OR "lastReconcileOutcome" IN ('queued','unavailable'))
          AND "nextReconcileAt" <= CURRENT_TIMESTAMP
          AND ("reconcileLeaseUntil" IS NULL OR "reconcileLeaseUntil" <= CURRENT_TIMESTAMP)
        ORDER BY "nextReconcileAt", "id"
        LIMIT ${BATCH_SIZE}
        FOR UPDATE SKIP LOCKED
      )
      UPDATE "wallet_top_up_requests" AS t
      SET "reconcileLeaseUntil" = CURRENT_TIMESTAMP + ${LEASE_SECONDS} * INTERVAL '1 second'
      FROM due WHERE t."id" = due."id"
      RETURNING t."id", t."orderId", t."amount", t."checkoutData", t."expiresAt",
                t."nextReconcileAt", t."reconcileLeaseUntil", t."reconcileFailures"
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
    let outcome: ReconcileOutcome | 'unavailable' = 'unavailable';
    try {
      outcome = await this.reconcile(row);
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
        reconcileLeaseUntil: row.reconcileLeaseUntil,
        status: { in: ['CREATED', 'PENDING_PAYMENT', 'EXPIRED', 'FAILED'] },
      },
      data: {
        // A review result stops automatic retries until another explicit request.
        nextReconcileAt:
          outcome === 'review_required' ? null : new Date(Date.now() + delay),
        reconcileLeaseUntil: null,
        lastReconciledAt: new Date(),
        lastReconcileOutcome: outcome,
        reconcileFailures: failures,
      },
    });
    if (error) {
      // No customer payload or credentials in logs.
      this.logger.warn(
        'SePay order reconciliation will retry after an upstream or database failure.',
      );
      throw error instanceof Error
        ? error
        : new Error('SePay reconciliation failed', { cause: error });
    }
  }

  async requestCheck(id: string, allowReview = false) {
    if (!this.sepay.isEnabled())
      throw new BadRequestException('SePay hiện chưa khả dụng.');
    const now = new Date();
    const cutoff = new Date(now.getTime() - RECONCILE_COOLDOWN_MS);
    const changed = await this.prisma.walletTopUpRequest.updateMany({
      where: {
        id,
        provider: 'SEPAY',
        status: { not: 'SUCCEEDED' },
        AND: [
          {
            OR: [
              { reconcileLeaseUntil: null },
              { reconcileLeaseUntil: { lte: now } },
            ],
          },
          {
            OR: [
              { lastReconcileRequestedAt: null },
              { lastReconcileRequestedAt: { lte: cutoff } },
            ],
          },
          ...(allowReview
            ? []
            : [
                {
                  OR: [
                    { resultCode: null },
                    { resultCode: { not: SEPAY_REVIEW_RESULT_CODE } },
                  ],
                },
              ]),
        ],
      },
      data: {
        nextReconcileAt: now,
        lastReconcileRequestedAt: now,
        lastReconcileOutcome: 'queued',
      },
    });
    const row = await this.prisma.walletTopUpRequest.findUnique({
      where: { id },
    });
    if (!row) throw new NotFoundException('Không tìm thấy yêu cầu nạp tiền.');
    const retryAfterSeconds = Math.max(
      0,
      Math.ceil(
        ((row.lastReconcileRequestedAt?.getTime() ?? 0) +
          RECONCILE_COOLDOWN_MS -
          Date.now()) /
          1000,
      ),
    );
    const reconcileStatus =
      row.status === 'SUCCEEDED'
        ? 'CREDITED'
        : changed.count
          ? 'QUEUED'
          : row.resultCode === SEPAY_REVIEW_RESULT_CODE && !allowReview
            ? 'REVIEW_REQUIRED'
            : row.reconcileLeaseUntil && row.reconcileLeaseUntil > now
              ? 'IN_PROGRESS'
              : 'COOLDOWN';
    return { row, reconcileStatus, retryAfterSeconds };
  }

  async reconcile(
    row: Candidate,
    reviewIncidentId?: string,
  ): Promise<ReconcileOutcome> {
    if (!this.sepay.isCheckoutForCurrentEnvironment(row.checkoutData))
      return 'environment';
    const response = await this.sepay.getOrderDetail(row.orderId);
    if (response === null) return 'not_paid';
    const order = object(object(response)?.data);
    if (!order || typeof order.order_status !== 'string') {
      throw new Error('Invalid SePay order detail response');
    }
    if (order.order_status !== 'CAPTURED') return 'not_paid';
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
      !isSePayBankTransferMethod(payment.payment_method) ||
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
      return 'review_required';
    }
    const alternate = transactionId(payment.transaction_id);
    return this.settlement.succeed({
      topUpId: row.id,
      externalTransactionId: id,
      ...(alternate && alternate !== id
        ? { alternateTransactionId: alternate }
        : {}),
      resultMessage: 'SePay payment verified by reconciliation.',
      ...(reviewIncidentId ? { reviewIncidentId } : {}),
    });
  }

  async reconcileBalanceLimit(row: Candidate, incidentId: string) {
    if (!this.sepay.isEnabled())
      throw new BadRequestException('SePay is unavailable.');
    const now = new Date();
    const lease = new Date(now.getTime() + LEASE_SECONDS * 1000);
    const claimed = await this.prisma.walletTopUpRequest.updateMany({
      where: {
        id: row.id,
        provider: 'SEPAY',
        status: 'FAILED',
        resultCode: SEPAY_REVIEW_RESULT_CODE,
        OR: [
          { reconcileLeaseUntil: null },
          { reconcileLeaseUntil: { lte: now } },
        ],
      },
      data: { reconcileLeaseUntil: lease, lastReconcileRequestedAt: now },
    });
    if (!claimed.count) return 'IN_PROGRESS_OR_ALREADY_SETTLED';
    let outcome: ReconcileOutcome | 'unavailable' = 'unavailable';
    try {
      outcome = await this.reconcile(row, incidentId);
      return outcome;
    } finally {
      await this.prisma.walletTopUpRequest.updateMany({
        where: { id: row.id, reconcileLeaseUntil: lease },
        data: {
          reconcileLeaseUntil: null,
          nextReconcileAt: null,
          lastReconciledAt: new Date(),
          lastReconcileOutcome: outcome,
        },
      });
    }
  }
}
