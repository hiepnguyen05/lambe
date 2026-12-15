import { NotFoundException } from '@nestjs/common';
import { ChatAttachment, ChatMessage, Prisma } from '@prisma/client';
import { PrismaService } from '../../../infrastructure/persistence/postgres/prisma.service';
import type { MediaStorage } from '../../upload/application/media-storage.port';

type Db = PrismaService | Prisma.TransactionClient;

export const chatContextInclude = {
  customer: { select: { fullName: true, avatarUrl: true } },
  provider: {
    select: {
      userId: true,
      status: true,
      displayName: true,
      avatarUrl: true,
      user: { select: { status: true } },
    },
  },
} satisfies Prisma.ChatConversationInclude;
export type AccessibleChat = Prisma.ChatConversationGetPayload<{
  include: typeof chatContextInclude;
}>;

export async function findAccessibleChat(db: Db, id: string, userId: string) {
  const conversation = await db.chatConversation.findFirst({
    where: { id, OR: [{ customerId: userId }, { provider: { userId } }] },
    include: chatContextInclude,
  });
  if (!conversation) throw new NotFoundException('Không tìm thấy hội thoại.');
  return conversation;
}

export async function lockAccessibleChat(
  tx: Prisma.TransactionClient,
  id: string,
  userId: string,
) {
  await lockChat(tx, id);
  return findAccessibleChat(tx, id, userId);
}

export function chatRecipients(conversation: AccessibleChat, senderId: string) {
  const ids = new Set([conversation.customerId, conversation.provider.userId]);
  ids.delete(senderId);
  return [...ids].map((userId) => ({
    userId,
    recipientRole:
      userId === conversation.customerId
        ? ('CUSTOMER' as const)
        : ('PROVIDER' as const),
  }));
}

export function presentChatContext(conversation: AccessibleChat) {
  return {
    type: 'CONSULTATION' as const,
    readOnly:
      conversation.provider.status !== 'ACTIVE' ||
      conversation.provider.user.status !== 'ACTIVE',
  };
}

export function chatParticipants(conversation: AccessibleChat) {
  return [
    {
      userId: conversation.customerId,
      role: 'CUSTOMER',
      displayName: conversation.customer.fullName,
      avatarUrl: conversation.customer.avatarUrl,
    },
    {
      userId: conversation.provider.userId,
      role: 'PROVIDER',
      displayName: conversation.provider.displayName,
      avatarUrl: conversation.provider.avatarUrl,
    },
  ];
}

export async function ensureChatConversation(
  tx: Prisma.TransactionClient,
  customerId: string,
  providerId: string,
  providerUserId: string,
) {
  const inserted = await tx.chatConversation.createMany({
    data: [{ customerId, providerId }],
    skipDuplicates: true,
  });
  const conversation = await tx.chatConversation.findUniqueOrThrow({
    where: { customerId_providerId: { customerId, providerId } },
  });
  await tx.chatParticipantState.createMany({
    data: [...new Set([customerId, providerUserId])].map((userId) => ({
      conversationId: conversation.id,
      userId,
    })),
    skipDuplicates: true,
  });
  return { conversation, created: inserted.count === 1 };
}

export async function lockChat(tx: Prisma.TransactionClient, id: string) {
  await tx.$queryRaw(
    Prisma.sql`SELECT "id" FROM "chat_conversations" WHERE "id" = ${id} FOR UPDATE`,
  );
}

type ChatMessageWithAttachments = ChatMessage & {
  attachments?: ChatAttachment[];
};

const mimeTypeOf = (format: string): string =>
  format.toLowerCase() === 'jpg' || format.toLowerCase() === 'jpeg'
    ? 'image/jpeg'
    : `image/${format.toLowerCase()}`;

export function presentChatMessage(
  message: ChatMessageWithAttachments,
  mediaStorage?: MediaStorage,
) {
  return {
    id: message.id,
    sequence: message.sequence,
    senderUserId: message.senderUserId,
    kind: message.kind,
    text: message.text,
    providerServiceId: message.providerServiceId,
    orderId: message.orderId,
    payload: message.payload,
    attachments: (message.attachments ?? []).map((attachment) => ({
      id: attachment.id,
      url: mediaStorage?.createPrivateDownloadUrl(
        attachment.publicId,
        attachment.fileFormat,
      ),
      mimeType: mimeTypeOf(attachment.fileFormat),
      byteSize: attachment.byteSize,
      width: attachment.width,
      height: attachment.height,
      position: attachment.position,
    })),
    clientMessageId: message.clientMessageId,
    createdAt: message.createdAt,
  };
}
