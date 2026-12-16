import { Injectable } from '@nestjs/common';
import { recordPaymentEvent } from './top-up-review';
import {
  Prisma,
  WalletTopUpStatus,
  WalletTransactionType,
} from '@prisma/client';
import { PrismaService } from '../../../infrastructure/persistence/postgres/prisma.service';

export const MAX_WALLET_BALANCE_AMOUNT = 2_000_000_000;
// FAILED is the existing terminal status; this code distinguishes a captured
// payment that requires operator review from an ordinary payment failure.
export const SEPAY_REVIEW_RESULT_CODE = -2;

@Injectable()
export class WalletTopUpSettlementService {
  constructor(private readonly prisma: PrismaService) {}

  async succeed(input: {
    topUpId: string;
    externalTransactionId: string;
    alternateTransactionId?: string;
    resultMessage: string;
  }): Promise<void> {
    await this.withDuplicateProtection(input, async (transaction) => {
      await transaction.$queryRaw(
        Prisma.sql`SELECT "id" FROM "wallet_top_up_requests" WHERE "id" = ${input.topUpId} FOR UPDATE`,
      );
      const topUp = await transaction.walletTopUpRequest.findUniqueOrThrow({
        where: { id: input.topUpId },
      });
      if (topUp.provider !== 'SEPAY') {
        throw new Error('Top-up provider does not match settlement provider.');
      }
      if (topUp.status === WalletTopUpStatus.SUCCEEDED) {
        if (
          topUp.sepayTransId !== input.externalTransactionId &&
          (!input.alternateTransactionId ||
            topUp.sepayTransId !== input.alternateTransactionId)
        ) {
          await recordPaymentEvent(
            transaction,
            topUp.id,
            input.externalTransactionId,
            'SECOND_PAYMENT',
            true,
            topUp.amount,
          );
        }
        return;
      }
      if (
        topUp.status !== WalletTopUpStatus.PENDING_PAYMENT &&
        topUp.status !== WalletTopUpStatus.CREATED &&
        topUp.status !== WalletTopUpStatus.EXPIRED
      ) {
        await recordPaymentEvent(
          transaction,
          topUp.id,
          input.externalTransactionId,
          'PAID_AFTER_FAILURE',
          true,
          topUp.amount,
        );
        await transaction.walletTopUpRequest.update({
          where: { id: topUp.id },
          data: {
            resultCode: SEPAY_REVIEW_RESULT_CODE,
            nextReconcileAt: null,
            resultMessage:
              'Đã nhận thông báo thanh toán. Vui lòng không chuyển lại tiền và liên hệ hỗ trợ để đối soát.',
          },
        });
        return;
      }
      const claimed = await transaction.walletTopUpRequest.findFirst({
        where: {
          id: { not: topUp.id },
          sepayTransId: {
            in: [
              input.externalTransactionId,
              ...(input.alternateTransactionId
                ? [input.alternateTransactionId]
                : []),
            ],
          },
        },
        select: { id: true },
      });
      if (claimed) {
        await recordPaymentEvent(
          transaction,
          topUp.id,
          input.externalTransactionId,
          'TRANSACTION_ALREADY_CLAIMED',
          true,
          topUp.amount,
        );
        await transaction.walletTopUpRequest.update({
          where: { id: topUp.id },
          data: {
            status: 'FAILED',
            resultCode: SEPAY_REVIEW_RESULT_CODE,
            nextReconcileAt: null,
            resultMessage:
              'Giao dịch cần đối soát. Vui lòng không chuyển lại tiền và liên hệ hỗ trợ.',
          },
        });
        return;
      }

      await transaction.$queryRaw(
        Prisma.sql`SELECT "id" FROM "provider_wallets" WHERE "id" = ${topUp.walletId} FOR UPDATE`,
      );
      const wallet = await transaction.providerWallet.findUniqueOrThrow({
        where: { id: topUp.walletId },
      });
      const balanceAfter = wallet.balanceAmount + topUp.amount;
      if (balanceAfter > MAX_WALLET_BALANCE_AMOUNT) {
        await recordPaymentEvent(
          transaction,
          topUp.id,
          input.externalTransactionId,
          'BALANCE_LIMIT',
          true,
          topUp.amount,
        );
        await transaction.walletTopUpRequest.update({
          where: { id: topUp.id },
          data: {
            status: 'FAILED',
            resultCode: SEPAY_REVIEW_RESULT_CODE,
            nextReconcileAt: null,
            sepayTransId: input.externalTransactionId,
            resultMessage:
              'Đã ghi nhận thanh toán, chờ đối soát do vượt giới hạn số dư. Vui lòng không chuyển lại tiền.',
          },
        });
        return;
      }
      await transaction.providerWallet.update({
        where: { id: wallet.id },
        data: { balanceAmount: balanceAfter },
      });
      await transaction.walletTransaction.create({
        data: {
          walletId: wallet.id,
          type: WalletTransactionType.TOP_UP,
          amount: topUp.amount,
          balanceBeforeAmount: wallet.balanceAmount,
          balanceAfterAmount: balanceAfter,
          heldBeforeAmount: wallet.heldAmount,
          heldAfterAmount: wallet.heldAmount,
          idempotencyKey: `sepay-top-up:${topUp.id}`,
          reason: `SEPAY transaction ${input.externalTransactionId}`,
        },
      });
      await transaction.walletTopUpRequest.update({
        where: { id: topUp.id },
        data: {
          status: WalletTopUpStatus.SUCCEEDED,
          resultCode: 0,
          nextReconcileAt: null,
          reconcileFailures: 0,
          resultMessage: input.resultMessage,
          paidAt: new Date(),
          sepayTransId: input.externalTransactionId,
        },
      });
    });
  }

  async fail(input: {
    topUpId: string;
    externalTransactionId: string;
    resultMessage: string;
  }): Promise<void> {
    await this.withDuplicateProtection(input, async (tx) => {
      await tx.$queryRaw(
        Prisma.sql`SELECT id FROM wallet_top_up_requests WHERE id = ${input.topUpId} FOR UPDATE`,
      );
      const row = await tx.walletTopUpRequest.findUniqueOrThrow({
        where: { id: input.topUpId },
      });
      if (row.provider !== 'SEPAY')
        throw new Error('Unexpected top-up provider');
      if (row.status === 'SUCCEEDED' || row.status === 'FAILED') {
        if (
          row.status === 'FAILED' &&
          row.sepayTransId === input.externalTransactionId
        )
          return;
        await recordPaymentEvent(
          tx,
          row.id,
          input.externalTransactionId,
          'CONFLICTING_VOID',
          true,
          row.amount,
        );
        return;
      }
      await tx.walletTopUpRequest.update({
        where: { id: row.id },
        data: {
          status: 'FAILED',
          resultMessage: input.resultMessage,
          sepayTransId: input.externalTransactionId,
        },
      });
      await recordPaymentEvent(
        tx,
        row.id,
        input.externalTransactionId,
        'VOID',
        false,
        row.amount,
      );
    });
  }

  private async withDuplicateProtection(
    input: { topUpId: string; externalTransactionId: string },
    work: (tx: Prisma.TransactionClient) => Promise<void>,
  ): Promise<void> {
    try {
      await this.prisma.$transaction(work);
    } catch (error) {
      // A different invoice can race to claim the same provider transaction.
      // The database rolls back the entire credit before we record the conflict.
      if (
        !(error instanceof Prisma.PrismaClientKnownRequestError) ||
        error.code !== 'P2002' ||
        !String(error.meta?.target).includes('sepayTransId')
      ) {
        throw error;
      }
      await this.prisma.$transaction(async (tx) => {
        await recordPaymentEvent(
          tx,
          input.topUpId,
          input.externalTransactionId,
          'TRANSACTION_ALREADY_CLAIMED',
        );
        await tx.walletTopUpRequest.updateMany({
          where: {
            id: input.topUpId,
            status: { in: ['CREATED', 'PENDING_PAYMENT', 'EXPIRED'] },
          },
          data: {
            status: 'FAILED',
            resultCode: SEPAY_REVIEW_RESULT_CODE,
            resultMessage:
              'Giao dịch cần đối soát. Vui lòng không chuyển lại tiền và liên hệ hỗ trợ.',
            nextReconcileAt: null,
          },
        });
      });
    }
  }
}
