import {
  Injectable,
  Logger,
  ServiceUnavailableException,
  UnauthorizedException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { timingSafeEqual } from 'node:crypto';
import { SePayPgClient } from 'sepay-pg-node';

export interface SePayCheckoutInput {
  invoiceNumber: string;
  amount: number;
  description: string;
  customerId: string;
  topUpId: string;
}

export type SePayCheckoutFields = Record<string, string | number>;

export type SePayBankTransferInfo = {
  bankCode: string;
  bankName: string;
  bankLogoUrl: string;
  accountNumber: string;
  accountName: string;
  transferContent: string;
  qrCodeUrl: string;
};

const BANK_LOGO_SLUGS: Record<string, string> = {
  MB: 'mb',
  MBB: 'mb',
  '970422': 'mb',
  VCB: 'vcb',
  '970436': 'vcb',
  ACB: 'acb',
  '970416': 'acb',
  TCB: 'tcb',
  '970407': 'tcb',
  BIDV: 'bidv',
  '970418': 'bidv',
  VPB: 'vpb',
  '970432': 'vpb',
  TPB: 'tpb',
  '970423': 'tpb',
  STB: 'stb',
  '970403': 'stb',
  OCB: 'ocb',
  '970448': 'ocb',
  MSB: 'msb',
  '970426': 'msb',
  VIB: 'vib',
  '970441': 'vib',
  SHB: 'shb',
  '970443': 'shb',
  HDB: 'hdb',
  '970437': 'hdb',
  CTG: 'ctg',
  ICB: 'ctg',
  '970415': 'ctg',
  AGR: 'agribank',
  VBA: 'agribank',
  '970405': 'agribank',
};

const BANK_CODE_NAMES: Record<string, string> = {
  MB: 'MB Bank',
  MBB: 'MB Bank',
  '970422': 'MB Bank',
  VCB: 'Vietcombank',
  '970436': 'Vietcombank',
  ACB: 'ACB',
  '970416': 'ACB',
  TCB: 'Techcombank',
  '970407': 'Techcombank',
  BIDV: 'BIDV',
  '970418': 'BIDV',
  VPB: 'VPBank',
  '970432': 'VPBank',
  TPB: 'TPBank',
  '970423': 'TPBank',
  STB: 'Sacombank',
  '970403': 'Sacombank',
  OCB: 'OCB',
  '970448': 'OCB',
  MSB: 'MSB',
  '970426': 'MSB',
  VIB: 'VIB',
  '970441': 'VIB',
  SHB: 'SHB',
  '970443': 'SHB',
  HDB: 'HDBank',
  '970437': 'HDBank',
  CTG: 'VietinBank',
  ICB: 'VietinBank',
  '970415': 'VietinBank',
  AGR: 'Agribank',
  VBA: 'Agribank',
  '970405': 'Agribank',
};

@Injectable()
export class SePayPaymentGateway {
  private readonly logger = new Logger(SePayPaymentGateway.name);
  private activeQrRequests = 0;

  constructor(private readonly config: ConfigService) {}

  createCheckout(input: SePayCheckoutInput): {
    checkoutUrl: string;
    fields: SePayCheckoutFields;
  } {
    this.assertEnabled();
    const merchantId = this.value('sepay.merchantId');
    const client = new SePayPgClient({
      env: this.environment(),
      merchant_id: merchantId,
      secret_key: this.value('sepay.secretKey'),
    });
    const baseUrl = this.value('sepay.publicBaseUrl').replace(/\/$/, '');
    const callback = (result: 'success' | 'error' | 'cancel') =>
      `${baseUrl}/api/payments/sepay/${result}?topUpId=${encodeURIComponent(input.topUpId)}`;
    // SePay signs in field insertion order; explicitly include merchant so
    // the SDK cannot append it in a different position.
    const fields = client.checkout.initOneTimePaymentFields({
      order_amount: input.amount,
      merchant: merchantId,
      currency: 'VND',
      operation: 'PURCHASE',
      order_description: input.description,
      order_invoice_number: input.invoiceNumber,
      customer_id: input.customerId,
      payment_method: 'BANK_TRANSFER',
      success_url: callback('success'),
      error_url: callback('error'),
      cancel_url: callback('cancel'),
      custom_data: input.topUpId,
    });
    return {
      checkoutUrl: client.checkout.initCheckoutUrl(),
      fields,
    };
  }

  assertValidIpnSecret(actual?: string): void {
    this.assertEnabled();
    const expected = Buffer.from(this.value('sepay.ipnSecretKey'), 'utf8');
    const received = Buffer.from(actual ?? '', 'utf8');
    if (
      expected.length === 0 ||
      expected.length !== received.length ||
      !timingSafeEqual(expected, received)
    ) {
      throw new UnauthorizedException('SePay X-Secret-Key không hợp lệ.');
    }
  }

  isCheckoutForCurrentEnvironment(checkout: unknown): boolean {
    if (
      !this.isEnabled() ||
      typeof checkout !== 'object' ||
      checkout === null ||
      !('checkoutUrl' in checkout)
    ) {
      return false;
    }
    const url = checkout.checkoutUrl;
    const fields = 'fields' in checkout ? checkout.fields : null;
    if (
      typeof fields !== 'object' ||
      fields === null ||
      !('merchant' in fields) ||
      fields.merchant !== this.value('sepay.merchantId')
    ) {
      return false;
    }
    if (this.environment() === 'production') {
      return url === 'https://pay.sepay.vn/v1/checkout/init';
    }
    return (
      url === 'https://pay-sandbox.sepay.vn/v1/checkout/init' ||
      url === 'https://sandbox.pay.sepay.vn/v1/checkout/init'
    );
  }

  checkoutPageUrl(topUpId: string): string {
    const baseUrl = this.value('sepay.publicBaseUrl').replace(/\/$/, '');
    return `${baseUrl}/api/payments/sepay/checkout/${encodeURIComponent(topUpId)}`;
  }

  buildBankTransferInfo(input: {
    amount: number;
    transferContent: string;
  }): SePayBankTransferInfo | null {
    const bankCode = this.config.get<string>('sepay.bankCode', '').trim();
    const accountNumber = this.config
      .get<string>('sepay.accountNumber', '')
      .trim();
    if (!bankCode || !accountNumber) {
      return null;
    }

    const bankName =
      this.config.get<string>('sepay.bankName', '').trim() || bankCode;
    const accountName = this.config.get<string>('sepay.accountName', '').trim();
    const template =
      this.config.get<string>('sepay.qrTemplate', 'compact').trim() ||
      'compact';

    const params = new URLSearchParams({
      acc: accountNumber,
      bank: bankCode,
      amount: String(Math.round(input.amount)),
      des: input.transferContent,
      template,
    });

    return {
      bankCode,
      bankName,
      bankLogoUrl: this.resolveBankLogoUrl(bankCode),
      accountNumber,
      accountName,
      transferContent: input.transferContent,
      qrCodeUrl: `https://qr.sepay.vn/img?${params.toString()}`,
    };
  }

  async cancelOrder(invoiceNumber: string): Promise<void> {
    if (!this.isEnabled()) return;
    try {
      const response = await fetch(`${this.apiBaseUrl()}/order/cancel`, {
        method: 'POST',
        headers: {
          authorization: this.apiAuthorization(),
          'content-type': 'application/json',
        },
        body: JSON.stringify({ order_invoice_number: invoiceNumber }),
        redirect: 'error',
        signal: AbortSignal.timeout(5000),
      });
      if (!response.ok)
        this.logger.warn(`SePay order cancellation HTTP ${response.status}`);
      await response.body?.cancel();
    } catch {
      this.logger.warn('Could not confirm remote SePay order cancellation.');
    }
  }

  async getOrderDetail(invoiceNumber: string): Promise<unknown> {
    this.assertEnabled();
    const response = await fetch(
      `${this.apiBaseUrl()}/order/detail/${encodeURIComponent(invoiceNumber)}`,
      {
        headers: {
          authorization: this.apiAuthorization(),
          accept: 'application/json',
        },
        redirect: 'error',
        signal: AbortSignal.timeout(5000),
      },
    );
    if (response.status === 404) {
      await response.body?.cancel();
      return null;
    }
    if (!response.ok) {
      await response.body?.cancel();
      throw new Error(`SePay order detail HTTP ${response.status}`);
    }
    return response.json();
  }

  private apiBaseUrl(): string {
    return this.environment() === 'production'
      ? 'https://pgapi.sepay.vn/v1'
      : 'https://pgapi-sandbox.sepay.vn/v1';
  }

  private apiAuthorization(): string {
    return (
      'Basic ' +
      Buffer.from(
        `${this.value('sepay.merchantId')}:${this.value('sepay.secretKey')}`,
      ).toString('base64')
    );
  }

  async resolveBankTransferInfo(
    checkout: { checkoutUrl: string; fields: SePayCheckoutFields },
    input: { amount: number; transferContent: string },
  ): Promise<SePayBankTransferInfo | null> {
    // Use a QR issued by an initialized checkout, rather than a bank transfer
    // that may not correspond to an order at SePay.
    if (
      !this.isCheckoutForCurrentEnvironment(checkout) ||
      this.activeQrRequests >= 8
    )
      return null;
    this.activeQrRequests++;
    try {
      const body = new URLSearchParams();
      for (const [key, value] of Object.entries(checkout.fields)) {
        body.append(key, String(value));
      }
      const signal = AbortSignal.timeout(5000);
      let response = await fetch(checkout.checkoutUrl, {
        method: 'POST',
        headers: {
          'content-type': 'application/x-www-form-urlencoded',
          accept: 'text/html,application/xhtml+xml',
        },
        body: body.toString(),
        redirect: 'manual',
        signal,
      });
      for (let i = 0; i < 3 && [301, 302, 303].includes(response.status); i++) {
        const location = response.headers.get('location');
        await response.body?.cancel();
        if (!location) return null;
        const next = new URL(location, response.url || checkout.checkoutUrl);
        if (next.origin !== new URL(checkout.checkoutUrl).origin) return null;
        response = await fetch(next, { redirect: 'manual', signal });
      }
      if (!response.ok) {
        return null;
      }
      const html = await response.text();
      return this.parseCheckoutHtmlForBankTransfer(html, input);
    } catch {
      this.logger.warn(
        'Could not resolve inline SePay QR from checkout session.',
      );
      return null;
    } finally {
      this.activeQrRequests--;
    }
  }

  parseCheckoutHtmlForBankTransfer(
    html: string,
    fallback: { amount: number; transferContent: string },
  ): SePayBankTransferInfo | null {
    const qrMatch = html.match(
      /https:\/\/(?:vietqr\.app|qr\.sepay\.vn)\/img\?[^"'<>\s)]+/i,
    );
    if (!qrMatch) {
      return null;
    }
    const qrCodeUrl = qrMatch[0].replaceAll('&amp;', '&');
    let parsedUrl: URL;
    try {
      parsedUrl = new URL(qrCodeUrl);
    } catch {
      return null;
    }
    const accountNumber =
      parsedUrl.searchParams.get('acc')?.trim() ||
      this.extractTagText(
        html,
        /class="account-number"[^>]*>([\s\S]*?)<\/span>/i,
      ) ||
      '';
    const rawBank = parsedUrl.searchParams.get('bank')?.trim() ?? '';
    const qrAmount = parsedUrl.searchParams.get('amount');
    if (
      !accountNumber ||
      !rawBank ||
      !qrAmount ||
      !/^\d+(?:\.0{1,2})?$/.test(qrAmount) ||
      Number(qrAmount) !== fallback.amount
    ) {
      return null;
    }
    const transferContent = parsedUrl.searchParams.get('des')?.trim();
    if (!transferContent) return null;

    const bankLogoUrlMatch = html.match(
      /https:\/\/[^"'<>\s]+banklogo\/[^"'<>\s]+/i,
    );
    const bankLogoAlt = this.extractTagText(
      html,
      /banklogo\/[^"]+"\s+alt="([^"]+)"/i,
    );
    const htmlBankName = this.extractTagText(
      html,
      /banklogo\/[^>]+>\s*<span[^>]*>([\s\S]*?)<\/span>/i,
    );
    const bankCode = bankLogoAlt || rawBank;
    const bankName =
      htmlBankName ||
      BANK_CODE_NAMES[bankCode.toUpperCase()] ||
      BANK_CODE_NAMES[rawBank.toUpperCase()] ||
      this.config.get<string>('sepay.bankName', '').trim() ||
      bankCode;
    const bankLogoUrl =
      bankLogoUrlMatch?.[0] ||
      this.resolveBankLogoUrl(bankCode) ||
      this.resolveBankLogoUrl(rawBank);
    const accountName =
      this.extractTagText(
        html,
        /class="(?:account-name|account-holder)"[^>]*>([\s\S]*?)<\/span>/i,
      ) || this.config.get<string>('sepay.accountName', '').trim();

    return {
      bankCode,
      bankName,
      bankLogoUrl,
      accountNumber,
      accountName,
      transferContent,
      qrCodeUrl,
    };
  }

  resolveBankLogoUrl(bankCodeOrBin: string): string {
    const slug = BANK_LOGO_SLUGS[bankCodeOrBin.trim().toUpperCase()];
    if (!slug) return '';
    return `https://my.sepay.vn/assets/images/banklogo/${slug}-icon.png`;
  }

  private extractTagText(html: string, pattern: RegExp): string {
    const match = html.match(pattern);
    if (!match?.[1]) return '';
    return match[1]
      .replace(/<[^>]+>/g, '')
      .replace(/\s+/g, ' ')
      .trim();
  }

  isEnabled(): boolean {
    return this.config.get<boolean>('sepay.enabled', false);
  }

  private assertEnabled(): void {
    if (!this.isEnabled()) {
      throw new ServiceUnavailableException('Thanh toán SePay chưa được bật.');
    }
  }

  private environment(): 'sandbox' | 'production' {
    return this.config.get<'sandbox' | 'production'>(
      'sepay.environment',
      'sandbox',
    );
  }

  private value(key: string): string {
    return this.config.getOrThrow<string>(key);
  }
}
