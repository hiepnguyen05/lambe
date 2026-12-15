import { Injectable } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../../../infrastructure/persistence/postgres/prisma.service';

@Injectable()
export class ProviderNotificationSignalsService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly config: ConfigService,
  ) {}
  async flush() {
    const rows = await this.prisma.providerWalletSignal.findMany({
      select: { walletId: true, wallet: { select: { providerId: true } } },
      orderBy: [{ updatedAt: 'asc' }, { walletId: 'asc' }],
      take: 50,
    });
    for (const row of rows)
      await this.prisma.$transaction(async (tx) => {
        // Same provider-first ordering as booking; never wait on or lock the wallet after claiming its signal.
        const provider = await tx.$queryRaw<
          {
            id: string;
            userId: string;
            status: string;
            setupCompletedAt: Date | null;
          }[]
        >(
          Prisma.sql`SELECT id,"userId",status,"setupCompletedAt" FROM provider_profiles WHERE id=${row.wallet.providerId} FOR SHARE SKIP LOCKED`,
        );
        if (!provider.length) return;
        const signal = await tx.$queryRaw<{ walletId: string }[]>(
          Prisma.sql`SELECT "walletId" FROM provider_wallet_signals WHERE "walletId"=${row.walletId} FOR UPDATE SKIP LOCKED`,
        );
        if (!signal.length) return;
        const wallet = await tx.providerWallet.findUniqueOrThrow({
          where: { id: row.walletId },
        });
        const low =
          provider[0].status === 'ACTIVE' &&
          !!provider[0].setupCompletedAt &&
          wallet.balanceAmount - wallet.heldAmount <
            this.config.get<number>(
              'provider.minReceivingBalanceAmount',
              50_000,
            );
        const open = await tx.providerOperationalNotification.findFirst({
          where: {
            providerId: provider[0].id,
            event: 'WALLET_LOW_BALANCE',
            resolvedAt: null,
          },
          select: { id: true },
        });
        if (low && !open)
          await tx.providerOperationalNotification.create({
            data: {
              providerId: provider[0].id,
              userId: provider[0].userId,
              event: 'WALLET_LOW_BALANCE',
            },
          });
        if (!low && open)
          await tx.providerOperationalNotification.update({
            where: { id: open.id },
            data: { resolvedAt: new Date(), publishedAt: null },
          });
        await tx.providerWalletSignal.delete({
          where: { walletId: row.walletId },
        });
      });
  }
}
