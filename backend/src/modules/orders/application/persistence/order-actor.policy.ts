import type { Prisma } from '@prisma/client';

export function servingOrderWhere(
  userId: string,
): Prisma.ServiceOrderWhereInput {
  return { provider: { userId } };
}

export const providerOrderReadWhere = servingOrderWhere;

export function orderServingUserId(order: { provider: { userId: string } }) {
  return order.provider.userId;
}
