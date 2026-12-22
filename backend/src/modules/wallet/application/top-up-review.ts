import { createHash } from 'node:crypto';
import type { Prisma } from '@prisma/client';

// Persist only the identifiers needed for reconciliation. Stable IDs collapse retries.
export async function recordPaymentEvent(
  db: Pick<
    Prisma.TransactionClient,
    'auditLog' | 'walletTopUpRequest' | 'walletTopUpIncident'
  >,
  resourceId: string,
  transactionId: string,
  reason: string,
  review = true,
  amount?: number,
) {
  // UUIDv5 with a fixed namespace keeps existing admin UUID routes usable.
  const bytes = createHash('sha1')
    .update(Buffer.from('0c13fa35b1284ba9ab796ef81424f0e7', 'hex'))
    .update(JSON.stringify(['sepay', resourceId, transactionId, reason]))
    .digest()
    .subarray(0, 16);
  bytes[6] = (bytes[6] & 0x0f) | 0x50;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  const hex = bytes.toString('hex');
  const id = `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20)}`;
  await db.auditLog.upsert({
    where: { id },
    create: {
      id,
      resourceId,
      resourceType: 'SePayPayment',
      action: review ? 'SEPAY_REVIEW_REQUIRED' : 'SEPAY_EVENT_APPLIED',
      result: review ? 'REVIEW_REQUIRED' : 'SUCCESS',
      metadata: {
        transactionId,
        reason,
        ...(amount === undefined ? {} : { amount }),
      },
    },
    update: { id },
  });
  if (!review) return;
  const topUp =
    reason === 'UNKNOWN_INVOICE'
      ? null
      : await db.walletTopUpRequest.findUnique({
          where: { id: resourceId },
          select: { id: true, walletId: true, orderId: true },
        });
  await db.walletTopUpIncident.upsert({
    where: { dedupeKey: id },
    create: {
      id,
      dedupeKey: id,
      topUpId: topUp?.id,
      walletId: topUp?.walletId,
      invoiceNumber: topUp?.orderId ?? resourceId,
      externalTransactionId: transactionId,
      reasonCode: reason,
      reportedAmount: amount,
    },
    // A repeated IPN or worker retry must not reopen a resolved incident.
    update: { dedupeKey: id },
  });
}
