import request from 'supertest';
import { OrderRescheduleService } from '../../src/modules/orders/application/scheduling/order-reschedule.service';
import { OrderOperationalAlertService } from '../../src/modules/orders/application/operations/order-operational-alert.service';
import { setupBookingIntegration } from '../support/booking-test-app';

describe('booking HTTP + PostgreSQL — rescheduling and overdue appointments', () => {
  const booking = setupBookingIntegration('reschedule');
  const { scheduledBody, fixture, quoteThenCreate, action } = booking;

  it('lets the provider propose a new appointment and only the customer decide it', async () => {
    const f = await fixture();
    const body = scheduledBody(f);
    const created = await quoteThenCreate(f.token, body, {
      expectedStatus: 201,
    });
    const id = (created.body as { data: { id: string } }).data.id;
    await action(f.providerToken, id, 'accept').expect(200);
    const proposedStartAt = new Date(
      Date.parse(body.scheduledAt) + 3 * 60 * 60_000,
    ).toISOString();
    const wallet = await booking.prisma.providerWallet.findUniqueOrThrow({
      where: { providerId: f.provider.id },
    });
    const proposal = await request(booking.app.getHttpServer())
      .post(`/api/me/provider/orders/${id}/reschedule`)
      .auth(f.providerToken, { type: 'bearer' })
      .send({ scheduledAt: proposedStartAt })
      .expect(200);
    const receipt = (
      proposal.body as { data: { id: string; requestedByRole: string } }
    ).data;
    expect(receipt.requestedByRole).toBe('PROVIDER');
    expect(
      (
        await booking.prisma.serviceOrder.findUniqueOrThrow({ where: { id } })
      ).scheduledAt?.toISOString(),
    ).toBe(body.scheduledAt);
    await request(booking.app.getHttpServer())
      .post(`/api/me/provider/orders/${id}/reschedule/decision`)
      .auth(f.providerToken, { type: 'bearer' })
      .send({ requestId: receipt.id, approve: true })
      .expect(409);
    await request(booking.app.getHttpServer())
      .post(`/api/me/orders/${id}/reschedule`)
      .auth(f.token, { type: 'bearer' })
      .send({ scheduledAt: proposedStartAt })
      .expect(409);
    const stranger = await fixture();
    await request(booking.app.getHttpServer())
      .post(`/api/me/orders/${id}/reschedule/decision`)
      .auth(stranger.token, { type: 'bearer' })
      .send({ requestId: receipt.id, approve: true })
      .expect(404);
    await request(booking.app.getHttpServer())
      .post(`/api/me/orders/${id}/reschedule/decision`)
      .auth(f.token, { type: 'bearer' })
      .send({ requestId: receipt.id, approve: true })
      .expect(200);
    const after = await booking.prisma.serviceOrder.findUniqueOrThrow({
      where: { id },
      include: { calendarBlock: true },
    });
    expect(after.scheduledAt?.toISOString()).toBe(proposedStartAt);
    expect(after.calendarBlock?.startAt.toISOString()).toBe(proposedStartAt);
    expect(
      await booking.prisma.providerWallet.findUniqueOrThrow({
        where: { id: wallet.id },
      }),
    ).toMatchObject({
      balanceAmount: wallet.balanceAmount,
      heldAmount: wallet.heldAmount,
    });
    const notice = await booking.prisma.orderNotification.findFirst({
      where: { orderId: id, event: 'ORDER_RESCHEDULE_ACCEPTED' },
      orderBy: { createdAt: 'desc' },
    });
    expect(notice?.userId).toBe(f.owner.id);
  });

  it('expires unanswered proposals without moving the appointment or releasing its money', async () => {
    const f = await fixture();
    const body = scheduledBody(f);
    const result = await quoteThenCreate(f.token, body, {
      expectedStatus: 201,
    });
    const id = (result.body as { data: { id: string } }).data.id;
    await action(f.providerToken, id, 'accept').expect(200);
    const beforeWallet = await booking.prisma.providerWallet.findUniqueOrThrow({
      where: { providerId: f.provider.id },
    });
    const response = await request(booking.app.getHttpServer())
      .post(`/api/me/provider/orders/${id}/reschedule`)
      .auth(f.providerToken, { type: 'bearer' })
      .send({
        scheduledAt: new Date(
          Date.parse(body.scheduledAt) + 3 * 60 * 60_000,
        ).toISOString(),
      })
      .expect(200);
    const proposalId = (response.body as { data: { id: string } }).data.id;
    await booking.prisma.orderRescheduleRequest.update({
      where: { id: proposalId },
      data: { expiresAt: new Date(Date.now() - 1000) },
    });
    const service = booking.app.get(OrderRescheduleService);
    await service.expirePendingRequests();
    expect(
      await booking.prisma.orderRescheduleRequest.findUniqueOrThrow({
        where: { id: proposalId },
      }),
    ).toMatchObject({ status: 'EXPIRED' });
    expect(
      (
        await booking.prisma.serviceOrder.findUniqueOrThrow({ where: { id } })
      ).scheduledAt?.toISOString(),
    ).toBe(body.scheduledAt);
    expect(
      await booking.prisma.providerWallet.findUniqueOrThrow({
        where: { id: beforeWallet.id },
      }),
    ).toMatchObject({
      balanceAmount: beforeWallet.balanceAmount,
      heldAmount: beforeWallet.heldAmount,
    });
    expect(
      await booking.prisma.orderNotification.count({
        where: { orderId: id, event: 'ORDER_RESCHEDULE_EXPIRED' },
      }),
    ).toBe(2);
    await service.expirePendingRequests();
    expect(
      await booking.prisma.orderNotification.count({
        where: { orderId: id, event: 'ORDER_RESCHEDULE_EXPIRED' },
      }),
    ).toBe(2);
    await request(booking.app.getHttpServer())
      .post(`/api/me/orders/${id}/reschedule/decision`)
      .auth(f.token, { type: 'bearer' })
      .send({ requestId: proposalId, approve: true })
      .expect(409);
  });

  it('exposes an overdue appointment and clears its alert only after a new time is agreed', async () => {
    const f = await fixture();
    const result = await quoteThenCreate(f.token, scheduledBody(f), {
      expectedStatus: 201,
    });
    const id = (result.body as { data: { id: string } }).data.id;
    await action(f.providerToken, id, 'accept').expect(200);
    const oldStart = new Date(Date.now() - 20 * 60_000);
    await booking.prisma.serviceOrder.update({
      where: { id },
      data: { scheduledAt: oldStart, expectedStartAt: oldStart },
    });
    const alert = await booking.prisma.orderOperationalAlert.create({
      data: { orderId: id, type: 'ACCEPTED_START_OVERDUE' },
    });
    const read = await request(booking.app.getHttpServer())
      .get(`/api/me/orders/${id}`)
      .auth(f.token, { type: 'bearer' })
      .expect(200);
    const dueAt = (
      read.body as { data: { scheduleOverdueAt: string; status: string } }
    ).data;
    expect(dueAt.status).toBe('ACCEPTED');
    expect(Date.parse(dueAt.scheduleOverdueAt)).toBe(
      oldStart.getTime() + 15 * 60_000,
    );
    const future = new Date(
      Date.parse(scheduledBody(f).scheduledAt) + 2 * 60 * 60_000,
    ).toISOString();
    const proposal = await request(booking.app.getHttpServer())
      .post(`/api/me/orders/${id}/reschedule`)
      .auth(f.token, { type: 'bearer' })
      .send({ scheduledAt: future })
      .expect(200);
    await request(booking.app.getHttpServer())
      .post(`/api/me/provider/orders/${id}/reschedule/decision`)
      .auth(f.providerToken, { type: 'bearer' })
      .send({
        requestId: (proposal.body as { data: { id: string } }).data.id,
        approve: true,
      })
      .expect(200);
    expect(
      await booking.prisma.orderOperationalAlert.findUniqueOrThrow({
        where: { id: alert.id },
      }),
    ).toMatchObject({
      status: 'RESOLVED',
      resolutionNote: 'RESCHEDULE_ACCEPTED',
    });
    expect(
      await booking.prisma.walletHold.findUniqueOrThrow({
        where: { orderId: id },
      }),
    ).toMatchObject({ status: 'ACTIVE' });
    await booking.prisma.serviceOrder.update({
      where: { id },
      data: { scheduledAt: oldStart, expectedStartAt: oldStart },
    });
    const watchdog = new OrderOperationalAlertService(
      booking.prisma,
      { record: jest.fn() } as never,
      { enqueueMany: jest.fn().mockResolvedValue(0) } as never,
    );
    await watchdog.scan();
    expect(
      await booking.prisma.orderOperationalAlert.count({
        where: { orderId: id, type: 'ACCEPTED_START_OVERDUE', status: 'OPEN' },
      }),
    ).toBe(1);
    await watchdog.scan();
    expect(
      await booking.prisma.orderOperationalAlert.count({
        where: { orderId: id, type: 'ACCEPTED_START_OVERDUE', status: 'OPEN' },
      }),
    ).toBe(1);
  });

  it('serializes concurrent responses to one provider proposal', async () => {
    const f = await fixture();
    const body = scheduledBody(f);
    const created = await quoteThenCreate(f.token, body, {
      expectedStatus: 201,
    });
    const id = (created.body as { data: { id: string } }).data.id;
    await action(f.providerToken, id, 'accept').expect(200);
    const proposed = new Date(
      Date.parse(body.scheduledAt) + 3 * 60 * 60_000,
    ).toISOString();
    const proposal = await request(booking.app.getHttpServer())
      .post(`/api/me/provider/orders/${id}/reschedule`)
      .auth(f.providerToken, { type: 'bearer' })
      .send({ scheduledAt: proposed })
      .expect(200);
    const proposalId = (proposal.body as { data: { id: string } }).data.id;
    const replies = await Promise.all(
      [true, false].map((approve) =>
        request(booking.app.getHttpServer())
          .post(`/api/me/orders/${id}/reschedule/decision`)
          .auth(f.token, { type: 'bearer' })
          .send({ requestId: proposalId, approve }),
      ),
    );
    expect(replies.map((reply) => reply.status).sort()).toEqual([200, 409]);
    const after = await booking.prisma.orderRescheduleRequest.findUniqueOrThrow(
      {
        where: { id: proposalId },
      },
    );
    const order = await booking.prisma.serviceOrder.findUniqueOrThrow({
      where: { id },
      include: { calendarBlock: true },
    });
    const confirmed = after.status === 'ACCEPTED' ? proposed : body.scheduledAt;
    expect(order.scheduledAt?.toISOString()).toBe(confirmed);
    expect(order.calendarBlock?.startAt.toISOString()).toBe(confirmed);
    expect(
      await booking.prisma.orderNotification.count({
        where: {
          orderId: id,
          event: {
            in: ['ORDER_RESCHEDULE_ACCEPTED', 'ORDER_RESCHEDULE_REJECTED'],
          },
        },
      }),
    ).toBe(1);
  });

  it('changes an accepted scheduled order only after provider approval', async () => {
    const f = await fixture();
    const body = scheduledBody(f);
    const created = await quoteThenCreate(f.token, body, {
      expectedStatus: 201,
    });
    const id = (created.body as { data: { id: string } }).data.id;
    await action(f.providerToken, id, 'accept').expect(200);
    const proposedStartAt = new Date(
      Date.parse(body.scheduledAt) + 2 * 60 * 60 * 1000,
    ).toISOString();
    const firstProposal = await request(booking.app.getHttpServer())
      .post(`/api/me/orders/${id}/reschedule`)
      .auth(f.token, { type: 'bearer' })
      .send({ scheduledAt: proposedStartAt })
      .expect(200);
    const before = await booking.prisma.serviceOrder.findUniqueOrThrow({
      where: { id },
    });
    expect(before.expectedStartAt.toISOString()).toBe(body.scheduledAt);
    await request(booking.app.getHttpServer())
      .post(`/api/me/provider/orders/${id}/reschedule/decision`)
      .auth(f.providerToken, { type: 'bearer' })
      .send({ approve: false })
      .expect(200);
    const replacement = await request(booking.app.getHttpServer())
      .post(`/api/me/orders/${id}/reschedule`)
      .auth(f.token, { type: 'bearer' })
      .send({ scheduledAt: proposedStartAt })
      .expect(200);
    await request(booking.app.getHttpServer())
      .post(`/api/me/provider/orders/${id}/reschedule/decision`)
      .auth(f.providerToken, { type: 'bearer' })
      .send({
        requestId: (firstProposal.body as { data: { id: string } }).data.id,
        approve: true,
      })
      .expect(409);
    await request(booking.app.getHttpServer())
      .post(`/api/me/provider/orders/${id}/reschedule/decision`)
      .auth(f.providerToken, { type: 'bearer' })
      .send({
        requestId: (replacement.body as { data: { id: string } }).data.id,
        approve: true,
      })
      .expect(200);
    const after = await booking.prisma.serviceOrder.findUniqueOrThrow({
      where: { id },
      include: { calendarBlock: true },
    });
    expect(after.expectedStartAt.toISOString()).toBe(proposedStartAt);
    expect(after.calendarBlock?.startAt.toISOString()).toBe(proposedStartAt);
  });

  it('keeps an accepted scheduled order waiting until its departure window', async () => {
    const f = await fixture();
    const result = await quoteThenCreate(f.token, scheduledBody(f), {
      expectedStatus: 201,
    });
    const data = (
      result.body as {
        data: {
          id: string;
          providerResponseDeadlineAt: string;
          scheduledAt: string;
        };
      }
    ).data;
    const accepted = await action(f.providerToken, data.id, 'accept').expect(
      200,
    );
    expect(
      (accepted.body as { data: Record<string, unknown> }).data,
    ).toMatchObject({
      status: 'ACCEPTED',
      departureAvailableAt: new Date(
        Date.parse(data.scheduledAt) - 60 * 60_000,
      ).toISOString(),
    });
    const early = await action(f.providerToken, data.id, 'en-route').expect(
      409,
    );
    expect((early.body as { code: string }).code).toBe('TOO_EARLY_TO_DEPART');
    expect(
      await booking.prisma.serviceOrder.findUnique({ where: { id: data.id } }),
    ).toMatchObject({ status: 'ACCEPTED' });
  });

  it('blocks departure as soon as the appointment has passed without changing the order or hold', async () => {
    const f = await fixture();
    const result = await quoteThenCreate(f.token, scheduledBody(f), {
      expectedStatus: 201,
    });
    const id = (result.body as { data: { id: string } }).data.id;
    await action(f.providerToken, id, 'accept').expect(200);
    const hold = await booking.prisma.walletHold.findUniqueOrThrow({
      where: { orderId: id },
    });
    const oldStart = new Date(Date.now() - 60_000);
    await booking.prisma.serviceOrder.update({
      where: { id },
      data: { scheduledAt: oldStart, expectedStartAt: oldStart },
    });
    const response = await action(f.providerToken, id, 'en-route').expect(409);
    expect((response.body as { code: string }).code).toBe('APPOINTMENT_PASSED');
    expect(
      await booking.prisma.serviceOrder.findUniqueOrThrow({ where: { id } }),
    ).toMatchObject({
      status: 'ACCEPTED',
      scheduledAt: oldStart,
    });
    expect(
      await booking.prisma.walletHold.findUniqueOrThrow({
        where: { orderId: id },
      }),
    ).toEqual(hold);
    expect(
      await booking.prisma.orderNotification.count({
        where: { orderId: id, event: 'ORDER_EN_ROUTE' },
      }),
    ).toBe(0);
    // A new agreed appointment must reopen departure; lateness is not a permanent lock.
    const futureStart = new Date(Date.now() + 30 * 60_000);
    await booking.prisma.serviceOrder.update({
      where: { id },
      data: { scheduledAt: futureStart, expectedStartAt: futureStart },
    });
    await action(f.providerToken, id, 'en-route').expect(200);
  });
});
