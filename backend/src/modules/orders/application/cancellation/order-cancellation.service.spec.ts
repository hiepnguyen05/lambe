import { ServiceOrderStatus } from '@prisma/client';
import { OrderCancellationService } from './order-cancellation.service';

describe('OrderCancellationService support stale cancellation', () => {
  const order = {
    id: 'order-id',
    providerId: 'provider-id',
    assignedMemberId: null,
    customerId: 'customer-id',
    assignedMemberUserId: null,
    provider: { userId: 'provider-user-id' },
    status: ServiceOrderStatus.ARRIVED,
    expectedStartAt: new Date(Date.now() - 4 * 60 * 60_000),
    arrivedAt: new Date(Date.now() - 2 * 60 * 60_000),
    updatedAt: new Date(Date.now() - 2 * 60 * 60_000),
    cancellationRequest: null,
    rescheduleRequests: [],
  };

  function fixture() {
    const tx = {
      orderOperationalAlert: {
        findUnique: jest.fn().mockResolvedValue({
          orderId: order.id,
          type: 'ARRIVAL_START_OVERDUE',
          status: 'OPEN',
        }),
        updateMany: jest.fn().mockResolvedValue({ count: 1 }),
      },
      serviceOrder: {
        findFirst: jest.fn().mockResolvedValue(order),
        update: jest.fn().mockResolvedValue({}),
      },
      voucherRedemption: {
        updateMany: jest.fn().mockResolvedValue({ count: 0 }),
      },
      orderNotification: {
        create: jest
          .fn()
          .mockResolvedValue({ id: 'notif-1', userId: 'provider-user-id' }),
        createMany: jest.fn().mockResolvedValue({ count: 2 }),
        updateMany: jest.fn().mockResolvedValue({ count: 1 }),
      },
      orderCancellationRequest: {
        update: jest.fn().mockResolvedValue({}),
      },
      $queryRaw: jest.fn().mockResolvedValue([{ id: order.id }]),
    };
    const prisma = {
      $transaction: jest.fn((fn: (client: unknown) => unknown) => fn(tx)),
      $queryRaw: jest.fn().mockResolvedValue([{ id: order.id }]),
    };
    const wallet = { release: jest.fn().mockResolvedValue(undefined) };
    const calendar = {
      lockProvider: jest.fn().mockResolvedValue(undefined),
      release: jest.fn().mockResolvedValue(undefined),
    };
    const audit = { record: jest.fn().mockResolvedValue(undefined) };
    const service = new OrderCancellationService(
      prisma as never,
      wallet as never,
      calendar as never,
      audit as never,
    );
    return { service, tx, wallet, calendar, audit };
  }

  it('releases the hold and calendar, cancels the order and notifies both parties atomically', async () => {
    const { service, tx, wallet, calendar, audit } = fixture();
    await expect(
      service.supportCancelStale(
        'staff-id',
        'alert-id',
        'Không thể tiếp tục đơn',
        {},
      ),
    ).resolves.toEqual({
      success: true,
      data: { id: order.id, status: 'CANCELLED' },
    });
    expect(wallet.release).toHaveBeenCalledWith(
      tx,
      order,
      'SUPPORT_STALE_ORDER_CANCELLED',
    );
    expect(calendar.release).toHaveBeenCalledWith(tx, order.id);
    const [update] = tx.serviceOrder.update.mock.calls[0] as unknown as [
      { where: { id: string }; data: { status: string } },
    ];
    expect(update.where).toEqual({ id: order.id });
    expect(update.data.status).toBe('CANCELLED');
    expect(tx.orderNotification.createMany).toHaveBeenCalledWith({
      data: [
        { userId: 'customer-id', orderId: order.id, event: 'ORDER_CANCELLED' },
        {
          userId: 'provider-user-id',
          orderId: order.id,
          event: 'ORDER_CANCELLED',
        },
      ],
    });
    expect(audit.record).toHaveBeenCalledWith(
      expect.objectContaining({ action: 'ORDER_STALE_CANCELLED' }),
      {},
      tx,
    );
  });

  it('refuses to cancel if the order has already moved to service in progress', async () => {
    const { service, tx, wallet } = fixture();
    tx.serviceOrder.findFirst.mockResolvedValue({
      ...order,
      status: ServiceOrderStatus.IN_PROGRESS,
    });
    await expect(
      service.supportCancelStale(
        'staff-id',
        'alert-id',
        'Không thể tiếp tục đơn',
        {},
      ),
    ).rejects.toThrow('Trạng thái đơn không còn phù hợp');
    expect(wallet.release).not.toHaveBeenCalled();
  });

  it('automatically cancels an overdue unstarted order and releases its hold', async () => {
    const { service, tx, wallet, calendar } = fixture();
    await service.cancelUnstartedOverdueOrders();
    expect(wallet.release).toHaveBeenCalledWith(
      tx,
      order,
      'UNSTARTED_ORDER_TIMEOUT',
    );
    expect(calendar.release).toHaveBeenCalledWith(tx, order.id);
    const [update] = tx.serviceOrder.update.mock.calls[0] as unknown as [
      { data: { status: string } },
    ];
    const [closedAlerts] = tx.orderOperationalAlert.updateMany.mock
      .calls[0] as unknown as [{ data: { status: string } }];
    expect(update.data.status).toBe(ServiceOrderStatus.CANCELLED);
    expect(closedAlerts.data.status).toBe('RESOLVED');
    expect(tx.orderNotification.createMany).toHaveBeenCalledTimes(1);
  });

  it('does not automatically cancel an order that started before the worker locked it', async () => {
    const { service, tx, wallet } = fixture();
    tx.serviceOrder.findFirst.mockResolvedValue({
      ...order,
      status: ServiceOrderStatus.IN_PROGRESS,
    });
    await service.cancelUnstartedOverdueOrders();
    expect(wallet.release).not.toHaveBeenCalled();
    expect(tx.serviceOrder.update).not.toHaveBeenCalled();
  });

  it('gives an arrived provider an hour and leaves pending cancellation to support', async () => {
    const { service, tx, wallet } = fixture();
    tx.serviceOrder.findFirst.mockResolvedValue({
      ...order,
      arrivedAt: new Date(Date.now() - 30 * 60_000),
    });
    await service.cancelUnstartedOverdueOrders();
    expect(wallet.release).not.toHaveBeenCalled();

    tx.serviceOrder.findFirst.mockResolvedValue({
      ...order,
      cancellationRequest: { status: 'SUPPORT_REVIEW' },
    });
    await service.cancelUnstartedOverdueOrders();
    expect(wallet.release).not.toHaveBeenCalled();

    tx.serviceOrder.findFirst.mockResolvedValue({
      ...order,
      rescheduleRequests: [{ status: 'PENDING' }],
    });
    await service.cancelUnstartedOverdueOrders();
    expect(wallet.release).not.toHaveBeenCalled();
  });

  it('customer approval of bilateral cancellation releases wallet/calendar/voucher and resolves open alerts', async () => {
    const { service, tx, wallet, calendar } = fixture();
    tx.serviceOrder.findFirst.mockResolvedValue({
      ...order,
      walletHold: {
        id: 'hold-1',
        walletId: 'wallet-1',
        amount: 20_000,
        status: 'ACTIVE',
      },
      cancellationRequest: {
        status: 'PENDING_CUSTOMER',
        reason: 'CUSTOMER_NO_SHOW',
      },
      customer: { id: 'customer-id', fullName: 'Khách', phone: '0900' },
      statusHistory: [],
    });
    (tx.serviceOrder as Record<string, unknown>).findUniqueOrThrow = jest
      .fn()
      .mockResolvedValue({
        ...order,
        status: ServiceOrderStatus.CANCELLED,
        customer: { id: 'customer-id', fullName: 'Khách', phone: '0900' },
        statusHistory: [],
      });

    const result = await service.customerDecide(
      'customer-id',
      order.id,
      { approve: true },
      {},
    );

    expect(result.success).toBe(true);
    expect(wallet.release).toHaveBeenCalledWith(
      tx,
      expect.objectContaining({ id: order.id }),
      'CANCELLATION_APPROVED',
    );
    expect(calendar.release).toHaveBeenCalledWith(tx, order.id);
    expect(tx.voucherRedemption.updateMany).toHaveBeenCalledWith({
      where: { orderId: order.id, status: 'RESERVED' },
      data: { status: 'RELEASED' },
    });
    expect(tx.orderOperationalAlert.updateMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { orderId: order.id, status: { in: ['OPEN', 'ACKNOWLEDGED'] } },
      }),
    );
  });
});
