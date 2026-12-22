import {
  BadRequestException,
  ConflictException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import {
  Prisma,
  WalletTopUpStatus,
  WalletTransactionType,
} from '@prisma/client';
import { randomUUID } from 'node:crypto';
import type { RequestMetadata } from '../../../common/http/types/request-metadata.type';
import { AuditService } from '../../../infrastructure/audit/audit.service';
import { SePayPaymentGateway } from '../../../infrastructure/payment/sepay-payment.gateway';
import { PrismaService } from '../../../infrastructure/persistence/postgres/prisma.service';
import type {
  AdminProviderWalletQueryDto,
  AdminTopUpQueryDto,
  AdminWalletAdjustmentDto,
  AdminWalletTransactionQueryDto,
} from '../dto/admin-wallet.dto';
import { SePayReconciliationService } from './sepay-reconciliation.service';
import {
  MAX_WALLET_BALANCE_AMOUNT,
  SEPAY_REVIEW_RESULT_CODE,
  sepayTopUpLedgerKey,
} from './wallet-top-up-settlement.service';

const LOW_BALANCE_THRESHOLD_VND = 100_000;

const topUpSelect = {
  id: true,
  walletId: true,
  amount: true,
  status: true,
  provider: true,
  orderId: true,
  orderInfo: true,
  momoTransId: true,
  sepayTransId: true,
  resultCode: true,
  resultMessage: true,
  paidAt: true,
  expiresAt: true,
  reconcileFailures: true,
  _count: {
    select: {
      incidents: { where: { status: { in: ['OPEN', 'IN_REVIEW'] } } },
    },
  },
  createdAt: true,
  updatedAt: true,
  wallet: {
    select: {
      id: true,
      balanceAmount: true,
      heldAmount: true,
      provider: {
        select: {
          id: true,
          displayName: true,
          status: true,
          user: { select: { phone: true } },
        },
      },
    },
  },
} satisfies Prisma.WalletTopUpRequestSelect;

function presentTopUp(
  row: Prisma.WalletTopUpRequestGetPayload<{ select: typeof topUpSelect }>,
) {
  return {
    id: row.id,
    walletId: row.walletId,
    amount: row.amount,
    status: row.status,
    gateway: row.provider,
    orderId: row.orderId,
    orderInfo: row.orderInfo,
    externalTransactionId: row.sepayTransId ?? row.momoTransId ?? null,
    sepayTransId: row.sepayTransId,
    momoTransId: row.momoTransId,
    resultCode: row.resultCode,
    resultMessage: row.resultMessage,
    needsReview:
      row.resultCode === SEPAY_REVIEW_RESULT_CODE ||
      (row._count?.incidents ?? 0) > 0,
    reconcileFailures: row.reconcileFailures,
    paidAt: row.paidAt,
    expiresAt: row.expiresAt,
    createdAt: row.createdAt,
    updatedAt: row.updatedAt,
    provider: {
      id: row.wallet.provider.id,
      displayName: row.wallet.provider.displayName,
      status: row.wallet.provider.status,
      phone: row.wallet.provider.user.phone,
    },
    wallet: {
      id: row.wallet.id,
      balanceAmount: row.wallet.balanceAmount,
      heldAmount: row.wallet.heldAmount,
      availableAmount: row.wallet.balanceAmount - row.wallet.heldAmount,
    },
  };
}

function walletPageMeta(page: number, limit: number, total: number) {
  return {
    page,
    limit,
    total,
    totalPages: Math.max(1, Math.ceil(total / limit)),
  };
}

function buildDateRangeFilter(
  from?: string,
  to?: string,
): Prisma.DateTimeFilter | undefined {
  const filter: Prisma.DateTimeFilter = {};
  if (from) {
    const start = new Date(from);
    if (!Number.isNaN(start.getTime())) {
      filter.gte = start;
    }
  }
  if (to) {
    const end = new Date(to);
    if (!Number.isNaN(end.getTime())) {
      // If caller passed a date-only string (YYYY-MM-DD), include the full day.
      if (/^\d{4}-\d{2}-\d{2}$/.test(to.trim())) {
        end.setHours(23, 59, 59, 999);
      }
      filter.lte = end;
    }
  }
  return Object.keys(filter).length > 0 ? filter : undefined;
}

@Injectable()
export class AdminWalletService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly sepay: SePayPaymentGateway,
    private readonly reconciliation: SePayReconciliationService,
    private readonly audit: AuditService,
  ) {}

  async getSummary() {
    const thirtyDaysAgo = new Date(Date.now() - 30 * 24 * 60 * 60 * 1000);

    const [
      succeededAll,
      succeeded30d,
      pendingStats,
      reviewRequiredCount,
      openIncidentCount,
      walletTotals,
      commissionStats,
      lowBalanceWalletsCount,
    ] = await Promise.all([
      this.prisma.walletTopUpRequest.aggregate({
        where: { status: WalletTopUpStatus.SUCCEEDED },
        _sum: { amount: true },
        _count: { id: true },
      }),
      this.prisma.walletTopUpRequest.aggregate({
        where: {
          status: WalletTopUpStatus.SUCCEEDED,
          paidAt: { gte: thirtyDaysAgo },
        },
        _sum: { amount: true },
        _count: { id: true },
      }),
      this.prisma.walletTopUpRequest.aggregate({
        where: {
          status: {
            in: [WalletTopUpStatus.CREATED, WalletTopUpStatus.PENDING_PAYMENT],
          },
        },
        _sum: { amount: true },
        _count: { id: true },
      }),
      this.prisma.walletTopUpRequest.count({
        where: {
          OR: [
            { resultCode: SEPAY_REVIEW_RESULT_CODE },
            { incidents: { some: { status: { in: ['OPEN', 'IN_REVIEW'] } } } },
          ],
        },
      }),
      this.prisma.walletTopUpIncident.count({
        where: { status: { in: ['OPEN', 'IN_REVIEW'] } },
      }),
      this.prisma.providerWallet.aggregate({
        _sum: { balanceAmount: true, heldAmount: true },
        _count: { id: true },
      }),
      this.prisma.walletTransaction.aggregate({
        where: { type: WalletTransactionType.COMMISSION },
        _sum: { amount: true },
        _count: { id: true },
      }),
      this.prisma.$queryRaw<Array<{ count: bigint }>>(Prisma.sql`
        SELECT COUNT(*)::bigint AS count
        FROM "provider_wallets"
        WHERE ("balanceAmount" - "heldAmount") <= ${LOW_BALANCE_THRESHOLD_VND}
      `),
    ]);

    const totalWalletBalance = walletTotals._sum.balanceAmount ?? 0;
    const totalWalletHeld = walletTotals._sum.heldAmount ?? 0;
    const totalCommissionRaw = commissionStats._sum.amount ?? 0;

    return {
      success: true,
      data: {
        sepayEnabled: this.sepay.isEnabled(),
        topUps: {
          succeededAmount: succeededAll._sum.amount ?? 0,
          succeededCount: succeededAll._count.id ?? 0,
          last30DaysAmount: succeeded30d._sum.amount ?? 0,
          last30DaysCount: succeeded30d._count.id ?? 0,
          pendingAmount: pendingStats._sum.amount ?? 0,
          pendingCount: pendingStats._count.id ?? 0,
          reviewRequiredCount,
          openIncidentCount,
        },
        wallets: {
          totalCount: walletTotals._count.id ?? 0,
          totalBalanceAmount: totalWalletBalance,
          totalHeldAmount: totalWalletHeld,
          totalAvailableAmount: totalWalletBalance - totalWalletHeld,
          lowBalanceCount: Number(lowBalanceWalletsCount[0]?.count ?? 0),
        },
        commission: {
          totalAmount: Math.abs(totalCommissionRaw),
          transactionCount: commissionStats._count.id ?? 0,
        },
      },
    };
  }

  async listTopUps(query: AdminTopUpQueryDto) {
    const page = query.page ?? 1;
    const limit = query.limit ?? 20;
    const where: Prisma.WalletTopUpRequestWhereInput = {};

    if (query.status) {
      where.status = query.status;
    }
    if (query.provider) {
      where.provider = query.provider;
    }
    if (query.needsReview) {
      where.AND = [
        {
          OR: [
            { resultCode: SEPAY_REVIEW_RESULT_CODE },
            { incidents: { some: { status: { in: ['OPEN', 'IN_REVIEW'] } } } },
          ],
        },
      ];
    }

    const createdAt = buildDateRangeFilter(query.from, query.to);
    if (createdAt) {
      where.createdAt = createdAt;
    }

    if (query.search?.trim()) {
      const search = query.search.trim();
      where.OR = [
        { orderId: { contains: search, mode: 'insensitive' } },
        { sepayTransId: { contains: search, mode: 'insensitive' } },
        { momoTransId: { contains: search, mode: 'insensitive' } },
        { orderInfo: { contains: search, mode: 'insensitive' } },
        {
          wallet: {
            provider: {
              displayName: { contains: search, mode: 'insensitive' },
            },
          },
        },
        {
          wallet: {
            provider: {
              user: { phone: { contains: search, mode: 'insensitive' } },
            },
          },
        },
      ];
    }

    const [rows, total] = await Promise.all([
      this.prisma.walletTopUpRequest.findMany({
        where,
        orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
        skip: (page - 1) * limit,
        take: limit,
        select: topUpSelect,
      }),
      this.prisma.walletTopUpRequest.count({ where }),
    ]);

    return {
      success: true,
      data: rows.map(presentTopUp),
      meta: walletPageMeta(page, limit, total),
    };
  }

  async getTopUpDetail(id: string) {
    const row = await this.prisma.walletTopUpRequest.findUnique({
      where: { id },
      select: {
        ...topUpSelect,
        requestId: true,
        nextReconcileAt: true,
        wallet: {
          select: { ...topUpSelect.wallet.select, currencyCode: true },
        },
      },
    });

    if (!row) {
      throw new NotFoundException('Không tìm thấy yêu cầu nạp tiền.');
    }

    const [ledgerEntry, paymentEvents] = await Promise.all([
      this.prisma.walletTransaction.findFirst({
        where: {
          walletId: row.walletId,
          type: WalletTransactionType.TOP_UP,
          OR: [
            { idempotencyKey: sepayTopUpLedgerKey(row.id) },
            { idempotencyKey: `topup:sepay:${row.id}` },
            { idempotencyKey: `topup:momo:${row.id}` },
            { idempotencyKey: `topup:${row.id}` },
          ],
        },
        select: {
          id: true,
          type: true,
          amount: true,
          balanceBeforeAmount: true,
          balanceAfterAmount: true,
          reason: true,
          createdAt: true,
        },
      }),
      this.prisma.auditLog.findMany({
        where: {
          resourceId: row.id,
          resourceType: { in: ['SePayPayment', 'WalletTopUpRequest'] },
        },
        orderBy: { createdAt: 'desc' },
        take: 20,
        select: {
          id: true,
          action: true,
          result: true,
          metadata: true,
          createdAt: true,
        },
      }),
    ]);

    const topUp = presentTopUp(row);
    return {
      success: true,
      data: {
        ...topUp,
        requestId: row.requestId,
        nextReconcileAt: row.nextReconcileAt,
        wallet: { ...topUp.wallet, currencyCode: row.wallet.currencyCode },
        ledgerEntry,
        ledgerIntegrityIssue:
          row.status === WalletTopUpStatus.SUCCEEDED &&
          (!ledgerEntry || ledgerEntry.amount !== row.amount),
        paymentEvents,
      },
    };
  }

  async reconcileTopUp(id: string, actorId: string, request: RequestMetadata) {
    if (!this.sepay.isEnabled()) {
      throw new BadRequestException(
        'Cổng thanh toán SePay hiện chưa được bật trên backend.',
      );
    }

    const row = await this.prisma.walletTopUpRequest.findUnique({
      where: { id },
      select: {
        id: true,
        provider: true,
        status: true,
        orderId: true,
        amount: true,
        checkoutData: true,
        expiresAt: true,
      },
    });

    if (!row) {
      throw new NotFoundException('Không tìm thấy yêu cầu nạp tiền.');
    }

    if (row.provider !== 'SEPAY') {
      throw new BadRequestException(
        'Chỉ hỗ trợ đối soát trực tiếp với giao dịch cổng SePay.',
      );
    }

    const outcome =
      row.status === WalletTopUpStatus.SUCCEEDED
        ? 'CREDITED'
        : (await this.reconciliation.requestCheck(row.id, true))
            .reconcileStatus;

    await this.audit.record(
      {
        actorInternalAccountId: actorId,
        action: 'ADMIN_RECONCILE_TOP_UP',
        resourceType: 'WalletTopUpRequest',
        resourceId: row.id,
        result: 'SUCCESS',
        metadata: { orderId: row.orderId, outcome },
      },
      request,
    );

    const detail = await this.getTopUpDetail(row.id);
    return {
      ...detail,
      message:
        detail.data.status === WalletTopUpStatus.SUCCEEDED
          ? 'Đã đối soát thành công và cộng số dư vào ví đối tác.'
          : 'Đã tiếp nhận yêu cầu đối soát. Vui lòng tải lại trạng thái sau khi hệ thống xác minh.',
      reconcileStatus: outcome,
    };
  }

  async listTransactions(query: AdminWalletTransactionQueryDto) {
    const page = query.page ?? 1;
    const limit = query.limit ?? 20;
    const where: Prisma.WalletTransactionWhereInput = {};

    if (query.type) {
      where.type = query.type;
    }
    if (query.walletId) {
      where.walletId = query.walletId;
    }

    const createdAt = buildDateRangeFilter(query.from, query.to);
    if (createdAt) {
      where.createdAt = createdAt;
    }

    if (query.search?.trim()) {
      const search = query.search.trim();
      where.OR = [
        { reason: { contains: search, mode: 'insensitive' } },
        { idempotencyKey: { contains: search, mode: 'insensitive' } },
        { orderId: { contains: search, mode: 'insensitive' } },
        {
          wallet: {
            provider: {
              displayName: { contains: search, mode: 'insensitive' },
            },
          },
        },
        {
          wallet: {
            provider: {
              user: { phone: { contains: search, mode: 'insensitive' } },
            },
          },
        },
      ];
    }

    const [rows, total] = await Promise.all([
      this.prisma.walletTransaction.findMany({
        where,
        orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
        skip: (page - 1) * limit,
        take: limit,
        select: {
          id: true,
          walletId: true,
          orderId: true,
          type: true,
          amount: true,
          balanceBeforeAmount: true,
          balanceAfterAmount: true,
          heldBeforeAmount: true,
          heldAfterAmount: true,
          reason: true,
          createdAt: true,
          wallet: {
            select: {
              id: true,
              provider: {
                select: {
                  id: true,
                  displayName: true,
                  user: { select: { phone: true } },
                },
              },
            },
          },
          order: {
            select: {
              id: true,
              serviceName: true,
              status: true,
            },
          },
        },
      }),
      this.prisma.walletTransaction.count({ where }),
    ]);

    return {
      success: true,
      data: rows.map((row) => ({
        id: row.id,
        walletId: row.walletId,
        orderId: row.orderId,
        type: row.type,
        amount: row.amount,
        balanceBeforeAmount: row.balanceBeforeAmount,
        balanceAfterAmount: row.balanceAfterAmount,
        heldBeforeAmount: row.heldBeforeAmount,
        heldAfterAmount: row.heldAfterAmount,
        reason: row.reason,
        createdAt: row.createdAt,
        provider: {
          id: row.wallet.provider.id,
          displayName: row.wallet.provider.displayName,
          phone: row.wallet.provider.user.phone,
        },
        order: row.order,
      })),
      meta: walletPageMeta(page, limit, total),
    };
  }

  async listWallets(query: AdminProviderWalletQueryDto) {
    const page = query.page ?? 1;
    const limit = query.limit ?? 20;
    const where: Prisma.ProviderWalletWhereInput = {};

    if (query.search?.trim()) {
      const search = query.search.trim();
      where.provider = {
        OR: [
          { displayName: { contains: search, mode: 'insensitive' } },
          { user: { phone: { contains: search, mode: 'insensitive' } } },
        ],
      };
    }

    if (query.lowBalanceOnly) {
      const lowIds = await this.prisma.$queryRaw<
        Array<{ id: string }>
      >(Prisma.sql`
        SELECT "id"
        FROM "provider_wallets"
        WHERE ("balanceAmount" - "heldAmount") <= ${LOW_BALANCE_THRESHOLD_VND}
      `);
      where.id = { in: lowIds.map((item) => item.id) };
    }

    const [rows, total] = await Promise.all([
      this.prisma.providerWallet.findMany({
        where,
        orderBy: [{ updatedAt: 'desc' }, { id: 'desc' }],
        skip: (page - 1) * limit,
        take: limit,
        select: {
          id: true,
          providerId: true,
          balanceAmount: true,
          heldAmount: true,
          currencyCode: true,
          updatedAt: true,
          provider: {
            select: {
              id: true,
              displayName: true,
              status: true,
              user: { select: { phone: true } },
            },
          },
          _count: {
            select: {
              topUps: true,
              transactions: true,
            },
          },
        },
      }),
      this.prisma.providerWallet.count({ where }),
    ]);

    return {
      success: true,
      data: rows.map((row) => {
        const availableAmount = row.balanceAmount - row.heldAmount;
        return {
          id: row.id,
          providerId: row.providerId,
          balanceAmount: row.balanceAmount,
          heldAmount: row.heldAmount,
          availableAmount,
          isLowBalance: availableAmount <= LOW_BALANCE_THRESHOLD_VND,
          currencyCode: row.currencyCode,
          updatedAt: row.updatedAt,
          topUpCount: row._count.topUps,
          transactionCount: row._count.transactions,
          provider: {
            id: row.provider.id,
            displayName: row.provider.displayName,
            status: row.provider.status,
            phone: row.provider.user.phone,
          },
        };
      }),
      meta: walletPageMeta(page, limit, total),
    };
  }

  async adjustWallet(
    walletId: string,
    dto: AdminWalletAdjustmentDto,
    actorId: string,
    request: RequestMetadata,
  ) {
    if (dto.amount === 0) {
      throw new BadRequestException('Số tiền điều chỉnh phải khác 0.');
    }

    const trimmedReason = dto.reason.trim();
    if (trimmedReason.length < 10) {
      throw new BadRequestException(
        'Lý do điều chỉnh phải có ít nhất 10 ký tự.',
      );
    }

    const idempotencyKey = `admin-adjust:${dto.idempotencyKey ?? randomUUID()}`;

    const result = await this.prisma.$transaction(async (tx) => {
      const existing = await tx.walletTransaction.findUnique({
        where: { idempotencyKey },
        select: {
          id: true,
          walletId: true,
          amount: true,
          balanceBeforeAmount: true,
          balanceAfterAmount: true,
          heldBeforeAmount: true,
          heldAfterAmount: true,
          reason: true,
          createdAt: true,
        },
      });
      if (existing) {
        if (
          existing.walletId !== walletId ||
          existing.amount !== dto.amount ||
          existing.reason !== trimmedReason
        ) {
          throw new ConflictException(
            'Mã chống trùng đã được sử dụng cho một yêu cầu điều chỉnh khác.',
          );
        }
        return { transaction: existing, duplicate: true };
      }

      const locked = await tx.$queryRaw<Array<{ id: string }>>(Prisma.sql`
        SELECT "id" FROM "provider_wallets" WHERE "id" = ${walletId} FOR UPDATE
      `);
      if (locked.length === 0) {
        throw new NotFoundException('Không tìm thấy ví đối tác.');
      }

      const wallet = await tx.providerWallet.findUniqueOrThrow({
        where: { id: walletId },
      });

      const balanceBefore = wallet.balanceAmount;
      const balanceAfter = balanceBefore + dto.amount;

      if (balanceAfter < wallet.heldAmount) {
        throw new ConflictException(
          'Số dư sau điều chỉnh không được nhỏ hơn số tiền đang tạm giữ của các đơn hàng.',
        );
      }

      if (balanceAfter > MAX_WALLET_BALANCE_AMOUNT) {
        throw new BadRequestException(
          'Số dư sau điều chỉnh vượt quá giới hạn tối đa cho phép của ví.',
        );
      }

      await tx.providerWallet.update({
        where: { id: wallet.id },
        data: { balanceAmount: balanceAfter },
      });

      await tx.providerWalletSignal.upsert({
        where: { walletId: wallet.id },
        create: { walletId: wallet.id, updatedAt: new Date() },
        update: { updatedAt: new Date() },
      });

      const createdTx = await tx.walletTransaction.create({
        data: {
          walletId: wallet.id,
          type: WalletTransactionType.ADJUSTMENT,
          amount: dto.amount,
          balanceBeforeAmount: balanceBefore,
          balanceAfterAmount: balanceAfter,
          heldBeforeAmount: wallet.heldAmount,
          heldAfterAmount: wallet.heldAmount,
          idempotencyKey,
          reason: trimmedReason,
        },
        select: {
          id: true,
          walletId: true,
          amount: true,
          balanceBeforeAmount: true,
          balanceAfterAmount: true,
          heldBeforeAmount: true,
          heldAfterAmount: true,
          reason: true,
          createdAt: true,
        },
      });

      await this.audit.record(
        {
          actorInternalAccountId: actorId,
          action: 'ADMIN_WALLET_ADJUSTMENT',
          resourceType: 'ProviderWallet',
          resourceId: wallet.id,
          result: 'SUCCESS',
          metadata: {
            walletId: wallet.id,
            providerId: wallet.providerId,
            transactionId: createdTx.id,
            amount: dto.amount,
            balanceBeforeAmount: balanceBefore,
            balanceAfterAmount: balanceAfter,
            reason: trimmedReason,
          },
        },
        request,
        tx,
      );

      return { transaction: createdTx, duplicate: false };
    });

    return {
      success: true,
      message: result.duplicate
        ? 'Yêu cầu điều chỉnh này đã được ghi nhận trước đó.'
        : 'Đã điều chỉnh số dư ví đối tác thành công.',
      data: result.transaction,
    };
  }
}
