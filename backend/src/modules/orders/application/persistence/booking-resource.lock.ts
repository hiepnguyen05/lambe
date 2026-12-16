import { NotFoundException } from '@nestjs/common';
import { Prisma } from '@prisma/client';

export async function lockBookingResource(
  tx: Prisma.TransactionClient,
  providerId: string,
) {
  await tx.$queryRaw(
    Prisma.sql`SELECT "id" FROM "provider_profiles" WHERE "id" = ${providerId} FOR UPDATE`,
  );
}

export async function lockOrderRow(
  tx: Prisma.TransactionClient,
  orderId: string,
) {
  await tx.$queryRaw(
    Prisma.sql`SELECT "id" FROM "service_orders" WHERE "id" = ${orderId} FOR UPDATE`,
  );
}

export async function lockOrderProviderAndRow(
  tx: Prisma.TransactionClient,
  lockProvider: (
    tx: Prisma.TransactionClient,
    providerId: string,
  ) => Promise<void>,
  orderId: string,
  owner?: Prisma.ServiceOrderWhereInput,
): Promise<string> {
  const match = await tx.serviceOrder.findFirst({
    where: { id: orderId, ...owner },
    select: { providerId: true },
  });
  if (!match) throw new NotFoundException('Không tìm thấy đơn dịch vụ.');
  await lockProvider(tx, match.providerId);
  await lockOrderRow(tx, orderId);
  return match.providerId;
}
