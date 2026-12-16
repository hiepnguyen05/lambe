import { ConfigService } from '@nestjs/config';
import { UnauthorizedException } from '@nestjs/common';
import { createHmac } from 'node:crypto';
import { SePayPaymentGateway } from './sepay-payment.gateway';

describe('SePayPaymentGateway', () => {
  const gateway = new SePayPaymentGateway(
    new ConfigService({
      sepay: {
        enabled: true,
        environment: 'production',
        merchantId: 'SP-LIVE-example',
        secretKey: 'merchant-key-for-checkout',
        ipnSecretKey: 'independent-ipn-key',
        publicBaseUrl: 'https://api.example.test',
      },
    }),
  );

  it('accepts only the independent IPN authentication key', () => {
    expect(() =>
      gateway.assertValidIpnSecret('independent-ipn-key'),
    ).not.toThrow();
    expect(() =>
      gateway.assertValidIpnSecret('merchant-key-for-checkout'),
    ).toThrow(UnauthorizedException);
    expect(() => gateway.assertValidIpnSecret()).toThrow(UnauthorizedException);
  });

  it('accepts only the production checkout URL when configured for production', () => {
    const productionCheckout = gateway.createCheckout({
      invoiceNumber: 'LS123',
      amount: 1000,
      description: 'Wallet top-up',
      customerId: 'user-id',
      topUpId: 'top-up-id',
    });
    expect(gateway.isCheckoutForCurrentEnvironment(productionCheckout)).toBe(
      true,
    );
    expect(
      gateway.isCheckoutForCurrentEnvironment({
        checkoutUrl: 'https://pay-sandbox.sepay.vn/v1/checkout/init',
      }),
    ).toBe(false);
    expect(
      gateway.isCheckoutForCurrentEnvironment({
        ...productionCheckout,
        fields: { ...productionCheckout.fields, merchant: 'different' },
      }),
    ).toBe(false);
  });

  it('loads order detail from the fixed authenticated API without following redirects', async () => {
    const fetchMock = jest
      .spyOn(globalThis, 'fetch')
      .mockResolvedValueOnce(
        new Response(JSON.stringify({ data: { order_status: 'CAPTURED' } }), {
          status: 200,
        }),
      );
    try {
      await expect(gateway.getOrderDetail('LS123')).resolves.toEqual({
        data: { order_status: 'CAPTURED' },
      });
      expect(fetchMock).toHaveBeenCalledWith(
        'https://pgapi.sepay.vn/v1/order/detail/LS123',
        expect.objectContaining({
          redirect: 'error',
          headers: expect.objectContaining({
            authorization: `Basic ${Buffer.from('SP-LIVE-example:merchant-key-for-checkout').toString('base64')}`,
          }),
          signal: expect.any(AbortSignal),
        }),
      );
    } finally {
      fetchMock.mockRestore();
    }
  });

  it('does not send checkout data to an unexpected redirected origin', async () => {
    const checkout = gateway.createCheckout({
      invoiceNumber: 'LS123',
      amount: 1000,
      description: 'Wallet top-up',
      customerId: 'user-id',
      topUpId: 'top-up-id',
    });
    const fetchMock = jest
      .spyOn(globalThis, 'fetch')
      .mockResolvedValueOnce(
        new Response(null, {
          status: 302,
          headers: { location: 'https://untrusted.example/checkout' },
        }),
      );
    try {
      await expect(
        gateway.resolveBankTransferInfo(checkout, {
          amount: 1000,
          transferContent: 'LS123',
        }),
      ).resolves.toBeNull();
      expect(fetchMock).toHaveBeenCalledTimes(1);
    } finally {
      fetchMock.mockRestore();
    }
  });

  it('does not present a QR with a different amount or missing transfer reference', () => {
    const input = { amount: 1000, transferContent: 'LS123' };
    expect(
      gateway.parseCheckoutHtmlForBankTransfer(
        '<img src="https://qr.sepay.vn/img?acc=123&bank=MB&amount=900&des=LS123">',
        input,
      ),
    ).toBeNull();
    expect(
      gateway.parseCheckoutHtmlForBankTransfer(
        '<img src="https://qr.sepay.vn/img?acc=123&bank=MB&amount=1000">',
        input,
      ),
    ).toBeNull();
  });

  it('signs checkout fields in the documented SePay order', () => {
    const { fields } = gateway.createCheckout({
      invoiceNumber: 'LS123',
      amount: 1000,
      description: 'Wallet top-up',
      customerId: 'user-id',
      topUpId: 'top-up-id',
    });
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
    const expectedSignature = createHmac('sha256', 'merchant-key-for-checkout')
      .update(signedKeys.map((key) => `${key}=${fields[key]}`).join(','))
      .digest('base64');
    expect(Object.keys(fields)).toEqual([
      ...signedKeys,
      'custom_data',
      'signature',
    ]);
    expect(fields.signature).toBe(expectedSignature);
  });

  it('builds VietQR bank transfer info only when bankCode and accountNumber are configured', () => {
    expect(
      gateway.buildBankTransferInfo({
        amount: 200000,
        transferContent: 'LS123',
      }),
    ).toBeNull();

    const bankGateway = new SePayPaymentGateway(
      new ConfigService({
        sepay: {
          bankCode: 'MB',
          bankName: 'MB Bank',
          accountNumber: '0901234567',
          accountName: 'CONG TY LAMBE',
          qrTemplate: 'compact',
        },
      }),
    );

    const info = bankGateway.buildBankTransferInfo({
      amount: 200000,
      transferContent: 'LS123',
    });
    expect(info).toEqual({
      bankCode: 'MB',
      bankName: 'MB Bank',
      bankLogoUrl: 'https://my.sepay.vn/assets/images/banklogo/mb-icon.png',
      accountNumber: '0901234567',
      accountName: 'CONG TY LAMBE',
      transferContent: 'LS123',
      qrCodeUrl:
        'https://qr.sepay.vn/img?acc=0901234567&bank=MB&amount=200000&des=LS123&template=compact',
    });
  });

  it('extracts qr.sepay.vn and vietqr.app image URL and bank details from SePay checkout HTML', () => {
    const sepayQrHtml = `
      <div class="qr-box">
        <img src="https://qr.sepay.vn/img?acc=VQRQA12345&amp;bank=MB&amp;amount=200000&amp;des=LS999" alt="QR" />
      </div>
    `;
    expect(
      gateway.parseCheckoutHtmlForBankTransfer(sepayQrHtml, {
        amount: 200000,
        transferContent: 'FALLBACK',
      }),
    ).toEqual({
      bankCode: 'MB',
      bankName: 'MB Bank',
      bankLogoUrl: 'https://my.sepay.vn/assets/images/banklogo/mb-icon.png',
      accountNumber: 'VQRQA12345',
      accountName: '',
      transferContent: 'LS999',
      qrCodeUrl:
        'https://qr.sepay.vn/img?acc=VQRQA12345&bank=MB&amount=200000&des=LS999',
    });

    const vietQrHtml = `
      <img src="https://vietqr.app/img?bank=970418&acc=96247ZQHQL&template=&des=PAY47506B225EE389F71&amount=2000" class="qrcode" />
      <img src="https://my.sepay.vn/assets/images/banklogo/bidv-icon.png" alt="BIDV" />
      <span>Ngân hàng TMCP Đầu tư và Phát triển Việt Nam BIDV</span>
      <span class="account-number">96247ZQHQL</span>
      <span class="remark"> PAY47506B225EE389F71 </span>
    `;
    expect(
      gateway.parseCheckoutHtmlForBankTransfer(vietQrHtml, {
        amount: 2000,
        transferContent: 'FALLBACK',
      }),
    ).toEqual({
      bankCode: 'BIDV',
      bankName: 'Ngân hàng TMCP Đầu tư và Phát triển Việt Nam BIDV',
      bankLogoUrl: 'https://my.sepay.vn/assets/images/banklogo/bidv-icon.png',
      accountNumber: '96247ZQHQL',
      accountName: '',
      transferContent: 'PAY47506B225EE389F71',
      qrCodeUrl:
        'https://vietqr.app/img?bank=970418&acc=96247ZQHQL&template=&des=PAY47506B225EE389F71&amount=2000',
    });
  });
});
