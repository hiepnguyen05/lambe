import { JwtService } from '@nestjs/jwt';
import { createHash, randomInt, randomUUID } from 'node:crypto';
import { PrismaService } from '../../src/infrastructure/persistence/postgres/prisma.service';

export async function marketplaceTestUser(
  prisma: PrismaService,
  jwt: JwtService,
) {
  const user = await prisma.user.create({
    data: {
      phone: `039${randomInt(0, 10_000_000).toString().padStart(7, '0')}`,
      fullName: `Marketplace test ${randomUUID()}`,
      roles: { create: { role: 'CUSTOMER' } },
    },
  });
  const session = await prisma.userSession.create({
    data: {
      userId: user.id,
      refreshTokenHash: createHash('sha256').update(randomUUID()).digest('hex'),
      expiresAt: new Date(Date.now() + 3_600_000),
    },
  });
  return {
    ...user,
    token: jwt.sign({
      sub: user.id,
      phone: user.phone,
      sessionId: session.id,
      purpose: 'access',
    }),
  };
}

export async function marketplaceTestProvider(
  prisma: PrismaService,
  jwt: JwtService,
) {
  const owner = await marketplaceTestUser(prisma, jwt);
  const application = await prisma.providerApplication.create({
    data: {
      userId: owner.id,
      providerType: 'INDIVIDUAL',
      status: 'APPROVED',
    },
  });
  const provider = await prisma.providerProfile.create({
    data: {
      userId: owner.id,
      sourceApplicationId: application.id,
      providerType: application.providerType,
      displayName: 'Test provider',
      status: 'ACTIVE',
      wallet: { create: {} },
    },
  });
  return { owner, provider };
}
