import type { PrismaService } from '../../../infrastructure/persistence/postgres/prisma.service';

export async function canReceiveProviderNotification(
  prisma: PrismaService,
  id: string,
  userId: string,
  minimum: number,
) {
  const notice = await prisma.providerOperationalNotification.findUnique({
    where: { id },
    include: {
      provider: {
        include: { wallet: true, user: { select: { status: true } } },
      },
    },
  });
  if (
    !notice ||
    notice.userId !== userId ||
    notice.provider.userId !== userId ||
    notice.resolvedAt ||
    notice.provider.user.status !== 'ACTIVE'
  )
    return false;
  const provider = notice.provider;
  if (notice.event === 'WALLET_LOW_BALANCE')
    return (
      provider.status === 'ACTIVE' &&
      !!provider.setupCompletedAt &&
      !!provider.wallet &&
      provider.wallet.balanceAmount - provider.wallet.heldAmount < minimum
    );
  if (notice.event === 'PROVIDER_SUSPENDED')
    return provider.status === 'SUSPENDED';
  return false;
}
