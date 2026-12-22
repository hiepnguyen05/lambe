import {
  BadRequestException,
  ConflictException,
  NotFoundException,
} from '@nestjs/common';
import { WalletIncidentService } from './wallet-incident.service';

describe('WalletIncidentService', () => {
  const now = new Date();
  const topUp = {
    id: 'topup',
    walletId: 'wallet',
    orderId: 'invoice',
    provider: 'SEPAY',
    status: 'PENDING_PAYMENT',
    amount: 2000,
  };
  const incident = {
    id: 'incident',
    topUpId: topUp.id,
    walletId: topUp.walletId,
    invoiceNumber: topUp.orderId,
    reasonCode: 'USER_REPORTED_MISSING_CREDIT',
    status: 'OPEN',
    createdAt: now,
    updatedAt: now,
    topUp,
  };
  function context() {
    const tx = {
      $queryRaw: jest.fn(),
      walletTopUpRequest: { findFirst: jest.fn().mockResolvedValue(topUp) },
      walletTopUpIncident: {
        findFirst: jest.fn().mockResolvedValue(null),
        findUnique: jest.fn().mockResolvedValue(incident),
        upsert: jest.fn().mockResolvedValue(incident),
        updateMany: jest.fn().mockResolvedValue({ count: 1 }),
      },
      walletTransaction: { findFirst: jest.fn().mockResolvedValue(null) },
    };
    const db = {
      ...tx,
      providerWallet: {
        findFirst: jest.fn().mockResolvedValue({ id: 'wallet' }),
      },
      $transaction: (work: (client: typeof tx) => unknown) => work(tx),
      auditLog: { findMany: jest.fn().mockResolvedValue([]) },
    };
    const audit = { record: jest.fn() };
    const service = new WalletIncidentService(
      db as never,
      audit as never,
      {} as never,
    );
    return { service, tx, audit };
  }
  it('requires that the original top-up belongs to the reporting wallet', async () => {
    const { service, tx } = context();
    tx.walletTopUpRequest.findFirst.mockResolvedValue(null);
    await expect(
      service.report('other-user', 'topup', {}),
    ).rejects.toBeInstanceOf(NotFoundException);
    expect(tx.walletTopUpIncident.upsert).not.toHaveBeenCalled();
    expect(tx.walletTopUpRequest.findFirst).toHaveBeenCalledWith({
      where: { id: 'topup', walletId: 'wallet', provider: 'SEPAY' },
    });
  });
  it('returns the same report on retry without creating or crediting anything', async () => {
    const { service, tx } = context();
    await expect(service.report('user', 'topup', {})).resolves.toMatchObject({
      data: { id: 'incident' },
    });
    tx.walletTopUpIncident.findFirst.mockResolvedValue(incident);
    await expect(service.report('user', 'topup', {})).resolves.toMatchObject({
      data: { id: 'incident' },
    });
    expect(tx.walletTopUpIncident.upsert).toHaveBeenCalledTimes(1);
  });
  it('cannot resolve as credited when the invoice remains unpaid', async () => {
    const { service, tx } = context();
    await expect(
      service.resolve(
        'incident',
        {
          resolutionCode: 'CREDITED',
          reason: 'Documented verification',
          expectedUpdatedAt: now.toISOString(),
        },
        'admin',
        {},
      ),
    ).rejects.toBeInstanceOf(BadRequestException);
    expect(tx.walletTopUpIncident.updateMany).not.toHaveBeenCalled();
  });
  it('rejects a stale resolution without writing audit or state', async () => {
    const { service, tx, audit } = context();
    tx.walletTopUpIncident.updateMany.mockResolvedValue({ count: 0 });
    await expect(
      service.resolve(
        'incident',
        {
          resolutionCode: 'UNVERIFIED',
          reason: 'Documented verification',
          expectedUpdatedAt: now.toISOString(),
        },
        'admin',
        {},
      ),
    ).rejects.toBeInstanceOf(ConflictException);
    expect(audit.record).not.toHaveBeenCalled();
  });
});
