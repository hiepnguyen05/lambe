import { canReceiveOrderPush } from './order-notification-recipient.policy';

describe('order push recipient policy', () => {
  const order = {
    customerId: 'customer',
    status: 'PENDING_PROVIDER' as const,
    providerResponseDeadlineAt: new Date(Date.now() + 600000),
    provider: {
      userId: 'provider',
      status: 'ACTIVE' as const,
      user: { status: 'ACTIVE' as const },
    },
  };

  it('routes order events to the customer and provider only', () => {
    expect(canReceiveOrderPush(order, 'provider', 'ORDER_REQUESTED')).toBe(
      true,
    );
    expect(canReceiveOrderPush(order, 'customer', 'ORDER_ACCEPTED')).toBe(true);
    expect(canReceiveOrderPush(order, 'outsider')).toBe(false);
  });

  it('drops outdated requests and prevents suspended providers from receiving pushes', () => {
    expect(
      canReceiveOrderPush(
        { ...order, status: 'COMPLETED' },
        'provider',
        'ORDER_REQUESTED',
      ),
    ).toBe(false);
    expect(
      canReceiveOrderPush(
        { ...order, providerResponseDeadlineAt: new Date(0) },
        'provider',
        'ORDER_REQUESTED',
      ),
    ).toBe(false);
    expect(
      canReceiveOrderPush(
        {
          ...order,
          provider: { ...order.provider, status: 'SUSPENDED' },
        },
        'provider',
      ),
    ).toBe(false);
    expect(
      canReceiveOrderPush(
        {
          ...order,
          provider: { ...order.provider, user: { status: 'BLOCKED' } },
        },
        'provider',
      ),
    ).toBe(false);
  });
});
