import { ConflictException } from '@nestjs/common';
import { OrderAddOnsService } from './order-add-ons.service';

function createFixture() {
  const now = new Date('2026-10-12T10:00:00+07:00');
  const order = {
    id: 'order-1',
    customerId: 'customer-1',
    providerId: 'provider-1',
    providerServiceId: 'base-service-1',
    status: 'IN_PROGRESS',
    currencyCode: 'VND',
    commissionRateBps: 1000,
    subtotalAmount: 200_000,
    totalAmount: 200_000,
    durationMinutes: 60,
    commissionAmount: 20_000,
    expectedStartAt: new Date('2026-10-12T09:30:00+07:00'),
    expectedEndAt: new Date('2026-10-12T10:30:00+07:00'),
    addressLatitude: 10.77,
    addressLongitude: 106.7,
    provider: {
      id: 'provider-1',
      userId: 'provider-user-1',
      displayName: 'Thợ A',
      avatarUrl: null,
      serviceRadiusKm: 10,
      wallet: { id: 'wallet-1', balanceAmount: 200_000, heldAmount: 20_000 },
      workingHours: [{ dayOfWeek: 1, startMinute: 480, endMinute: 1200 }],
    },
    customer: { id: 'customer-1', fullName: 'Khách A', phone: '0900000000' },
    calendarBlock: {
      active: true,
      startAt: new Date('2026-10-12T09:00:00+07:00'),
      endAt: new Date('2026-10-12T10:30:00+07:00'),
    },
    cancellationRequest: null,
    addOns: [
      {
        id: 'addon-1',
        orderId: 'order-1',
        providerServiceId: 'addon-service-1',
        serviceName: 'Gội đầu thảo dược',
        priceAmount: 100_000,
        durationMinutes: 30,
        commissionAmount: 10_000,
        proposedTotalAmount: 300_000,
        proposedEndAt: new Date('2026-10-12T11:00:00+07:00'),
        confirmedEndAt: new Date('2026-10-12T11:00:00+07:00'),
        note: null,
        status: 'ACCEPTED',
        expiresAt: new Date('2026-10-12T10:10:00+07:00'),
        createdAt: now,
        respondedAt: now,
      },
    ],
    statusHistory: [],
  };

  const pendingAddOn = {
    id: 'addon-1',
    orderId: 'order-1',
    providerServiceId: 'addon-service-1',
    serviceName: 'Gội đầu thảo dược',
    priceAmount: 100_000,
    durationMinutes: 30,
    commissionAmount: 10_000,
    proposedTotalAmount: 300_000,
    proposedEndAt: new Date('2026-10-12T11:00:00+07:00'),
    confirmedEndAt: null,
    note: null,
    status: 'PENDING',
    expiresAt: new Date('2026-10-12T10:10:00+07:00'),
    createdAt: now,
    respondedAt: null,
  };

  const providerService = {
    id: 'addon-service-1',
    priceAmount: 100_000,
    durationMinutes: 30,
    service: {
      id: 'catalog-svc-2',
      name: 'Gội đầu thảo dược',
      currencyCode: 'VND',
      minPriceAmount: 50_000,
      maxPriceAmount: 300_000,
      defaultDurationMinutes: 30,
    },
  };

  const tx = {
    $queryRaw: jest.fn().mockResolvedValue([{ id: 'order-1' }]),
    serviceOrder: {
      findFirst: jest.fn().mockResolvedValue({ providerId: 'provider-1' }),
      findUniqueOrThrow: jest.fn().mockResolvedValue(order),
      update: jest.fn().mockResolvedValue(order),
    },
    providerService: {
      findFirst: jest.fn().mockResolvedValue(providerService),
    },
    orderAddOn: {
      findFirst: jest.fn().mockResolvedValue(pendingAddOn),
      findMany: jest.fn().mockResolvedValue([]),
      count: jest.fn().mockResolvedValue(0),
      update: jest
        .fn()
        .mockResolvedValue({ ...pendingAddOn, status: 'ACCEPTED' }),
      updateMany: jest.fn().mockResolvedValue({ count: 0 }),
    },
    providerCalendarBlock: {
      update: jest.fn().mockResolvedValue({}),
    },
    orderNotification: {
      create: jest
        .fn()
        .mockResolvedValue({ id: 'notif-1', userId: 'provider-user-1' }),
      createMany: jest.fn().mockResolvedValue({ count: 0 }),
    },
  };
  const prisma = {
    $transaction: jest.fn((callback: (client: typeof tx) => unknown) =>
      callback(tx),
    ),
  };
  const calendar = {
    lockProvider: jest.fn().mockResolvedValue(undefined),
    read: jest.fn().mockResolvedValue(new Map([['provider-1', []]])),
  };
  const audit = { record: jest.fn().mockResolvedValue(undefined) };
  const wallet = { holdAdditional: jest.fn().mockResolvedValue(undefined) };
  const notificationRelay = {
    publishNow: jest.fn().mockResolvedValue(undefined),
  };

  const service = new OrderAddOnsService(
    prisma as never,
    calendar as never,
    audit as never,
    wallet as never,
    notificationRelay as never,
  );
  return {
    service,
    tx,
    calendar,
    audit,
    wallet,
    notificationRelay,
    pendingAddOn,
    providerService,
    order,
    now,
  };
}

describe('OrderAddOnsService', () => {
  beforeEach(() => {
    jest.useFakeTimers().setSystemTime(new Date('2026-10-12T10:00:00+07:00'));
  });
  afterEach(() => jest.useRealTimers());

  it('approves a pending add-on, holds additional commission, extends calendar and updates order totals', async () => {
    const { service, tx, wallet, audit, notificationRelay } = createFixture();

    const result = await service.decide(
      'customer-1',
      'order-1',
      'addon-1',
      { approve: true },
      { requestId: 'req-1' },
    );

    expect(result.success).toBe(true);
    expect(wallet.holdAdditional).toHaveBeenCalledWith(
      tx,
      'wallet-1',
      'order-1',
      'addon-1',
      10_000,
    );
    expect(tx.providerCalendarBlock.update).toHaveBeenCalledWith({
      where: { orderId: 'order-1' },
      data: { endAt: new Date('2026-10-12T11:00:00+07:00') },
    });
    expect(tx.serviceOrder.update).toHaveBeenCalledWith({
      where: { id: 'order-1' },
      data: expect.objectContaining({
        subtotalAmount: { increment: 100_000 },
        totalAmount: { increment: 100_000 },
        durationMinutes: { increment: 30 },
        commissionAmount: { increment: 10_000 },
      }) as object,
    });
    expect(audit.record).toHaveBeenCalledWith(
      expect.objectContaining({ action: 'ORDER_ADD_ON_ACCEPTED' }),
      { requestId: 'req-1' },
      tx,
    );
    expect(notificationRelay.publishNow).toHaveBeenCalledWith(
      'provider-user-1',
      'notif-1',
    );
  });

  it('returns idempotently without double-holding wallet when replaying the same decision', async () => {
    const { service, tx, wallet, notificationRelay, pendingAddOn } =
      createFixture();
    tx.orderAddOn.findFirst.mockResolvedValue({
      ...pendingAddOn,
      status: 'ACCEPTED',
    });

    const result = await service.decide(
      'customer-1',
      'order-1',
      'addon-1',
      { approve: true },
      {},
    );

    expect(result.success).toBe(true);
    expect(wallet.holdAdditional).not.toHaveBeenCalled();
    expect(tx.serviceOrder.update).not.toHaveBeenCalled();
    expect(notificationRelay.publishNow).not.toHaveBeenCalled();
  });

  it('rejects approval when the provider service price changed after proposal', async () => {
    const { service, providerService, wallet } = createFixture();
    providerService.priceAmount = 120_000;

    await expect(
      service.decide('customer-1', 'order-1', 'addon-1', { approve: true }, {}),
    ).rejects.toMatchObject({
      response: { code: 'ADD_ON_PRICE_CHANGED' },
    });
    expect(wallet.holdAdditional).not.toHaveBeenCalled();
  });

  it('marks an add-on rejected without modifying wallet or order totals', async () => {
    const { service, tx, wallet } = createFixture();

    const result = await service.decide(
      'customer-1',
      'order-1',
      'addon-1',
      { approve: false },
      {},
    );

    expect(result.success).toBe(true);
    expect(wallet.holdAdditional).not.toHaveBeenCalled();
    expect(tx.serviceOrder.update).not.toHaveBeenCalled();
    expect(tx.orderAddOn.update).toHaveBeenCalledWith({
      where: { id: 'addon-1' },
      data: expect.objectContaining({ status: 'REJECTED' }) as object,
    });
  });

  it('expires overdue pending add-ons and rejects late customer approval', async () => {
    const { service, tx, pendingAddOn, wallet } = createFixture();
    tx.orderAddOn.findFirst.mockResolvedValue({
      ...pendingAddOn,
      expiresAt: new Date('2026-10-12T09:59:00+07:00'),
    });

    await expect(
      service.decide('customer-1', 'order-1', 'addon-1', { approve: true }, {}),
    ).rejects.toBeInstanceOf(ConflictException);
    expect(tx.orderAddOn.updateMany).toHaveBeenCalled();
    expect(wallet.holdAdditional).not.toHaveBeenCalled();
  });
});
