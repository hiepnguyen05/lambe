import {
  BadGatewayException,
  BadRequestException,
  ConflictException,
  GoneException,
  Injectable,
  Logger,
  NotFoundException,
} from '@nestjs/common';
import {
  Prisma,
  WalletTopUpStatus,
  type WalletTopUpRequest,
} from '@prisma/client';
import { createHash, randomBytes, randomUUID } from 'node:crypto';
import type { RequestMetadata } from '../../../common/http/types/request-metadata.type';
import { AuditService } from '../../../infrastructure/audit/audit.service';
import { PrismaService } from '../../../infrastructure/persistence/postgres/prisma.service';
import {
  SePayCheckoutFields,
  SePayPaymentGateway,
} from '../../../infrastructure/payment/sepay-payment.gateway';
import type { SePayIpnDto } from '../dto/sepay-ipn.dto';
import type {
  CreateWalletTopUpDto,
  WalletTopUpQueryDto,
  WalletTransactionQueryDto,
} from '../dto/wallet.dto';
import {
  MAX_WALLET_BALANCE_AMOUNT,
  WalletTopUpSettlementService,
} from './wallet-top-up-settlement.service';
import { recordPaymentEvent } from './top-up-review';

const TOP_UP_EXPIRY_MINUTES = 30;
const MAX_ACTIVE_TOP_UPS = 5;

@Injectable()
export class WalletService {
  private readonly logger = new Logger(WalletService.name);

  constructor(
    private readonly prisma: PrismaService,
    private readonly sepay: SePayPaymentGateway,
    private readonly settlement: WalletTopUpSettlementService,
    private readonly audit: AuditService,
  ) {}

  async getWallet(userId: string) {
    const wallet = await this.findWallet(userId);
    return {
      success: true,
      data: {
        id: wallet.id,
        balanceAmount: wallet.balanceAmount,
        heldAmount: wallet.heldAmount,
        availableAmount: wallet.balanceAmount - wallet.heldAmount,
        currencyCode: wallet.currencyCode,
        sepayTopUpAvailable: this.sepay.isEnabled(),
        updatedAt: wallet.updatedAt,
      },
    };
  }

  async getTransactions(userId: string, query: WalletTransactionQueryDto) {
    const wallet = await this.findWallet(userId);
    const data = await this.prisma.walletTransaction.findMany({
      where: { walletId: wallet.id, type: query.type },
      orderBy: { createdAt: 'desc' },
      take: query.limit ?? 20,
      select: {
        id: true,
        orderId: true,
        type: true,
        amount: true,
        balanceBeforeAmount: true,
        balanceAfterAmount: true,
        heldBeforeAmount: true,
        heldAfterAmount: true,
        reason: true,
        createdAt: true,
      },
    });
    return { success: true, data };
  }

  async getTopUps(userId: string, query: WalletTopUpQueryDto) {
    const wallet = await this.findWallet(userId);
    const topUps = await this.prisma.walletTopUpRequest.findMany({
      where: { walletId: wallet.id, status: query.status },
      orderBy: { createdAt: 'desc' },
      take: query.limit ?? 20,
      select: {
        id: true,
        amount: true,
        status: true,
        provider: true,
        orderId: true,
        payUrl: true,
        checkoutData: true,
        momoTransId: true,
        sepayTransId: true,
        resultCode: true,
        resultMessage: true,
        paidAt: true,
        expiresAt: true,
        createdAt: true,
        updatedAt: true,
      },
    });
    return {
      success: true,
      data: topUps.map((item) => this.presentTopUp(item)),
    };
  }

  async createSePayTopUp(
    userId: string,
    dto: CreateWalletTopUpDto,
    request: RequestMetadata,
  ) {
    const wallet = await this.findWallet(userId);
    const suffix = randomUUID().replaceAll('-', '');
    const orderId = `LS${suffix}`;
    const requestId = dto.idempotencyKey
      ? `LSR${createHash('sha256')
          .update(JSON.stringify([wallet.id, dto.idempotencyKey.toLowerCase()]))
          .digest('hex')}`
      : `LSR${randomUUID().replaceAll('-', '')}`;
    const replay = (row: WalletTopUpRequest) => {
      if (
        row.walletId !== wallet.id ||
        row.provider !== 'SEPAY' ||
        row.amount !== dto.amount
      ) {
        throw new ConflictException(
          'Idempotency key already used for a different top-up.',
        );
      }
      return { success: true, data: this.presentTopUp(row) };
    };
    if (dto.idempotencyKey) {
      const existing = await this.prisma.walletTopUpRequest.findUnique({
        where: { requestId },
      });
      if (existing) return replay(existing);
    }
    const orderInfo = `Nap vi Lambe ${dto.amount} VND`;
    const expiresAt = new Date(Date.now() + TOP_UP_EXPIRY_MINUTES * 60_000);
    const id = randomUUID();
    const checkout = this.sepay.createCheckout({
      invoiceNumber: orderId,
      amount: dto.amount,
      description: orderInfo,
      customerId: userId,
      topUpId: id,
    });
    // Persist the invoice before exposing it to SePay. Keep network calls outside the transaction.
    let topUp: WalletTopUpRequest;
    try {
      const creation = await this.prisma.$transaction(async (tx) => {
        await tx.$queryRaw(
          Prisma.sql`SELECT "id" FROM "provider_wallets" WHERE "id" = ${wallet.id} FOR UPDATE`,
        );
        if (dto.idempotencyKey) {
          const existing = await tx.walletTopUpRequest.findUnique({
            where: { requestId },
          });
          if (existing) return { row: existing, created: false };
        }
        const currentWallet = await tx.providerWallet.findUniqueOrThrow({
          where: { id: wallet.id },
          select: { balanceAmount: true },
        });
        const active = await tx.walletTopUpRequest.aggregate({
          where: {
            walletId: wallet.id,
            provider: 'SEPAY',
            status: { in: ['CREATED', 'PENDING_PAYMENT'] },
            expiresAt: { gt: new Date() },
          },
          _count: { _all: true },
          _sum: { amount: true },
        });
        if (active._count._all >= MAX_ACTIVE_TOP_UPS) {
          throw new ConflictException(
            'Bạn có quá nhiều yêu cầu nạp tiền đang chờ. Vui lòng xử lý hoặc hủy yêu cầu cũ.',
          );
        }
        if (
          currentWallet.balanceAmount + (active._sum.amount ?? 0) + dto.amount >
          MAX_WALLET_BALANCE_AMOUNT
        ) {
          throw new ConflictException('Số tiền nạp sẽ vượt giới hạn số dư ví.');
        }
        const row = await tx.walletTopUpRequest.create({
          data: {
            id,
            walletId: wallet.id,
            amount: dto.amount,
            provider: 'SEPAY',
            status: WalletTopUpStatus.PENDING_PAYMENT,
            nextReconcileAt: new Date(Date.now() + 15_000),
            orderId,
            requestId,
            orderInfo,
            expiresAt,
            payUrl: this.sepay.checkoutPageUrl(id),
            checkoutData: checkout,
          },
        });
        await this.audit.record(
          {
            actorUserId: userId,
            action: 'SEPAY_TOP_UP_CREATED',
            resourceType: 'WalletTopUpRequest',
            resourceId: row.id,
            result: 'SUCCESS',
            metadata: { amount: row.amount, orderId: row.orderId },
          },
          request,
          tx,
        );
        return { row, created: true };
      });
      if (!creation.created) return replay(creation.row);
      topUp = creation.row;
    } catch (error) {
      if (
        dto.idempotencyKey &&
        error instanceof Prisma.PrismaClientKnownRequestError &&
        error.code === 'P2002'
      ) {
        const existing = await this.prisma.walletTopUpRequest.findUnique({
          where: { requestId },
        });
        if (existing) return replay(existing);
      }
      throw error;
    }
    const resolvedBankTransfer = await this.sepay.resolveBankTransferInfo(
      checkout,
      {
        amount: dto.amount,
        transferContent: orderId,
      },
    );
    if (resolvedBankTransfer) {
      await this.prisma.walletTopUpRequest.updateMany({
        where: { id, status: WalletTopUpStatus.PENDING_PAYMENT },
        data: {
          checkoutData: { ...checkout, bankTransfer: resolvedBankTransfer },
        },
      });
    }
    topUp = await this.prisma.walletTopUpRequest.findUniqueOrThrow({
      where: { id },
    });
    return {
      success: true,
      message: 'Đã tạo yêu cầu nạp tiền SePay.',
      data: this.presentTopUp(topUp),
    };
  }

  async getTopUp(userId: string, id: string) {
    const wallet = await this.findWallet(userId);
    const topUp = await this.prisma.walletTopUpRequest.findFirst({
      where: { id, walletId: wallet.id },
    });
    if (!topUp) throw new NotFoundException('Không tìm thấy yêu cầu nạp tiền.');
    return { success: true, data: this.presentTopUp(topUp) };
  }

  async cancelTopUp(userId: string, id: string, request: RequestMetadata) {
    const wallet = await this.findWallet(userId);
    const topUp = await this.prisma.walletTopUpRequest.findFirst({
      where: { id, walletId: wallet.id },
    });
    if (!topUp) throw new NotFoundException('Không tìm thấy yêu cầu nạp tiền.');
    if (topUp.status !== WalletTopUpStatus.PENDING_PAYMENT) {
      return {
        success: true,
        message: 'Giao dịch đã kết thúc.',
        data: this.presentTopUp(topUp),
      };
    }

    const changed = await this.prisma.walletTopUpRequest.updateMany({
      where: { id: topUp.id, status: WalletTopUpStatus.PENDING_PAYMENT },
      data: {
        // Close the checkout, but still accept a verified late bank transfer.
        status: WalletTopUpStatus.EXPIRED,
        resultMessage: 'Giao dịch đã được hủy bởi người dùng.',
      },
    });
    if (
      changed.count &&
      topUp.provider === 'SEPAY' &&
      this.sepay.isCheckoutForCurrentEnvironment(topUp.checkoutData)
    ) {
      await this.sepay.cancelOrder(topUp.orderId);
    }
    const cancelled = await this.prisma.walletTopUpRequest.findUniqueOrThrow({
      where: { id: topUp.id },
    });

    if (changed.count)
      await this.audit.record(
        {
          actorUserId: userId,
          action: 'WALLET_TOP_UP_CANCELLED',
          resourceType: 'WalletTopUpRequest',
          resourceId: cancelled.id,
          result: 'SUCCESS',
          metadata: { amount: cancelled.amount, orderId: cancelled.orderId },
        },
        request,
      );

    return {
      success: true,
      message:
        cancelled.status === WalletTopUpStatus.SUCCEEDED
          ? 'Giao dịch đã thanh toán thành công.'
          : 'Đã đóng yêu cầu nạp tiền.',
      data: this.presentTopUp(cancelled),
    };
  }

  async processSePayIpn(
    secretKey: string | undefined,
    payload: SePayIpnDto,
  ): Promise<void> {
    this.sepay.assertValidIpnSecret(secretKey);
    const existing = await this.prisma.walletTopUpRequest.findUnique({
      where: { orderId: payload.order.order_invoice_number },
    });
    if (!existing || existing.provider !== 'SEPAY') {
      await recordPaymentEvent(
        this.prisma,
        payload.order.order_invoice_number,
        payload.transaction.transaction_id,
        'UNKNOWN_INVOICE',
      );
      this.logger.warn(
        `Ignored unknown SePay invoice ${payload.order.order_invoice_number}`,
      );
      return;
    }
    if (!this.sepay.isCheckoutForCurrentEnvironment(existing.checkoutData)) {
      await recordPaymentEvent(
        this.prisma,
        existing.id,
        payload.transaction.transaction_id,
        'ENVIRONMENT_OR_MERCHANT_MISMATCH',
      );
      throw new BadRequestException(
        'Giao dịch SePay không thuộc môi trường thanh toán hiện tại.',
      );
    }
    const orderAmount = this.parseSePayAmount(payload.order.order_amount);
    const transactionAmount = this.parseSePayAmount(
      payload.transaction.transaction_amount,
    );
    if (
      orderAmount !== existing.amount ||
      transactionAmount !== existing.amount ||
      payload.order.order_currency !== 'VND' ||
      payload.transaction.transaction_currency !== 'VND'
    ) {
      await recordPaymentEvent(
        this.prisma,
        existing.id,
        payload.transaction.transaction_id,
        'AMOUNT_OR_CURRENCY_MISMATCH',
      );
      throw new BadRequestException(
        'Dữ liệu IPN SePay không khớp yêu cầu nạp tiền.',
      );
    }

    if (payload.notification_type === 'TRANSACTION_VOID') {
      await this.settlement.fail({
        topUpId: existing.id,
        externalTransactionId: payload.transaction.transaction_id,
        resultMessage: 'SePay transaction voided.',
      });
      return;
    }
    if (
      !['ORDER_PAID', 'PAYMENT_SUCCESS'].includes(payload.notification_type) ||
      payload.order.order_status !== 'CAPTURED' ||
      payload.transaction.transaction_status !== 'APPROVED' ||
      !['PAYMENT', 'CAPTURE'].includes(payload.transaction.transaction_type) ||
      (payload.transaction.payment_method != null &&
        !['BANK_TRANSFER', 'NAPAS_BANK_TRANSFER'].includes(
          String(payload.transaction.payment_method),
        ))
    ) {
      await recordPaymentEvent(
        this.prisma,
        existing.id,
        payload.transaction.transaction_id,
        'UNEXPECTED_PAYMENT_STATUS_OR_METHOD',
      );
      throw new BadRequestException('Trạng thái IPN SePay không hợp lệ.');
    }
    const providerId = payload.transaction.id;
    const providerIdString =
      typeof providerId === 'string' || typeof providerId === 'number'
        ? String(providerId)
        : undefined;
    const canonical =
      providerIdString && /^\S{1,100}$/.test(providerIdString)
        ? providerIdString
        : payload.transaction.transaction_id;
    await this.settlement.succeed({
      topUpId: existing.id,
      externalTransactionId: canonical,
      ...(canonical !== payload.transaction.transaction_id
        ? { alternateTransactionId: payload.transaction.transaction_id }
        : {}),
      resultMessage: 'SePay payment captured.',
    });
  }

  async getSePayCheckoutPage(id: string): Promise<{
    html: string;
    contentSecurityPolicy: string;
  }> {
    const topUp = await this.prisma.walletTopUpRequest.findFirst({
      where: { id, provider: 'SEPAY' },
    });
    if (!topUp) throw new NotFoundException('Không tìm thấy yêu cầu nạp tiền.');
    if (
      topUp.status !== WalletTopUpStatus.PENDING_PAYMENT ||
      topUp.expiresAt.getTime() <= Date.now()
    ) {
      throw new GoneException('Yêu cầu nạp tiền không còn hiệu lực.');
    }
    const storedCheckout = topUp.checkoutData as null | {
      checkoutUrl: string;
      fields: SePayCheckoutFields;
    };
    if (
      !storedCheckout?.checkoutUrl ||
      !storedCheckout.fields ||
      typeof storedCheckout.fields.customer_id !== 'string' ||
      !storedCheckout.fields.customer_id
    ) {
      throw new BadGatewayException('Dữ liệu checkout SePay không hợp lệ.');
    }
    if (!this.sepay.isCheckoutForCurrentEnvironment(storedCheckout)) {
      throw new GoneException(
        'Yêu cầu nạp tiền không thuộc môi trường hiện tại.',
      );
    }
    // JSONB does not preserve object key order. Recreate the signed form from
    // the stored order instead of submitting the reordered signature fields.
    const checkout = this.sepay.createCheckout({
      invoiceNumber: topUp.orderId,
      amount: topUp.amount,
      description: topUp.orderInfo,
      customerId: storedCheckout.fields.customer_id,
      topUpId: topUp.id,
    });
    if (checkout.fields.merchant !== storedCheckout.fields.merchant) {
      throw new GoneException('Đơn vị nhận thanh toán đã thay đổi.');
    }
    const nonce = randomBytes(18).toString('base64');
    const fields = Object.entries(checkout.fields)
      .map(
        ([name, value]) =>
          `<input type="hidden" name="${this.escapeHtml(name)}" value="${this.escapeHtml(String(value))}">`,
      )
      .join('');
    const action = this.escapeHtml(checkout.checkoutUrl);
    return {
      contentSecurityPolicy: `default-src 'none'; form-action ${new URL(checkout.checkoutUrl).origin}; script-src 'nonce-${nonce}'; style-src 'unsafe-inline'; base-uri 'none'; frame-ancestors 'none'`,
      html: `<!doctype html><html lang="vi"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Chuyển đến SePay</title><style>body{font-family:system-ui,sans-serif;display:grid;place-items:center;min-height:100vh;margin:0;color:#134e4a}button{padding:12px 20px;border:0;background:#0f766e;color:#fff;border-radius:6px}</style></head><body><form id="sepay-checkout" method="post" action="${action}">${fields}<button type="submit">Tiếp tục thanh toán</button></form><script nonce="${nonce}">document.getElementById('sepay-checkout').submit();</script></body></html>`,
    };
  }

  getSePayReturnPage(
    result: 'success' | 'error' | 'cancel',
    topUpId?: string,
  ): {
    html: string;
    contentSecurityPolicy: string;
  } {
    const meta = {
      success: {
        title: 'Đang kiểm tra thanh toán',
        subtitle:
          'Vui lòng quay lại ứng dụng Lambe để kiểm tra kết quả chính thức.',
        accent: '#059669',
        bg: '#ECFDF5',
        border: '#A7F3D0',
        badge: 'CHỜ XÁC NHẬN',
        symbol: '&#10003;',
      },
      error: {
        title: 'Thanh toán không thành công',
        subtitle:
          'Giao dịch gặp sự cố trong quá trình xử lý. Vui lòng quay lại ứng dụng Lambe để thử lại.',
        accent: '#BA1A1A',
        bg: '#FEF2F2',
        border: '#FECACA',
        badge: 'THẤT BẠI',
        symbol: '&#10005;',
      },
      cancel: {
        title: 'Bạn đã hủy thanh toán',
        subtitle:
          'Yêu cầu nạp tiền chưa được hoàn tất. Bạn có thể đóng trang này và tạo giao dịch mới trong ứng dụng Lambe.',
        accent: '#D97706',
        bg: '#FFFBEB',
        border: '#FDE68A',
        badge: 'ĐÃ HỦY',
        symbol: '!',
      },
    }[result];

    const safeRef = topUpId
      ? `<div class="ref"><span>Mã tham chiếu</span><strong>${this.escapeHtml(topUpId)}</strong></div>`
      : '';

    return {
      contentSecurityPolicy:
        "default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; frame-ancestors 'none'",
      html: `<!doctype html><html lang="vi"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>${meta.title} - Lambe</title><style>*{box-sizing:border-box}body{font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,sans-serif;background:#F8F9FF;color:#0B1C30;margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;padding:24px}.card{width:100%;max-width:420px;background:#fff;border-radius:24px;padding:32px 24px;text-align:center;box-shadow:0 12px 32px rgba(11,28,48,.08);border:1px solid #E5EEFF}.icon{width:72px;height:72px;border-radius:50%;margin:0 auto 18px;display:flex;align-items:center;justify-content:center;font-size:32px;font-weight:700;color:${meta.accent};background:${meta.bg};border:2px solid ${meta.border}}.badge{display:inline-block;padding:4px 12px;border-radius:999px;font-size:11px;font-weight:700;letter-spacing:.6px;color:${meta.accent};background:${meta.bg};margin-bottom:12px}h1{font-size:20px;line-height:1.3;margin:0 0 10px;color:#0B1C30}p{font-size:14px;line-height:1.55;color:#475569;margin:0 0 20px}.ref{background:#F8FAFC;border:1px solid #E2E8F0;border-radius:14px;padding:12px 14px;margin-bottom:20px;display:flex;flex-direction:column;gap:4px}.ref span{font-size:11px;color:#64748B;text-transform:uppercase;letter-spacing:.5px}.ref strong{font-size:13px;color:#0B1C30;word-break:break-all}.hint{font-size:13px;font-weight:600;color:#005C55;background:#F0FDFA;border:1px solid #CCFBF1;border-radius:14px;padding:12px 16px}</style></head><body><main class="card"><div class="icon">${meta.symbol}</div><div class="badge">${meta.badge}</div><h1>${meta.title}</h1><p>${meta.subtitle}</p>${safeRef}<div class="hint">Đóng trình duyệt này để quay lại ứng dụng Lambe</div></main></body></html>`,
    };
  }

  private async findWallet(userId: string) {
    const provider = await this.prisma.providerProfile.findUnique({
      where: { userId },
      select: { wallet: true },
    });
    if (!provider?.wallet) {
      throw new NotFoundException('Không tìm thấy ví nhà cung cấp.');
    }
    return provider.wallet;
  }

  private parseSePayAmount(value: string): number {
    if (!/^\d+(?:\.0{1,2})?$/.test(value)) {
      throw new BadRequestException('Số tiền IPN SePay không hợp lệ.');
    }
    const amount = Number(value);
    if (!Number.isSafeInteger(amount) || amount <= 0) {
      throw new BadRequestException('Số tiền IPN SePay không hợp lệ.');
    }
    return amount;
  }

  private escapeHtml(value: string): string {
    return value.replace(
      /[&<>"']/g,
      (character) =>
        ({
          '&': '&amp;',
          '<': '&lt;',
          '>': '&gt;',
          '"': '&quot;',
          "'": '&#39;',
        })[character] ?? character,
    );
  }

  private presentTopUp(topUp: {
    id: string;
    amount: number;
    status: WalletTopUpStatus;
    provider: string;
    orderId: string;
    payUrl: string | null;
    checkoutData?: unknown;
    momoTransId: string | null;
    sepayTransId: string | null;
    resultCode: number | null;
    resultMessage: string | null;
    paidAt: Date | null;
    expiresAt: Date;
    createdAt: Date;
    updatedAt: Date;
  }) {
    const active =
      topUp.provider === 'SEPAY' &&
      topUp.status === WalletTopUpStatus.PENDING_PAYMENT &&
      topUp.expiresAt?.getTime() > Date.now() &&
      this.sepay.isCheckoutForCurrentEnvironment(topUp.checkoutData);
    const bankTransfer = active
      ? this.extractStoredBankTransfer(topUp.checkoutData)
      : null;

    return {
      id: topUp.id,
      amount: topUp.amount,
      status: topUp.status,
      provider: topUp.provider,
      orderId: topUp.orderId,
      payUrl: active ? topUp.payUrl : null,
      bankTransfer,
      momoTransId: topUp.momoTransId,
      sepayTransId: topUp.sepayTransId,
      resultCode: topUp.resultCode,
      resultMessage: topUp.resultMessage,
      paidAt: topUp.paidAt,
      expiresAt: topUp.expiresAt,
      createdAt: topUp.createdAt,
      updatedAt: topUp.updatedAt,
    };
  }

  private extractStoredBankTransfer(checkoutData: unknown) {
    if (
      typeof checkoutData !== 'object' ||
      checkoutData === null ||
      !('bankTransfer' in checkoutData)
    ) {
      return null;
    }
    const raw = (checkoutData as { bankTransfer?: unknown }).bankTransfer;
    if (
      typeof raw !== 'object' ||
      raw === null ||
      !('qrCodeUrl' in raw) ||
      typeof (raw as { qrCodeUrl?: unknown }).qrCodeUrl !== 'string'
    ) {
      return null;
    }
    const record = raw as Record<string, unknown>;
    const bankCode = typeof record.bankCode === 'string' ? record.bankCode : '';
    const existingLogo =
      typeof record.bankLogoUrl === 'string' ? record.bankLogoUrl : '';
    const bankLogoUrl =
      existingLogo ||
      (typeof this.sepay.resolveBankLogoUrl === 'function'
        ? this.sepay.resolveBankLogoUrl(bankCode)
        : '');
    return {
      ...record,
      bankLogoUrl,
    };
  }
}
