import { Injectable, Logger } from '@nestjs/common';
import {
  Prisma,
  WalletTopUpStatus,
  WalletTransactionType,
} from '@prisma/client';
import { PrismaService } from '../../../infrastructure/persistence/postgres/prisma.service';

export const MAX_WALLET_BALANCE_AMOUNT = 2_000_000_000;

@Injectable()
export class WalletTopUpSettlementService {
  private readonly logger = new Logger(WalletTopUpSettlementService.name);

  constructor(private readonly prisma: PrismaService) {}

  async succeed(input: {
    topUpId: string;
    externalTransactionId: string;
    resultMessage: string;
  }): Promise<void> {
    await this.prisma.$transaction(async (transaction) => {
      await transaction.$queryRaw(
        Prisma.sql`SELECT "id" FROM "wallet_top_up_requests" WHERE "id" = ${input.topUpId} FOR UPDATE`,
      );
      const topUp = await transaction.walletTopUpRequest.findUniqueOrThrow({
        where: { id: input.topUpId },
      });
      if (topUp.status === WalletTopUpStatus.SUCCEEDED) return;
      if (topUp.provider !== 'SEPAY') {
        throw new Error('Top-up provider does not match settlement provider.');
      }
      if (
        topUp.status !== WalletTopUpStatus.PENDING_PAYMENT &&
        topUp.status !== WalletTopUpStatus.CREATED
      ) {
        this.logger.warn({
          event: 'wallet.top_up.late_success_ignored',
          topUpId: topUp.id,
          provider: topUp.provider,
          currentStatus: topUp.status,
          externalTransactionId: input.externalTransactionId,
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
        throw new Error('Wallet balance exceeds maximum allowed limit.');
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
          resultMessage: input.resultMessage,
          paidAt: new Date(),
          sepayTransId: input.externalTransactionId,
        },
      });
    });
  }

  async fail(input: {
    topUpId: string;
    externalTransactionId?: string;
    resultMessage: string;
  }): Promise<void> {
    await this.prisma.walletTopUpRequest.updateMany({
      where: {
        id: input.topUpId,
        provider: 'SEPAY',
        status: { not: WalletTopUpStatus.SUCCEEDED },
      },
      data: {
        status: WalletTopUpStatus.FAILED,
        resultMessage: input.resultMessage,
        sepayTransId: input.externalTransactionId,
      },
    });
  }
}
