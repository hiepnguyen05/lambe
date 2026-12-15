import { Prisma } from '@prisma/client';

export async function lockBookingResource(
  tx: Prisma.TransactionClient,
  providerId: string,
) {
  await tx.$queryRaw(
    Prisma.sql`SELECT "id" FROM "provider_profiles" WHERE "id" = ${providerId} FOR UPDATE`,
  );
}
