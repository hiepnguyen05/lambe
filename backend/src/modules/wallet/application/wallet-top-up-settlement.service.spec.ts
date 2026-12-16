import { WalletTopUpStatus } from '@prisma/client';
import { WalletTopUpSettlementService } from './wallet-top-up-settlement.service';

describe('WalletTopUpSettlementService', () => {
  function context(
    status: WalletTopUpStatus,
    balanceAmount = 200000,
    sepayTransId: string | null = null,
  ) {
    const topUp = {
      id: 'top-up-id',
      walletId: 'wallet-id',
      provider: 'SEPAY',
      amount: 100000,
      status,
      sepayTransId,
    };
    const tx = {
      $queryRaw: jest.fn(),
      walletTopUpRequest: {
        findFirst: jest.fn().mockResolvedValue(null),
        findUniqueOrThrow: jest.fn().mockImplementation(() => ({ ...topUp })),
        update: jest.fn(({ data }) => Object.assign(topUp, data)),
      },
      providerWallet: {
        findUniqueOrThrow: jest
          .fn()
          .mockResolvedValue({
            id: 'wallet-id',
            balanceAmount,
            heldAmount: 10000,
          }),
        update: jest.fn(),
      },
      walletTransaction: { create: jest.fn() },
      auditLog: { upsert: jest.fn() },
    };
    const service = new WalletTopUpSettlementService({
      $transaction: async (work: (client: typeof tx) => Promise<void>) =>
        work(tx),
    } as never);
    const input = {
      topUpId: topUp.id,
      externalTransactionId: 'transaction-id',
      resultMessage: 'Captured',
    };
    return { tx, topUp, service, input };
  }

  it('records a second distinct payment but never credits the invoice twice', async () => {
    const { service, tx, input } = context(
      WalletTopUpStatus.SUCCEEDED,
      200000,
      'first-transaction',
    );
    await service.succeed(input);
    await service.succeed(input);
    const events = tx.auditLog.upsert.mock.calls;
    expect(events[0][0]).toEqual(events[1][0]);
    expect(events[0][0].create.metadata.reason).toBe('SECOND_PAYMENT');
    expect(tx.walletTransaction.create).not.toHaveBeenCalled();
  });

  it('recognizes a second representation of the same SePay transaction', async () => {
    const { service, tx, input } = context(
      WalletTopUpStatus.SUCCEEDED,
      200000,
      'provider-id',
    );
    await service.succeed({ ...input, alternateTransactionId: 'provider-id' });
    expect(tx.auditLog.upsert).not.toHaveBeenCalled();
    expect(tx.walletTransaction.create).not.toHaveBeenCalled();
  });

  it('does not credit a transaction already claimed by another invoice', async () => {
    const { service, tx, input } = context(WalletTopUpStatus.PENDING_PAYMENT);
    tx.walletTopUpRequest.findFirst.mockResolvedValue({ id: 'other-invoice' });
    await service.succeed(input);
    expect(tx.auditLog.upsert).toHaveBeenCalledWith(
      expect.objectContaining({
        create: expect.objectContaining({
          metadata: expect.objectContaining({
            reason: 'TRANSACTION_ALREADY_CLAIMED',
          }),
        }),
      }),
    );
    expect(tx.walletTransaction.create).not.toHaveBeenCalled();
  });

  it('records a captured payment above the wallet limit for manual review', async () => {
    const { service, tx, input, topUp } = context(
      WalletTopUpStatus.PENDING_PAYMENT,
      1_999_999_999,
    );
    await service.succeed(input);
    expect(topUp.status).toBe('FAILED');
    expect(topUp.sepayTransId).toBe(input.externalTransactionId);
    expect(tx.providerWallet.update).not.toHaveBeenCalled();
    expect(tx.auditLog.upsert).toHaveBeenCalledWith(
      expect.objectContaining({
        create: expect.objectContaining({
          metadata: expect.objectContaining({ reason: 'BALANCE_LIMIT' }),
        }),
      }),
    );
  });

  it('never overwrites a credited payment on a later void', async () => {
    const { service, tx, input, topUp } = context(
      WalletTopUpStatus.SUCCEEDED,
      200000,
      'transaction-id',
    );
    await service.fail(input);
    expect(topUp.status).toBe('SUCCEEDED');
    expect(tx.walletTopUpRequest.update).not.toHaveBeenCalled();
    expect(tx.auditLog.upsert).toHaveBeenCalledWith(
      expect.objectContaining({
        create: expect.objectContaining({
          metadata: expect.objectContaining({ reason: 'CONFLICTING_VOID' }),
        }),
      }),
    );
  });

  it('does not credit a captured payment after a confirmed void without review', async () => {
    const { service, tx, input } = context(WalletTopUpStatus.PENDING_PAYMENT);
    await service.fail(input);
    await service.succeed(input);
    expect(tx.walletTransaction.create).not.toHaveBeenCalled();
    expect(tx.auditLog.upsert).toHaveBeenLastCalledWith(
      expect.objectContaining({
        create: expect.objectContaining({
          metadata: expect.objectContaining({ reason: 'PAID_AFTER_FAILURE' }),
        }),
      }),
    );
  });

  it.each([WalletTopUpStatus.PENDING_PAYMENT, WalletTopUpStatus.EXPIRED])(
    'credits a verified SePay top-up exactly once from %s',
    async (status) => {
      const topUp = {
        id: 'top-up-id',
        walletId: 'wallet-id',
        provider: 'SEPAY',
        amount: 100000,
        status,
      };
      const wallet = {
        id: 'wallet-id',
        balanceAmount: 200000,
        heldAmount: 10000,
      };
      const transaction = {
        $queryRaw: jest.fn(),
        walletTopUpRequest: {
          findFirst: jest.fn().mockResolvedValue(null),
          findUniqueOrThrow: jest.fn().mockImplementation(() => ({ ...topUp })),
          update: jest.fn(({ data }: { data: Record<string, unknown> }) => {
            Object.assign(topUp, data);
            return Promise.resolve(topUp);
          }),
        },
        providerWallet: {
          findUniqueOrThrow: jest.fn().mockResolvedValue(wallet),
          update: jest.fn(),
        },
        walletTransaction: { create: jest.fn() },
      };
      const prisma = {
        $transaction: jest.fn(
          async (callback: (client: typeof transaction) => Promise<void>) =>
            callback(transaction),
        ),
      };
      const service = new WalletTopUpSettlementService(prisma as never);

      await service.succeed({
        topUpId: topUp.id,
        externalTransactionId: 'transaction-id',
        resultMessage: 'Captured',
      });
      await service.succeed({
        topUpId: topUp.id,
        externalTransactionId: 'transaction-id',
        resultMessage: 'Captured',
      });

      expect(transaction.providerWallet.update).toHaveBeenCalledTimes(1);
      expect(transaction.walletTransaction.create).toHaveBeenCalledTimes(1);
      expect(transaction.walletTransaction.create).toHaveBeenCalledWith({
        data: {
          walletId: 'wallet-id',
          type: 'TOP_UP',
          amount: 100000,
          balanceBeforeAmount: 200000,
          balanceAfterAmount: 300000,
          heldBeforeAmount: 10000,
          heldAfterAmount: 10000,
          idempotencyKey: 'sepay-top-up:top-up-id',
          reason: 'SEPAY transaction transaction-id',
        },
      });
      expect(topUp.status).toBe(WalletTopUpStatus.SUCCEEDED);
    },
  );
});
