import {
  BadRequestException,
  ConflictException,
  NotFoundException,
} from '@nestjs/common';
import { WalletTopUpStatus, WalletTransactionType } from '@prisma/client';
import { AdminWalletService } from './admin-wallet.service';
import {
  MAX_WALLET_BALANCE_AMOUNT,
  SEPAY_REVIEW_RESULT_CODE,
} from './wallet-top-up-settlement.service';

describe('AdminWalletService', () => {
  const createMocks = () => {
    const tx = {
      walletTransaction: {
        findUnique: jest.fn(),
        create: jest.fn(),
      },
      providerWallet: {
        findUniqueOrThrow: jest.fn(),
        update: jest.fn(),
      },
      providerWalletSignal: {
        upsert: jest.fn(),
      },
      $queryRaw: jest.fn(),
    };

    const prisma = {
      walletTopUpIncident: { count: jest.fn().mockResolvedValue(0) },
      walletTopUpRequest: {
        aggregate: jest.fn(),
        count: jest.fn(),
        findMany: jest.fn(),
        findUnique: jest.fn(),
      },
      providerWallet: {
        aggregate: jest.fn(),
        count: jest.fn(),
        findMany: jest.fn(),
      },
      walletTransaction: {
        aggregate: jest.fn(),
        count: jest.fn(),
        findMany: jest.fn(),
        findFirst: jest.fn(),
      },
      auditLog: {
        findMany: jest.fn(),
      },
      $queryRaw: jest.fn(),
      $transaction: jest.fn((cb: (client: typeof tx) => unknown) => cb(tx)),
    };

    const sepay = {
      isEnabled: jest.fn().mockReturnValue(true),
    };

    const reconciliation = {
      reconcile: jest.fn(),
    };

    const audit = {
      record: jest.fn().mockResolvedValue(undefined),
    };

    const service = new AdminWalletService(
      prisma as never,
      sepay as never,
      reconciliation as never,
      audit as never,
    );

    return { service, prisma, tx, sepay, reconciliation, audit };
  };

  it('aggregates payment summary metrics accurately', async () => {
    const { service, prisma } = createMocks();
    prisma.walletTopUpRequest.aggregate
      .mockResolvedValueOnce({ _sum: { amount: 5000000 }, _count: { id: 12 } })
      .mockResolvedValueOnce({ _sum: { amount: 1500000 }, _count: { id: 4 } })
      .mockResolvedValueOnce({ _sum: { amount: 300000 }, _count: { id: 2 } });
    prisma.walletTopUpRequest.count.mockResolvedValueOnce(1);
    prisma.providerWallet.aggregate.mockResolvedValueOnce({
      _sum: { balanceAmount: 4200000, heldAmount: 450000 },
      _count: { id: 9 },
    });
    prisma.walletTransaction.aggregate.mockResolvedValueOnce({
      _sum: { amount: -900000 },
      _count: { id: 18 },
    });
    prisma.$queryRaw.mockResolvedValueOnce([{ count: 3n }]);

    const res = await service.getSummary();

    expect(res.success).toBe(true);
    expect(res.data.sepayEnabled).toBe(true);
    expect(res.data.topUps).toEqual({
      succeededAmount: 5000000,
      succeededCount: 12,
      last30DaysAmount: 1500000,
      last30DaysCount: 4,
      pendingAmount: 300000,
      pendingCount: 2,
      reviewRequiredCount: 1,
      openIncidentCount: 0,
    });
    expect(res.data.wallets).toEqual({
      totalCount: 9,
      totalBalanceAmount: 4200000,
      totalHeldAmount: 450000,
      totalAvailableAmount: 3750000,
      lowBalanceCount: 3,
    });
    expect(res.data.commission).toEqual({
      totalAmount: 900000,
      transactionCount: 18,
    });
  });

  it('marks top-ups with SEPAY_REVIEW_RESULT_CODE as needsReview', async () => {
    const { service, prisma } = createMocks();
    prisma.walletTopUpRequest.findMany.mockResolvedValueOnce([
      {
        id: 'topup-1',
        walletId: 'wallet-1',
        amount: 200000,
        status: WalletTopUpStatus.FAILED,
        provider: 'SEPAY',
        orderId: 'LAMBE_123',
        orderInfo: 'Nap vi Lambe',
        momoTransId: null,
        sepayTransId: 'SP-999',
        resultCode: SEPAY_REVIEW_RESULT_CODE,
        resultMessage: 'Cần đối soát',
        paidAt: null,
        expiresAt: new Date(),
        reconcileFailures: 0,
        createdAt: new Date(),
        updatedAt: new Date(),
        wallet: {
          id: 'wallet-1',
          balanceAmount: 500000,
          heldAmount: 100000,
          provider: {
            id: 'provider-1',
            displayName: 'Nguyễn A',
            status: 'ACTIVE',
            user: { phone: '0901234567' },
          },
        },
      },
    ]);
    prisma.walletTopUpRequest.count.mockResolvedValueOnce(1);

    const res = await service.listTopUps({ needsReview: true });

    expect(res.data).toHaveLength(1);
    expect(res.data[0].needsReview).toBe(true);
    expect(res.data[0].gateway).toBe('SEPAY');
    expect(res.data[0].wallet.availableAmount).toBe(400000);
  });

  it('preserves a legacy MoMo transaction and its open incident in both views', async () => {
    const { service, prisma } = createMocks();
    const row = {
      id: 'legacy-momo',
      walletId: 'wallet-1',
      provider: 'MOMO',
      momoTransId: 'momo-reference',
      sepayTransId: null,
      resultCode: null,
      requestId: 'legacy-request',
      nextReconcileAt: null,
      _count: { incidents: 1 },
      wallet: {
        id: 'wallet-1',
        balanceAmount: 500_000,
        heldAmount: 100_000,
        currencyCode: 'VND',
        provider: {
          id: 'provider-1',
          displayName: 'Provider',
          status: 'ACTIVE',
          user: { phone: '0900000000' },
        },
      },
    };
    prisma.walletTopUpRequest.findMany.mockResolvedValue([row]);
    prisma.walletTopUpRequest.count.mockResolvedValue(1);
    prisma.walletTopUpRequest.findUnique.mockResolvedValue(row);
    prisma.walletTransaction.findFirst.mockResolvedValue(null);
    prisma.auditLog.findMany.mockResolvedValue([]);

    const {
      data: [listed],
    } = await service.listTopUps({});
    const { data: detail } = await service.getTopUpDetail(row.id);

    expect(listed).toMatchObject({
      gateway: 'MOMO',
      externalTransactionId: 'momo-reference',
      needsReview: true,
      wallet: { availableAmount: 400_000 },
    });
    expect(listed.wallet).not.toHaveProperty('currencyCode');
    expect(listed).not.toHaveProperty('requestId');
    expect(detail).toMatchObject({
      ...listed,
      requestId: 'legacy-request',
      nextReconcileAt: null,
      wallet: { ...listed.wallet, currencyCode: 'VND' },
    });
  });

  it('rejects manual wallet adjustment when balance drops below heldAmount', async () => {
    const { service, tx } = createMocks();
    tx.walletTransaction.findUnique.mockResolvedValueOnce(null);
    tx.$queryRaw.mockResolvedValueOnce([{ id: 'wallet-1' }]);
    tx.providerWallet.findUniqueOrThrow.mockResolvedValueOnce({
      id: 'wallet-1',
      providerId: 'provider-1',
      balanceAmount: 200000,
      heldAmount: 150000,
    });

    await expect(
      service.adjustWallet(
        'wallet-1',
        {
          amount: -100000,
          reason: 'Thu hồi khoản cộng thừa theo biên bản đối soát',
        },
        'admin-1',
        {},
      ),
    ).rejects.toBeInstanceOf(ConflictException);
  });

  it('rejects manual wallet adjustment exceeding MAX_WALLET_BALANCE_AMOUNT', async () => {
    const { service, tx } = createMocks();
    tx.walletTransaction.findUnique.mockResolvedValueOnce(null);
    tx.$queryRaw.mockResolvedValueOnce([{ id: 'wallet-1' }]);
    tx.providerWallet.findUniqueOrThrow.mockResolvedValueOnce({
      id: 'wallet-1',
      providerId: 'provider-1',
      balanceAmount: MAX_WALLET_BALANCE_AMOUNT,
      heldAmount: 0,
    });

    await expect(
      service.adjustWallet(
        'wallet-1',
        { amount: 10000, reason: 'Bù trừ thủ công vượt hạn mức ví đối tác' },
        'admin-1',
        {},
      ),
    ).rejects.toBeInstanceOf(BadRequestException);
  });

  it('records immutable ledger entry and audit log on valid wallet adjustment', async () => {
    const { service, tx, audit } = createMocks();
    tx.walletTransaction.findUnique.mockResolvedValueOnce(null);
    tx.$queryRaw.mockResolvedValueOnce([{ id: 'wallet-1' }]);
    tx.providerWallet.findUniqueOrThrow.mockResolvedValueOnce({
      id: 'wallet-1',
      providerId: 'provider-1',
      balanceAmount: 300000,
      heldAmount: 50000,
    });
    tx.walletTransaction.create.mockResolvedValueOnce({
      id: 'tx-1',
      walletId: 'wallet-1',
      amount: 100000,
      balanceBeforeAmount: 300000,
      balanceAfterAmount: 400000,
      heldBeforeAmount: 50000,
      heldAfterAmount: 50000,
      reason: 'Đối soát bù giao dịch chuyển khoản SePay thành công',
      createdAt: new Date(),
    });

    const res = await service.adjustWallet(
      'wallet-1',
      {
        amount: 100000,
        reason: 'Đối soát bù giao dịch chuyển khoản SePay thành công',
      },
      'admin-1',
      { ipAddress: '127.0.0.1' },
    );

    expect(res.success).toBe(true);
    expect(tx.providerWallet.update).toHaveBeenCalledWith({
      where: { id: 'wallet-1' },
      data: { balanceAmount: 400000 },
    });
    expect(tx.walletTransaction.create).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          type: WalletTransactionType.ADJUSTMENT,
          amount: 100000,
          balanceBeforeAmount: 300000,
          balanceAfterAmount: 400000,
        }) as unknown,
      }),
    );
    expect(audit.record).toHaveBeenCalledWith(
      expect.objectContaining({
        actorInternalAccountId: 'admin-1',
        action: 'ADMIN_WALLET_ADJUSTMENT',
        resourceType: 'ProviderWallet',
        resourceId: 'wallet-1',
      }),
      { ipAddress: '127.0.0.1' },
      tx,
    );
  });

  it('throws NotFoundException when reconciling unknown top-up', async () => {
    const { service, prisma } = createMocks();
    prisma.walletTopUpRequest.findUnique.mockResolvedValueOnce(null);

    await expect(
      service.reconcileTopUp('missing-id', 'admin-1', {}),
    ).rejects.toBeInstanceOf(NotFoundException);
  });

  it('looks up the actual SePay ledger key written by settlement', async () => {
    const { service, prisma } = createMocks();
    prisma.walletTopUpRequest.findUnique.mockResolvedValue({
      id: 'topup-1',
      walletId: 'wallet-1',
      amount: 100000,
      status: WalletTopUpStatus.SUCCEEDED,
      provider: 'SEPAY',
      wallet: {
        id: 'wallet-1',
        balanceAmount: 100000,
        heldAmount: 0,
        provider: {
          id: 'provider-1',
          displayName: 'Provider',
          user: { phone: '0900000000' },
        },
      },
    });
    const ledgerEntry = { id: 'ledger-1', amount: 100000 };
    prisma.walletTransaction.findFirst.mockImplementation(
      ({ where }: { where: { OR: { idempotencyKey: string }[] } }) =>
        where.OR.some(
          (item: { idempotencyKey: string }) =>
            item.idempotencyKey === 'sepay-top-up:topup-1',
        )
          ? ledgerEntry
          : null,
    );
    prisma.auditLog.findMany.mockResolvedValue([]);
    const detail = await service.getTopUpDetail('topup-1');
    expect(detail.data.ledgerEntry).toEqual(ledgerEntry);
  });

  it('rejects reusing an adjustment key with a different wallet or amount', async () => {
    const { service, tx } = createMocks();
    tx.walletTransaction.findUnique.mockResolvedValue({
      id: 'old-entry',
      walletId: 'wallet-other',
      amount: 100000,
      reason: 'Approved correction reason',
    });
    await expect(
      service.adjustWallet(
        'wallet-1',
        {
          amount: 50000,
          reason: 'Approved correction reason',
          idempotencyKey: 'same-key',
        },
        'admin-1',
        {},
      ),
    ).rejects.toBeInstanceOf(ConflictException);
    expect(tx.providerWallet.update).not.toHaveBeenCalled();
  });
});
