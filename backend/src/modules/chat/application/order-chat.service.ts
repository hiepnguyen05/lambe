import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { ensureChatConversation, lockChat } from './chat.helpers';

export interface AttachOrderChatOptions {
  providerUserId?: string;
  isNewOrder?: boolean;
}

@Injectable()
export class OrderChatService {
  async attach(
    tx: Prisma.TransactionClient,
    order: { id: string; customerId: string; providerId: string },
    options?: AttachOrderChatOptions,
  ) {
    const ownerUserId =
      options?.providerUserId ??
      (
        await tx.providerProfile.findUniqueOrThrow({
          where: { id: order.providerId },
          select: { userId: true },
        })
      ).userId;
    const { conversation, created } = await ensureChatConversation(
      tx,
      order.customerId,
      order.providerId,
      ownerUserId,
    );
    await lockChat(tx, conversation.id);
    await tx.serviceOrder.update({
      where: { id: order.id },
      data: { conversationId: conversation.id },
    });
    const eventKey = `order:${order.id}:created`;
    const alreadyExists = options?.isNewOrder
      ? false
      : Boolean(
          await tx.chatMessage.findUnique({
            where: { eventKey },
            select: { id: true },
          }),
        );
    if (!alreadyExists) {
      const lastSeq = created
        ? 0
        : (
            await tx.chatConversation.findUniqueOrThrow({
              where: { id: conversation.id },
              select: { lastSequence: true },
            })
          ).lastSequence;
      const sequence = lastSeq + 1;
      await tx.chatMessage.create({
        data: {
          conversationId: conversation.id,
          sequence,
          kind: 'ORDER_EVENT',
          orderId: order.id,
          eventKey,
          payload: { event: 'ORDER_REQUESTED' },
        },
      });
      await tx.chatConversation.update({
        where: { id: conversation.id },
        data: { lastSequence: sequence, lastMessageAt: new Date() },
      });
      await tx.chatParticipantState.update({
        where: {
          conversationId_userId: {
            conversationId: conversation.id,
            userId: order.customerId,
          },
        },
        data: { lastReadSequence: sequence },
      });
    }
    return conversation.id;
  }
}
