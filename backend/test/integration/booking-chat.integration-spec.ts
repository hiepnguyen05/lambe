import { randomUUID } from 'node:crypto';
import request from 'supertest';
import { setupBookingIntegration } from '../support/booking-test-app';

describe('booking HTTP + PostgreSQL — order conversations', () => {
  const booking = setupBookingIntegration('chat');
  const { scheduledBody, fixture, quoteThenCreate } = booking;

  it('supports consultation before booking without leaking another pair conversation', async () => {
    const f = await fixture();
    const stranger = await fixture();
    const clientMessageId = randomUUID();
    const first = await request(booking.app.getHttpServer())
      .post('/api/me/conversations')
      .auth(f.token, { type: 'bearer' })
      .send({
        providerId: f.provider.id,
        kind: 'TEXT',
        text: 'Tư vấn kiểu tóc',
        clientMessageId,
      })
      .expect(200);
    const chatId = (first.body as { conversationId: string }).conversationId;
    expect(
      (first.body as { message: { sequence: number } }).message.sequence,
    ).toBe(1);

    await request(booking.app.getHttpServer())
      .post('/api/me/conversations')
      .auth(f.token, { type: 'bearer' })
      .send({
        providerId: f.provider.id,
        kind: 'TEXT',
        text: 'Tư vấn kiểu tóc',
        clientMessageId,
      })
      .expect(200);
    expect(
      await booking.prisma.chatMessage.count({
        where: { conversationId: chatId },
      }),
    ).toBe(1);

    await request(booking.app.getHttpServer())
      .get(`/api/me/conversations/${chatId}/messages`)
      .auth(stranger.token, { type: 'bearer' })
      .expect(404);

    const reply = await request(booking.app.getHttpServer())
      .post(`/api/me/conversations/${chatId}/messages`)
      .auth(f.providerToken, { type: 'bearer' })
      .send({
        kind: 'TEXT',
        text: 'Có thể tư vấn ạ',
        clientMessageId: randomUUID(),
      })
      .expect(200);
    expect(
      (reply.body as { message: { sequence: number } }).message.sequence,
    ).toBe(2);

    await request(booking.app.getHttpServer())
      .put(`/api/me/conversations/${chatId}/block`)
      .auth(f.token, { type: 'bearer' })
      .expect(200);
    await request(booking.app.getHttpServer())
      .post(`/api/me/conversations/${chatId}/messages`)
      .auth(f.providerToken, { type: 'bearer' })
      .send({
        kind: 'TEXT',
        text: 'Tin bị chặn',
        clientMessageId: randomUUID(),
      })
      .expect(409);
  });

  it('links an order to the existing conversation without exposing booking PII in chat', async () => {
    const f = await fixture();
    const first = await request(booking.app.getHttpServer())
      .post('/api/me/conversations')
      .auth(f.token, { type: 'bearer' })
      .send({
        providerId: f.provider.id,
        text: 'Mình muốn đặt lịch',
        clientMessageId: randomUUID(),
      })
      .expect(200);
    const chatId = (first.body as { conversationId: string }).conversationId;
    const card = await request(booking.app.getHttpServer())
      .post(`/api/me/conversations/${chatId}/messages`)
      .auth(f.providerToken, { type: 'bearer' })
      .send({
        kind: 'SERVICE_CARD',
        providerServiceId: f.service.id,
        clientMessageId: randomUUID(),
      })
      .expect(200);
    expect(
      (card.body as { message: { payload: { priceAmount: number } } }).message
        .payload.priceAmount,
    ).toBe(100000);
    const booked = await quoteThenCreate(f.token, scheduledBody(f), {
      expectedStatus: 201,
    });
    const order = (
      booked.body as { data: { id: string; conversationId: string } }
    ).data;
    expect(order.conversationId).toBe(chatId);
    const messages = await request(booking.app.getHttpServer())
      .get(`/api/me/conversations/${chatId}/messages`)
      .auth(f.providerToken, { type: 'bearer' })
      .expect(200);
    const event = (
      messages.body as {
        data: { kind: string; orderId: string; payload: object }[];
      }
    ).data.find((item) => item.kind === 'ORDER_EVENT');
    expect(event?.orderId).toBe(order.id);
    expect(JSON.stringify(event)).not.toContain('Test address');
    expect(JSON.stringify(event)).not.toContain(f.customer.phone);
  });

  it('serializes simultaneous chat messages and keeps read cursors monotonic', async () => {
    const f = await fixture();
    const first = await request(booking.app.getHttpServer())
      .post('/api/me/conversations')
      .auth(f.token, { type: 'bearer' })
      .send({
        providerId: f.provider.id,
        text: 'Mở hội thoại',
        clientMessageId: randomUUID(),
      })
      .expect(200);
    const chatId = (first.body as { conversationId: string }).conversationId;
    const responses = await Promise.all(
      Array.from({ length: 12 }, (_, index) =>
        request(booking.app.getHttpServer())
          .post(`/api/me/conversations/${chatId}/messages`)
          .auth(f.providerToken, { type: 'bearer' })
          .send({
            kind: 'TEXT',
            text: `Tin ${index}`,
            clientMessageId: randomUUID(),
          }),
      ),
    );
    expect(responses.every((response) => response.status === 200)).toBe(true);
    const sequences = responses.map(
      (response) =>
        (response.body as { message: { sequence: number } }).message.sequence,
    );
    expect(new Set(sequences).size).toBe(12);
    expect(Math.min(...sequences)).toBe(2);
    expect(Math.max(...sequences)).toBe(13);

    await request(booking.app.getHttpServer())
      .patch(`/api/me/conversations/${chatId}/read`)
      .auth(f.token, { type: 'bearer' })
      .send({ lastReadSequence: 13 })
      .expect(200);
    const stale = await request(booking.app.getHttpServer())
      .patch(`/api/me/conversations/${chatId}/read`)
      .auth(f.token, { type: 'bearer' })
      .send({ lastReadSequence: 5 })
      .expect(200);
    expect((stale.body as { lastReadSequence: number }).lastReadSequence).toBe(
      13,
    );
  });
});
