import {
  BadRequestException,
  ConflictException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { Prisma, type WalletTopUpIncident } from '@prisma/client';
import { createHash } from 'node:crypto';
import type { RequestMetadata } from '../../../common/http/types/request-metadata.type';
import { AuditService } from '../../../infrastructure/audit/audit.service';
import { PrismaService } from '../../../infrastructure/persistence/postgres/prisma.service';
import type {
  ReportWalletIncidentDto,
  ResolveWalletIncidentDto,
  WalletIncidentQueryDto,
} from '../dto/wallet-incident.dto';
import { SePayReconciliationService } from './sepay-reconciliation.service';
import { sepayTopUpLedgerKey } from './wallet-top-up-settlement.service';

const OPEN = ['OPEN', 'IN_REVIEW'];

@Injectable()
export class WalletIncidentService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly audit: AuditService,
    private readonly reconciliation: SePayReconciliationService,
  ) {}

  private async walletId(userId: string) {
    const wallet = await this.prisma.providerWallet.findFirst({
      where: { provider: { userId } },
      select: { id: true },
    });
    if (!wallet) throw new NotFoundException('Không tìm thấy ví.');
    return wallet.id;
  }

  private publicCase(row: WalletTopUpIncident) {
    return {
      id: row.id,
      topUpId: row.topUpId,
      invoiceNumber: row.invoiceNumber,
      reasonCode: row.reasonCode,
      status: row.status,
      reportedAmount: row.reportedAmount,
      resolutionCode: row.resolutionCode,
      resolvedAt: row.resolvedAt,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
    };
  }

  async report(userId: string, topUpId: string, dto: ReportWalletIncidentDto) {
    const walletId = await this.walletId(userId);
    return this.prisma.$transaction(async (tx) => {
      await tx.$queryRaw(
        Prisma.sql`SELECT id FROM wallet_top_up_requests WHERE id = ${topUpId} AND "walletId" = ${walletId} FOR UPDATE`,
      );
      const topUp = await tx.walletTopUpRequest.findFirst({
        where: { id: topUpId, walletId, provider: 'SEPAY' },
      });
      if (!topUp)
        throw new NotFoundException('Không tìm thấy yêu cầu nạp tiền.');
      const previous = await tx.walletTopUpIncident.findFirst({
        where: {
          walletId,
          topUpId,
          reasonCode: 'USER_REPORTED_MISSING_CREDIT',
        },
      });
      if (previous) return { success: true, data: this.publicCase(previous) };
      if (topUp.status === 'SUCCEEDED')
        throw new BadRequestException(
          'This top-up has already been credited. Contact support for a separate payment.',
        );
      const reasonCode = 'USER_REPORTED_MISSING_CREDIT';
      const dedupeKey = createHash('sha256')
        .update(JSON.stringify([walletId, topUpId, reasonCode]))
        .digest('hex');
      const row = await tx.walletTopUpIncident.upsert({
        where: { dedupeKey },
        create: {
          dedupeKey,
          topUpId,
          walletId,
          invoiceNumber: topUp.orderId,
          reasonCode,
          externalTransactionId: dto.reference?.trim() || undefined,
          reportedAmount: dto.reportedAmount ?? topUp.amount,
          reportedAt: dto.reportedAt ? new Date(dto.reportedAt) : undefined,
          userNote: dto.note?.trim(),
        },
        update: { dedupeKey },
      });
      return { success: true, data: this.publicCase(row) };
    });
  }

  async mine(userId: string, query: WalletIncidentQueryDto, id?: string) {
    const walletId = await this.walletId(userId);
    if (id) {
      const row = await this.prisma.walletTopUpIncident.findFirst({
        where: { id, walletId },
      });
      if (!row) throw new NotFoundException('Không tìm thấy hồ sơ.');
      return { success: true, data: this.publicCase(row) };
    }
    const page = query.page ?? 1,
      limit = query.limit ?? 20;
    const where = { walletId, status: query.status };
    const [rows, total] = await Promise.all([
      this.prisma.walletTopUpIncident.findMany({
        where,
        orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
        skip: (page - 1) * limit,
        take: limit,
      }),
      this.prisma.walletTopUpIncident.count({ where }),
    ]);
    return {
      success: true,
      data: rows.map((r) => this.publicCase(r)),
      meta: {
        page,
        limit,
        total,
        totalPages: Math.max(1, Math.ceil(total / limit)),
      },
    };
  }

  async list(query: WalletIncidentQueryDto) {
    const page = query.page ?? 1,
      limit = query.limit ?? 20;
    const search = query.search?.trim();
    const where: Prisma.WalletTopUpIncidentWhereInput = {
      status: query.status,
      reasonCode: query.reasonCode,
      ...(search
        ? {
            OR: [
              { invoiceNumber: { contains: search, mode: 'insensitive' } },
              {
                externalTransactionId: {
                  contains: search,
                  mode: 'insensitive',
                },
              },
              {
                wallet: {
                  provider: {
                    OR: [
                      {
                        displayName: { contains: search, mode: 'insensitive' },
                      },
                      { user: { phone: { contains: search } } },
                    ],
                  },
                },
              },
            ],
          }
        : {}),
    };
    const [data, total] = await Promise.all([
      this.prisma.walletTopUpIncident.findMany({
        where,
        orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
        skip: (page - 1) * limit,
        take: limit,
        include: {
          topUp: {
            select: {
              id: true,
              status: true,
              amount: true,
              lastReconcileOutcome: true,
            },
          },
          wallet: { select: { provider: { select: { displayName: true } } } },
        },
      }),
      this.prisma.walletTopUpIncident.count({ where }),
    ]);
    return {
      success: true,
      data,
      meta: {
        page,
        limit,
        total,
        totalPages: Math.max(1, Math.ceil(total / limit)),
      },
    };
  }

  async detail(id: string) {
    const row = await this.prisma.walletTopUpIncident.findUnique({
      where: { id },
      include: {
        topUp: {
          select: {
            id: true,
            status: true,
            amount: true,
            lastReconcileOutcome: true,
            lastReconciledAt: true,
          },
        },
      },
    });
    if (!row) throw new NotFoundException('Không tìm thấy hồ sơ.');
    const [events, ledgerEntry] = await Promise.all([
      this.prisma.auditLog.findMany({
        where: {
          OR: [
            { resourceType: 'WalletTopUpIncident', resourceId: id },
            ...(row.topUpId
              ? [{ resourceType: 'SePayPayment', resourceId: row.topUpId }]
              : [
                  {
                    resourceType: 'SePayPayment',
                    resourceId: row.invoiceNumber ?? id,
                  },
                ]),
          ],
        },
        orderBy: { createdAt: 'desc' },
        take: 30,
        select: { action: true, result: true, createdAt: true, metadata: true },
      }),
      row.topUpId && row.walletId
        ? this.prisma.walletTransaction.findFirst({
            where: {
              walletId: row.walletId,
              type: 'TOP_UP',
              idempotencyKey: sepayTopUpLedgerKey(row.topUpId),
            },
            select: { id: true, amount: true, createdAt: true },
          })
        : null,
    ]);
    return { success: true, data: { ...row, events, ledgerEntry } };
  }

  async claim(id: string, actorId: string, request: RequestMetadata) {
    await this.prisma.$transaction(async (tx) => {
      const changed = await tx.walletTopUpIncident.updateMany({
        where: { id, status: 'OPEN' },
        data: { status: 'IN_REVIEW', claimedBy: actorId },
      });
      if (!changed.count) {
        const row = await tx.walletTopUpIncident.findUnique({ where: { id } });
        if (row?.status === 'IN_REVIEW' && row.claimedBy === actorId) return;
        throw new ConflictException(
          'Hồ sơ đã được tiếp nhận hoặc đã kết thúc.',
        );
      }
      await this.audit.record(
        {
          actorInternalAccountId: actorId,
          action: 'WALLET_INCIDENT_CLAIMED',
          resourceType: 'WalletTopUpIncident',
          resourceId: id,
          result: 'SUCCESS',
        },
        request,
        tx,
      );
    });
    return this.detail(id);
  }

  async reconcile(id: string, actorId: string, request: RequestMetadata) {
    const row = await this.prisma.walletTopUpIncident.findUnique({
      where: { id },
      include: { topUp: true },
    });
    if (!row) throw new NotFoundException('Không tìm thấy hồ sơ.');
    if (!OPEN.includes(row.status) || !row.topUp)
      throw new BadRequestException(
        'Hồ sơ đã kết thúc hoặc chưa có mã nạp xác thực.',
      );
    const outcome =
      row.reasonCode === 'BALANCE_LIMIT'
        ? await this.reconciliation.reconcileBalanceLimit(row.topUp, row.id)
        : (await this.reconciliation.requestCheck(row.topUp.id, true))
            .reconcileStatus;
    await this.audit.record(
      {
        actorInternalAccountId: actorId,
        action: 'WALLET_INCIDENT_RECONCILE',
        resourceType: 'WalletTopUpIncident',
        resourceId: id,
        result: 'SUCCESS',
        metadata: { outcome },
      },
      request,
    );
    return {
      ...(await this.detail(id)),
      message: 'Đã xử lý yêu cầu kiểm tra. Xem trạng thái mới nhất.',
      reconcileStatus: outcome,
    };
  }

  async resolve(
    id: string,
    dto: ResolveWalletIncidentDto,
    actorId: string,
    request: RequestMetadata,
  ) {
    const reason = dto.reason.trim();
    if (reason.length < 10)
      throw new BadRequestException('Lý do phải có ít nhất 10 ký tự.');
    await this.prisma.$transaction(async (tx) => {
      const existing = await tx.walletTopUpIncident.findUnique({
        where: { id },
        select: { topUpId: true },
      });
      if (existing?.topUpId)
        await tx.$queryRaw(
          Prisma.sql`SELECT id FROM wallet_top_up_requests WHERE id = ${existing.topUpId} FOR UPDATE`,
        );
      const row = await tx.walletTopUpIncident.findUnique({
        where: { id },
        include: { topUp: true },
      });
      if (!row) throw new NotFoundException('Không tìm thấy hồ sơ.');
      if (!OPEN.includes(row.status)) {
        if (
          row.resolutionCode === dto.resolutionCode &&
          row.resolutionNote === reason
        )
          return;
        throw new ConflictException('Hồ sơ đã được xử lý.');
      }
      if (dto.resolutionCode === 'CREDITED') {
        if (
          !row.topUp ||
          row.topUp.status !== 'SUCCEEDED' ||
          !['BALANCE_LIMIT', 'USER_REPORTED_MISSING_CREDIT'].includes(
            row.reasonCode,
          )
        )
          throw new BadRequestException(
            'Chưa thể xác nhận khoản tiền này đã được ghi sổ.',
          );
        const entry = await tx.walletTransaction.findFirst({
          where: {
            walletId: row.topUp.walletId,
            type: 'TOP_UP',
            idempotencyKey: sepayTopUpLedgerKey(row.topUp.id),
            amount: row.topUp.amount,
          },
        });
        if (!entry)
          throw new BadRequestException('Không tìm thấy bút toán đã xác minh.');
      }
      // Recording a refund while this invoice can still auto-settle risks
      // both a refund and a credit. Require a separately reviewed case.
      if (
        dto.resolutionCode === 'REFUND_CONFIRMED' &&
        row.topUp &&
        !(row.topUp.status === 'FAILED' && row.topUp.resultCode === -2) &&
        !(
          row.topUp.status === 'SUCCEEDED' &&
          row.reasonCode === 'SECOND_PAYMENT'
        )
      ) {
        throw new BadRequestException(
          'This payment is not eligible for recording an external refund.',
        );
      }
      if (
        row.topUp?.reconcileLeaseUntil &&
        row.topUp.reconcileLeaseUntil > new Date()
      )
        throw new ConflictException(
          'Giao dịch đang đối soát, vui lòng thử lại sau.',
        );
      const changed = await tx.walletTopUpIncident.updateMany({
        where: {
          id,
          status: { in: OPEN },
          updatedAt: new Date(dto.expectedUpdatedAt),
        },
        data: {
          status: dto.resolutionCode === 'UNVERIFIED' ? 'REJECTED' : 'RESOLVED',
          reviewedBy: actorId,
          resolutionCode: dto.resolutionCode,
          resolutionNote: reason,
          resolvedAt: new Date(),
        },
      });
      if (!changed.count)
        throw new ConflictException('Hồ sơ đã thay đổi, vui lòng tải lại.');
      await this.audit.record(
        {
          actorInternalAccountId: actorId,
          action: 'WALLET_INCIDENT_RESOLVED',
          resourceType: 'WalletTopUpIncident',
          resourceId: id,
          result: 'SUCCESS',
          metadata: { resolutionCode: dto.resolutionCode, reason },
        },
        request,
        tx,
      );
    });
    return this.detail(id);
  }
}
