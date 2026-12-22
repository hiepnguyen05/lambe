import {
  BadRequestException,
  ConflictException,
  GoneException,
  ServiceUnavailableException,
  UnauthorizedException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { WalletTopUpStatus } from '@prisma/client';
import { createHmac } from 'node:crypto';
import { SePayPaymentGateway } from '../../../infrastructure/payment/sepay-payment.gateway';
import { WalletService } from './wallet.service';
import { renderSePayReturnPage } from './sepay-pages';

function createContext() {
  const topUp = {
    id: 'top-up-id',
    walletId: 'wallet-id',
    provider: 'SEPAY',
    amount: 100000,
    status: WalletTopUpStatus.PENDING_PAYMENT,
    orderId: 'LS123',
    payUrl: 'https://checkout.example.test',
    checkoutData: {
      checkoutUrl: 'https://pay-sandbox.sepay.vn/v1/checkout/init',
      fields: {},
    },
  };
  const prisma = {
    auditLog: { upsert: jest.fn() },
    walletTopUpIncident: { upsert: jest.fn() },
    walletTopUpRequest: {
      create: jest.fn(),
      findFirst: jest.fn().mockResolvedValue(topUp),
      findUnique: jest.fn().mockResolvedValue(topUp),
    },
    providerProfile: {
      findUnique: jest.fn().mockResolvedValue({
        wallet: { id: topUp.walletId, balanceAmount: 50000, heldAmount: 0 },
      }),
    },
  };
  const sepay = {
    isEnabled: jest.fn(() => false),
    isCheckoutForCurrentEnvironment: jest.fn(() => true),
    createCheckout: jest.fn(() => {
      throw new ServiceUnavailableException();
    }),
    assertValidIpnSecret: jest.fn((secret?: string) => {
      if (secret !== 'secret') throw new UnauthorizedException();
    }),
  };
  const settlement = { succeed: jest.fn(), fail: jest.fn() };
  const reconciliation = {
    requestCheck: jest.fn().mockResolvedValue({
      row: topUp,
      reconcileStatus: 'QUEUED',
      retryAfterSeconds: 30,
    }),
  };
  const service = new WalletService(
    prisma as never,
    sepay as never,
    settlement as never,
    {} as never,
    reconciliation as never,
  );
  const payload = {
    timestamp: 1757058220,
    notification_type: 'ORDER_PAID' as const,
    order: {
      order_invoice_number: topUp.orderId,
      order_amount: '100000.00',
      order_currency: 'VND',
      order_status: 'CAPTURED',
    },
    transaction: {
      transaction_id: 'sepay-transaction-id',
      transaction_amount: '100000',
      transaction_currency: 'VND',
      transaction_status: 'APPROVED',
      transaction_type: 'PAYMENT',
    },
  };
  return { service, prisma, sepay, settlement, reconciliation, payload, topUp };
}

describe('WalletService top-ups', () => {
  it('accepts an owner-scoped reconciliation without marking the payment successful', async () => {
    const { service, topUp, reconciliation } = createContext();
    await expect(
      service.requestTopUpReconciliation('user-id', topUp.id),
    ).resolves.toMatchObject({
      data: {
        status: 'PENDING_PAYMENT',
        reconcileStatus: 'QUEUED',
        retryAfterSeconds: 30,
      },
    });
    expect(reconciliation.requestCheck).toHaveBeenCalledWith(topUp.id);
  });

  it('does not queue another wallet’s reconciliation', async () => {
    const { service, prisma, topUp, reconciliation } = createContext();
    prisma.walletTopUpRequest.findFirst.mockResolvedValueOnce(null);
    await expect(
      service.requestTopUpReconciliation('user-id', topUp.id),
    ).rejects.toMatchObject({ status: 404 });
    expect(reconciliation.requestCheck).not.toHaveBeenCalled();
  });
  it('reuses a scoped idempotency key without calling the checkout gateway again', async () => {
    const { service, prisma, sepay, topUp } = createContext();
    const dto = {
      amount: topUp.amount,
      idempotencyKey: 'ac204af1-5662-49fe-8f34-aa0cefe4ccbb',
    };
    prisma.walletTopUpRequest.findUnique.mockResolvedValueOnce(topUp);
    await expect(
      service.createSePayTopUp('user-id', dto, {}),
    ).resolves.toMatchObject({ data: { id: topUp.id } });
    expect(sepay.createCheckout).not.toHaveBeenCalled();
    expect(prisma.walletTopUpRequest.findUnique).toHaveBeenCalledWith({
      where: {
        requestId: expect.stringMatching(/^LSR[0-9a-f]{64}$/) as unknown,
      },
    });
    await expect(
      service.createSePayTopUp('user-id', { ...dto, amount: 200000 }, {}),
    ).rejects.toBeInstanceOf(ConflictException);
  });

  it.each([
    { count: 0, pendingAmount: 0, balanceAmount: 50000, allowed: true },
    { count: 5, pendingAmount: 0, balanceAmount: 50000, allowed: false },
    {
      count: 1,
      pendingAmount: 100000,
      balanceAmount: 1_999_900_000,
      allowed: false,
    },
  ])(
    'checks pending limits and persists before contacting SePay (%j)',
    async ({ count, pendingAmount, balanceAmount, allowed }) => {
      const { topUp } = createContext();
      const checkout = {
        checkoutUrl: 'https://pay.sepay.vn/v1/checkout/init',
        fields: { merchant: 'test' },
      };
      const record = {
        ...topUp,
        checkoutData: checkout,
        expiresAt: new Date(Date.now() + 60_000),
      };
      const tx = {
        $queryRaw: jest.fn(),
        providerWallet: {
          findUniqueOrThrow: jest.fn().mockResolvedValue({ balanceAmount }),
        },
        walletTopUpRequest: {
          create: jest.fn().mockResolvedValue(record),
          aggregate: jest.fn().mockResolvedValue({
            _count: { _all: count },
            _sum: { amount: pendingAmount },
          }),
        },
      };
      const prisma = {
        providerProfile: {
          findUnique: jest
            .fn()
            .mockResolvedValue({ wallet: { id: topUp.walletId } }),
        },
        $transaction: async (work: (client: typeof tx) => Promise<unknown>) =>
          work(tx),
        walletTopUpRequest: {
          findUniqueOrThrow: jest.fn().mockResolvedValue(record),
        },
      };
      const audit = { record: jest.fn() };
      const sepay = {
        createCheckout: jest.fn(() => checkout),
        checkoutPageUrl: jest.fn(() => 'https://example.test'),
        isCheckoutForCurrentEnvironment: jest.fn(() => true),
        resolveBankTransferInfo: jest.fn(() => {
          expect(tx.walletTopUpRequest.create).toHaveBeenCalledTimes(1);
          expect(audit.record).toHaveBeenCalledWith(
            expect.objectContaining({ action: 'SEPAY_TOP_UP_CREATED' }),
            {},
            tx,
          );
          return null;
        }),
      };
      const service = new WalletService(
        prisma as never,
        sepay as never,
        {} as never,
        audit as never,
        {} as never,
      );
      const creation = service.createSePayTopUp(
        'user-id',
        { amount: topUp.amount },
        {},
      );
      if (allowed) {
        await expect(creation).resolves.toMatchObject({ success: true });
      } else {
        await expect(creation).rejects.toBeInstanceOf(ConflictException);
        expect(tx.walletTopUpRequest.create).not.toHaveBeenCalled();
        expect(sepay.resolveBankTransferInfo).not.toHaveBeenCalled();
      }
    },
  );

  it('does not overwrite a successful payment if cancellation loses the race', async () => {
    const { topUp } = createContext();
    const prisma = {
      providerProfile: {
        findUnique: jest
          .fn()
          .mockResolvedValue({ wallet: { id: topUp.walletId } }),
      },
      walletTopUpRequest: {
        findFirst: jest.fn().mockResolvedValue(topUp),
        updateMany: jest.fn().mockResolvedValue({ count: 0 }),
        findUniqueOrThrow: jest
          .fn()
          .mockResolvedValue({ ...topUp, status: WalletTopUpStatus.SUCCEEDED }),
      },
    };
    const sepay = { cancelOrder: jest.fn() };
    const service = new WalletService(
      prisma as never,
      sepay as never,
      {} as never,
      {} as never,
      {} as never,
    );
    const result = await service.cancelTopUp('user-id', topUp.id, {});
    expect(result.data.status).toBe('SUCCEEDED');
    expect(prisma.walletTopUpRequest.updateMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { id: topUp.id, status: WalletTopUpStatus.PENDING_PAYMENT },
      }),
    );
    expect(sepay.cancelOrder).not.toHaveBeenCalled();
  });

  it('rebuilds and signs the HTML form after PostgreSQL JSONB reordered the fields', async () => {
    const { prisma, topUp } = createContext();
    const gateway = new SePayPaymentGateway(
      new ConfigService({
        sepay: {
          enabled: true,
          environment: 'production',
          merchantId: 'SP-LIVE-example',
          secretKey: 'merchant-key-for-checkout',
          publicBaseUrl: 'https://api.example.test',
        },
      }),
    );
    const checkout = gateway.createCheckout({
      invoiceNumber: topUp.orderId,
      amount: topUp.amount,
      description: 'Wallet top-up',
      customerId: 'user-id',
      topUpId: topUp.id,
    });
    const fields = Object.fromEntries(
      Object.entries(checkout.fields).sort(
        ([a], [b]) => a.length - b.length || a.localeCompare(b),
      ),
    );
    const record = {
      ...topUp,
      orderInfo: 'Wallet top-up',
      expiresAt: new Date(Date.now() + 60_000),
      checkoutData: {
        ...checkout,
        fields: { ...fields, signature: 'old-signature' },
      },
    };
    prisma.walletTopUpRequest.findFirst.mockResolvedValue(record);
    const service = new WalletService(
      prisma as never,
      gateway,
      {} as never,
      {} as never,
      {} as never,
    );
    const { html } = await service.getSePayCheckoutPage(topUp.id);
    const submitted = Array.from(
      html.matchAll(/name="([^"]+)" value="([^"]*)"/g),
      ([, key, value]): [string, string] => [key, value],
    );
    const signedKeys = [
      'order_amount',
      'merchant',
      'currency',
      'operation',
      'order_description',
      'order_invoice_number',
      'customer_id',
      'payment_method',
      'success_url',
      'error_url',
      'cancel_url',
    ];
    const entries = Object.fromEntries(submitted);
    const signature = createHmac('sha256', 'merchant-key-for-checkout')
      .update(signedKeys.map((key) => `${key}=${entries[key]}`).join(','))
      .digest('base64');
    expect(submitted.map(([key]) => key)).toEqual([
      ...signedKeys,
      'custom_data',
      'signature',
    ]);
    expect(entries.signature).toBe(signature);
    expect(entries.order_amount).toBe(String(topUp.amount));
    expect(entries.order_invoice_number).toBe(topUp.orderId);

    prisma.walletTopUpRequest.findFirst.mockResolvedValue({
      ...record,
      checkoutData: {
        ...checkout,
        fields: { ...fields, merchant: 'different-merchant' },
      },
    });
    await expect(service.getSePayCheckoutPage(topUp.id)).rejects.toBeInstanceOf(
      GoneException,
    );
  });

  it('preserves historical MoMo top-ups without returning their checkout links', async () => {
    const { service, prisma, topUp } = createContext();
    prisma.walletTopUpRequest.findFirst.mockResolvedValueOnce({
      ...topUp,
      provider: 'MOMO',
      momoTransId: 'historic-payment',
      status: WalletTopUpStatus.SUCCEEDED,
    });

    await expect(service.getTopUp('user-id', topUp.id)).resolves.toMatchObject({
      data: {
        provider: 'MOMO',
        momoTransId: 'historic-payment',
        status: WalletTopUpStatus.SUCCEEDED,
        payUrl: null,
      },
    });
    expect(prisma.walletTopUpRequest.findFirst).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { id: topUp.id, walletId: topUp.walletId },
      }),
    );
  });

  it('reports SePay availability and does not create rows while it is disabled', async () => {
    const { service, prisma, sepay } = createContext();
    await expect(service.getWallet('user-id')).resolves.toMatchObject({
      data: { sepayTopUpAvailable: false },
    });
    await expect(
      service.createSePayTopUp('user-id', { amount: 100000 }, {}),
    ).rejects.toBeInstanceOf(ServiceUnavailableException);
    expect(prisma.walletTopUpRequest.create).not.toHaveBeenCalled();

    sepay.isEnabled.mockReturnValue(true);
    await expect(service.getWallet('user-id')).resolves.toMatchObject({
      data: { sepayTopUpAvailable: true },
    });
  });

  it('renders escaped HTML return pages for success, error, and cancel callbacks', () => {
    const successPage = renderSePayReturnPage('success', 'top-up-<script>');
    expect(successPage.html).toContain('CHỜ XÁC NHẬN');
    expect(successPage.html).toContain('top-up-&lt;script&gt;');
    expect(successPage.html).not.toContain('<script>');
    expect(successPage.contentSecurityPolicy).toContain("default-src 'none'");

    const errorPage = renderSePayReturnPage('error');
    expect(errorPage.html).toContain('THẤT BẠI');

    const cancelPage = renderSePayReturnPage('cancel');
    expect(cancelPage.html).toContain('ĐÃ HỦY');
  });
});

describe('WalletService SePay IPN', () => {
  it('acknowledges an authenticated dashboard connectivity test without crediting a wallet', async () => {
    const { service, prisma, sepay, settlement, payload } = createContext();
    prisma.walletTopUpRequest.findUnique.mockResolvedValueOnce(null);

    await service.processSePayIpn('secret', {
      ...payload,
      notification_type: 'PAYMENT_SUCCESS',
      order: {
        ...payload.order,
        custom_data: { test_mode: true, webhook_test: true },
      },
      transaction: { ...payload.transaction, transaction_type: 'CAPTURE' },
    });

    expect(sepay.assertValidIpnSecret).toHaveBeenCalledWith('secret');
    expect(settlement.succeed).not.toHaveBeenCalled();
    expect(settlement.fail).not.toHaveBeenCalled();
  });

  it.each(['test', 'development', 'production'])(
    'requires the secret for a dashboard-shaped payload in %s',
    async (nodeEnv) => {
      const previousEnv = process.env.NODE_ENV;
      process.env.NODE_ENV = nodeEnv;
      try {
        const { service, prisma, sepay, settlement, payload } = createContext();
        prisma.walletTopUpRequest.findUnique.mockResolvedValueOnce(null);
        await expect(
          service.processSePayIpn(undefined, {
            ...payload,
            notification_type: 'PAYMENT_SUCCESS',
            order: {
              ...payload.order,
              custom_data: { test_mode: true, webhook_test: true },
            },
          }),
        ).rejects.toBeInstanceOf(UnauthorizedException);
        expect(sepay.assertValidIpnSecret).toHaveBeenCalledWith(undefined);
        expect(prisma.walletTopUpRequest.findUnique).not.toHaveBeenCalled();
        expect(settlement.succeed).not.toHaveBeenCalled();
      } finally {
        process.env.NODE_ENV = previousEnv;
      }
    },
  );

  it('validates the secret and settles a captured payment', async () => {
    const { service, sepay, settlement, payload, topUp } = createContext();

    await service.processSePayIpn('secret', payload);

    expect(sepay.assertValidIpnSecret).toHaveBeenCalledWith('secret');
    expect(settlement.succeed).toHaveBeenCalledWith({
      topUpId: topUp.id,
      externalTransactionId: payload.transaction.transaction_id,
      resultMessage: 'SePay payment captured.',
    });
  });

  it('rejects an amount that differs from the stored top-up', async () => {
    const { service, payload, prisma, settlement } = createContext();

    await expect(
      service.processSePayIpn('secret', {
        ...payload,
        transaction: { ...payload.transaction, transaction_amount: '99999' },
      }),
    ).rejects.toBeInstanceOf(BadRequestException);
    expect(prisma.auditLog.upsert).toHaveBeenCalledWith(
      expect.objectContaining({
        create: expect.objectContaining({
          action: 'SEPAY_REVIEW_REQUIRED',
          metadata: expect.objectContaining({
            reason: 'AMOUNT_OR_CURRENCY_MISMATCH',
          }) as unknown,
        }) as unknown,
      }),
    );
    expect(settlement.succeed).not.toHaveBeenCalled();
  });

  it('rejects a notification for a top-up created in another environment', async () => {
    const { service, sepay, payload, settlement } = createContext();
    sepay.isCheckoutForCurrentEnvironment.mockReturnValue(false);
    await expect(
      service.processSePayIpn('secret', payload),
    ).rejects.toBeInstanceOf(BadRequestException);
    expect(settlement.succeed).not.toHaveBeenCalled();
  });

  it('records a void without crediting the wallet', async () => {
    const { service, settlement, payload, topUp } = createContext();

    await service.processSePayIpn('secret', {
      ...payload,
      notification_type: 'TRANSACTION_VOID',
    });

    expect(settlement.succeed).not.toHaveBeenCalled();
    expect(settlement.fail).toHaveBeenCalledWith({
      topUpId: topUp.id,
      externalTransactionId: payload.transaction.transaction_id,
      resultMessage: 'SePay transaction voided.',
    });
  });
});
