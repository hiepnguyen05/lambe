import {
  BadRequestException,
  ConflictException,
  Injectable,
} from '@nestjs/common';
import {
  Prisma,
  WalletHoldStatus,
  WalletTransactionType,
} from '@prisma/client';
import type { OrderRecord } from '../persistence/order.presenter';
@Injectable()
export class OrderWalletService {
  private lockWallet(transaction: Prisma.TransactionClient, id: string) {
    return transaction.$queryRaw(
      Prisma.sql`SELECT "id" FROM "provider_wallets" WHERE "id" = ${id} FOR UPDATE`,
    );
  }

  async hold(
    transaction: Prisma.TransactionClient,
    walletId: string | undefined,
    orderId: string,
    amount: number,
    canReceive: (wallet: {
      balanceAmount: number;
      heldAmount: number;
    }) => boolean,
  ): Promise<void> {
    if (!walletId) throw new BadRequestException('Nhà cung cấp chưa có ví.');
    await this.lockWallet(transaction, walletId);
    const freshWallet = await transaction.providerWallet.findUniqueOrThrow({
      where: { id: walletId },
    });
    if (!canReceive(freshWallet)) {
      throw new BadRequestException(
        'Số dư khả dụng không đủ mức tối thiểu để nhận đơn và giữ hoa hồng dự kiến.',
      );
    }
    const heldAfter = freshWallet.heldAmount + amount;
    await transaction.providerWallet.update({
      where: { id: freshWallet.id },
      data: { heldAmount: heldAfter },
    });
    await transaction.walletHold.create({
      data: {
        walletId: freshWallet.id,
        orderId,
        amount,
      },
    });
    await transaction.walletTransaction.create({
      data: {
        walletId: freshWallet.id,
        orderId,
        type: WalletTransactionType.HOLD,
        amount,
        balanceBeforeAmount: freshWallet.balanceAmount,
        balanceAfterAmount: freshWallet.balanceAmount,
        heldBeforeAmount: freshWallet.heldAmount,
        heldAfterAmount: heldAfter,
        idempotencyKey: `order:${orderId}:hold`,
      },
    });
  }

  async holdAdditional(
    transaction: Prisma.TransactionClient,
    walletId: string | undefined,
    orderId: string,
    addOnId: string,
    amount: number,
  ): Promise<void> {
    const hold = await transaction.walletHold.findUnique({
      where: { orderId },
    });
    if (
      !hold ||
      hold.status !== WalletHoldStatus.ACTIVE ||
      !walletId ||
      hold.walletId !== walletId
    ) {
      throw new ConflictException('Khoản giữ hoa hồng của đơn không hợp lệ.');
    }
    await this.lockWallet(transaction, walletId);
    const wallet = await transaction.providerWallet.findUniqueOrThrow({
      where: { id: walletId },
    });
    if (wallet.balanceAmount - wallet.heldAmount < amount) {
      throw new ConflictException(
        'Ví thợ không đủ số dư khả dụng cho dịch vụ thêm.',
      );
    }
    await transaction.providerWallet.update({
      where: { id: walletId },
      data: { heldAmount: { increment: amount } },
    });
    await transaction.walletHold.update({
      where: { orderId },
      data: { amount: { increment: amount } },
    });
    await transaction.walletTransaction.create({
      data: {
        walletId,
        orderId,
        type: WalletTransactionType.HOLD,
        amount,
        balanceBeforeAmount: wallet.balanceAmount,
        balanceAfterAmount: wallet.balanceAmount,
        heldBeforeAmount: wallet.heldAmount,
        heldAfterAmount: wallet.heldAmount + amount,
        idempotencyKey: `order:${orderId}:addon:${addOnId}:hold`,
        reason: 'ORDER_ADD_ON',
      },
    });
  }

  async release(
    transaction: Prisma.TransactionClient,
    order: OrderRecord,
    reason: string,
  ): Promise<void> {
    const hold = order.walletHold;
    const wallet = order.provider.wallet;
    if (!hold || !wallet || hold.status !== WalletHoldStatus.ACTIVE) return;
    await this.lockWallet(transaction, wallet.id);
    const freshWallet = await transaction.providerWallet.findUniqueOrThrow({
      where: { id: wallet.id },
    });
    if (freshWallet.heldAmount < hold.amount) {
      throw new ConflictException('Số tiền đang giữ trong ví không hợp lệ.');
    }
    const heldAfter = freshWallet.heldAmount - hold.amount;
    await transaction.providerWallet.update({
      where: { id: wallet.id },
      data: { heldAmount: heldAfter },
    });
    await transaction.walletHold.update({
      where: { id: hold.id },
      data: { status: WalletHoldStatus.RELEASED, releasedAt: new Date() },
    });
    await transaction.walletTransaction.create({
      data: {
        walletId: wallet.id,
        orderId: order.id,
        type: WalletTransactionType.RELEASE,
        amount: hold.amount,
        balanceBeforeAmount: freshWallet.balanceAmount,
        balanceAfterAmount: freshWallet.balanceAmount,
        heldBeforeAmount: freshWallet.heldAmount,
        heldAfterAmount: heldAfter,
        idempotencyKey: `order:${order.id}:release`,
        reason,
      },
    });
  }

  async capture(
    transaction: Prisma.TransactionClient,
    order: OrderRecord,
  ): Promise<void> {
    const hold = order.walletHold;
    const wallet = order.provider.wallet;
    if (!hold || hold.status !== WalletHoldStatus.ACTIVE || !wallet) {
      throw new ConflictException(
        'Không tìm thấy khoản hoa hồng đang được giữ.',
      );
    }
    await this.lockWallet(transaction, wallet.id);
    const freshWallet = await transaction.providerWallet.findUniqueOrThrow({
      where: { id: wallet.id },
    });
    if (
      freshWallet.heldAmount < hold.amount ||
      freshWallet.balanceAmount < hold.amount
    ) {
      throw new ConflictException('Số dư ví không hợp lệ để trừ hoa hồng.');
    }
    const balanceAfter = freshWallet.balanceAmount - hold.amount;
    const heldAfter = freshWallet.heldAmount - hold.amount;
    await transaction.providerWallet.update({
      where: { id: wallet.id },
      data: { balanceAmount: balanceAfter, heldAmount: heldAfter },
    });
    await transaction.walletHold.update({
      where: { id: hold.id },
      data: { status: WalletHoldStatus.CAPTURED, capturedAt: new Date() },
    });
    await transaction.walletTransaction.create({
      data: {
        walletId: wallet.id,
        orderId: order.id,
        type: WalletTransactionType.COMMISSION,
        amount: hold.amount,
        balanceBeforeAmount: freshWallet.balanceAmount,
        balanceAfterAmount: balanceAfter,
        heldBeforeAmount: freshWallet.heldAmount,
        heldAfterAmount: heldAfter,
        idempotencyKey: `order:${order.id}:commission`,
      },
    });
    if (order.platformFundedAmount > 0) {
      const reimbursedBalance = balanceAfter + order.platformFundedAmount;
      await transaction.providerWallet.update({
        where: { id: wallet.id },
        data: { balanceAmount: reimbursedBalance },
      });
      await transaction.walletTransaction.create({
        data: {
          walletId: wallet.id,
          orderId: order.id,
          type: WalletTransactionType.VOUCHER_REIMBURSEMENT,
          amount: order.platformFundedAmount,
          balanceBeforeAmount: balanceAfter,
          balanceAfterAmount: reimbursedBalance,
          heldBeforeAmount: heldAfter,
          heldAfterAmount: heldAfter,
          idempotencyKey: `order:${order.id}:voucher-reimbursement`,
          reason: 'PLATFORM_VOUCHER',
        },
      });
    }
  }
}
