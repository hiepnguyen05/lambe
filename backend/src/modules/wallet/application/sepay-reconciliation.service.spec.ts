import {
  reconciliationDelay,
  SePayReconciliationService,
} from './sepay-reconciliation.service';

const row = {
  id: 'top-up-id',
  orderId: 'LS123',
  amount: 100000,
  checkoutData: {},
  expiresAt: new Date(),
  nextReconcileAt: new Date(Date.now() + 120_000),
  reconcileLeaseUntil: new Date(Date.now() + 120_000),
  reconcileFailures: 0,
};
const payment = {
  id: 'provider-id',
  transaction_id: 'transaction-id',
  payment_method: 'BANK_TRANSFER',
  transaction_type: 'PAYMENT',
  transaction_amount: '100000.00',
  transaction_currency: 'VND',
  transaction_status: 'APPROVED',
};
const order = {
  order_invoice_number: row.orderId,
  order_status: 'CAPTURED',
  order_amount: '100000.00',
  order_currency: 'VND',
  transactions: [payment],
};

function context(data: unknown) {
  const prisma = {
    $queryRaw: jest.fn().mockResolvedValue([row]),
    walletTopUpRequest: {
      updateMany: jest.fn().mockResolvedValue({ count: 1 }),
      findUnique: jest.fn().mockResolvedValue(row),
    },
    auditLog: { upsert: jest.fn() },
    walletTopUpIncident: { upsert: jest.fn() },
  };
  const sepay = {
    isEnabled: jest.fn(() => true),
    isCheckoutForCurrentEnvironment: jest.fn(() => true),
    getOrderDetail: jest.fn().mockResolvedValue(data),
  };
  const settlement = { succeed: jest.fn().mockResolvedValue('credited') };
  return {
    prisma,
    sepay,
    settlement,
    service: new SePayReconciliationService(
      prisma as never,
      sepay as never,
      settlement as never,
    ),
  };
}

describe('SePay reconciliation', () => {
  it('queues a manual check without calling SePay synchronously', async () => {
    const { service, prisma, sepay } = context({ data: order });
    await expect(service.requestCheck(row.id)).resolves.toMatchObject({
      reconcileStatus: 'QUEUED',
    });
    expect(prisma.walletTopUpRequest.updateMany).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          lastReconcileOutcome: 'queued',
        }) as unknown,
      }),
    );
    expect(sepay.getOrderDetail).not.toHaveBeenCalled();
  });

  it('coalesces a repeated check while another worker holds a lease', async () => {
    const { service, prisma, sepay } = context({ data: order });
    prisma.walletTopUpRequest.updateMany.mockResolvedValue({ count: 0 });
    await expect(service.requestCheck(row.id)).resolves.toMatchObject({
      reconcileStatus: 'IN_PROGRESS',
    });
    expect(sepay.getOrderDetail).not.toHaveBeenCalled();
  });

  it('passes an explicit balance-limit incident only after verifying captured payment', async () => {
    const { service, settlement } = context({ data: order });
    await expect(
      service.reconcileBalanceLimit(row, 'incident-id'),
    ).resolves.toBe('credited');
    expect(settlement.succeed).toHaveBeenCalledWith(
      expect.objectContaining({ reviewIncidentId: 'incident-id' }),
    );
  });
  it('recovers captured payments after a lost IPN via the same settlement service', async () => {
    const { service, settlement, sepay } = context({ data: order });
    await service.scan();
    expect(sepay.getOrderDetail).toHaveBeenCalledWith(row.orderId);
    expect(settlement.succeed).toHaveBeenCalledWith({
      topUpId: row.id,
      externalTransactionId: 'provider-id',
      alternateTransactionId: 'transaction-id',
      resultMessage: 'SePay payment verified by reconciliation.',
    });
  });

  it.each([
    null,
    { data: { ...order, order_status: 'CANCELLED' } },
    { data: { ...order, order_status: 'AUTHENTICATION_NOT_NEEDED' } },
  ])(
    'does not credit when the provider has no captured payment',
    async (response) => {
      const { service, settlement } = context(response);
      await service.reconcile(row);
      expect(settlement.succeed).not.toHaveBeenCalled();
    },
  );

  it.each([
    { ...order, order_amount: '99999' },
    { ...order, order_invoice_number: 'different' },
    { ...order, transactions: [{ ...payment, transaction_amount: '99999' }] },
    { ...order, transactions: [payment, { ...payment, id: 'second' }] },
    {
      ...order,
      transactions: [payment, { ...payment, transaction_type: 'REFUND' }],
    },
    { ...order, transactions: [{ ...payment, payment_method: 'CARD' }] },
  ])(
    'records ambiguous or inconsistent captured orders for review',
    async (data) => {
      const { service, settlement, prisma } = context({ data });
      await service.reconcile(row);
      expect(settlement.succeed).not.toHaveBeenCalled();
      expect(prisma.auditLog.upsert).toHaveBeenCalledWith(
        expect.objectContaining({
          create: expect.objectContaining({
            action: 'SEPAY_REVIEW_REQUIRED',
          }) as unknown,
        }),
      );
    },
  );

  it('does not query SePay for an invoice belonging to a different merchant or environment', async () => {
    const { service, sepay, settlement } = context({ data: order });
    sepay.isCheckoutForCurrentEnvironment.mockReturnValue(false);
    await service.scan();
    expect(sepay.getOrderDetail).not.toHaveBeenCalled();
    expect(settlement.succeed).not.toHaveBeenCalled();
  });

  it('does not credit an unavailable API and continues on a subsequent scan', async () => {
    const { service, sepay, settlement, prisma } = context({ data: order });
    sepay.getOrderDetail.mockRejectedValueOnce(new Error('timeout'));
    await service.scan();
    expect(settlement.succeed).not.toHaveBeenCalled();
    expect(prisma.walletTopUpRequest.updateMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: expect.objectContaining({
          id: row.id,
          reconcileLeaseUntil: row.reconcileLeaseUntil,
        }) as unknown,
        data: expect.objectContaining({
          reconcileFailures: 1,
          nextReconcileAt: expect.any(Date) as unknown,
        }) as unknown,
      }),
    );
    // Another instance/restarted process uses the same durable schedule.
    const restarted = new SePayReconciliationService(
      prisma as never,
      sepay as never,
      settlement as never,
    );
    await restarted.scan();
    expect(settlement.succeed).toHaveBeenCalledTimes(1);
  });

  it('claims due rows with a database lease and does not filter old invoices by age', async () => {
    const { service, prisma } = context({ data: order });
    await service.scan();
    const [[query]] = prisma.$queryRaw.mock.calls as [[{ sql: string }]];
    expect(query.sql).toContain('FOR UPDATE SKIP LOCKED');
    expect(query.sql).toContain('"nextReconcileAt" <= CURRENT_TIMESTAMP');
    expect(query.sql).not.toContain('"expiresAt" >=');
  });

  it('uses finite retry intervals for even very old invoices', () => {
    const now = Date.now();
    expect(reconciliationDelay(new Date(now + 1000), 0, now)).toBe(30_000);
    expect(reconciliationDelay(new Date(now - 100 * 86400000), 0, now)).toBe(
      7 * 86400000,
    );
    expect(reconciliationDelay(new Date(now), 20, now)).toBe(30 * 60_000);
  });

  it('does not stop processing the remaining batch when one request fails', async () => {
    const { service, sepay, prisma, settlement } = context({ data: order });
    prisma.$queryRaw.mockResolvedValue([
      row,
      { ...row, id: 'second' },
      { ...row, id: 'third' },
      { ...row, id: 'fourth' },
      { ...row, id: 'fifth' },
    ]);
    sepay.getOrderDetail.mockRejectedValueOnce(new Error('timeout'));
    await service.scan();
    expect(sepay.getOrderDetail).toHaveBeenCalledTimes(5);
    expect(settlement.succeed).toHaveBeenCalledTimes(4);
  });
});
