import { randomUUID } from 'node:crypto';
import request from 'supertest';
import { BookingCalendarService } from '../../src/modules/orders/application/scheduling/booking-calendar.service';
import { setupBookingIntegration } from '../support/booking-test-app';

describe('booking HTTP + PostgreSQL — create, capacity and account ownership', () => {
  const booking = setupBookingIntegration('booking');
  const {
    marker,
    point,
    locations,
    scheduledAt,
    scheduledBody,
    signUserToken,
    fixture,
    quoteThenCreate,
    createWithQuote,
    action,
  } = booking;

  it('creates one future booking with two immutable items while the provider is offline', async () => {
    const f = await fixture();
    const firstCatalog = await booking.prisma.service.findUniqueOrThrow({
      where: { id: f.service.serviceId },
    });
    const suffix = randomUUID();
    const secondCatalog = await booking.prisma.service.create({
      data: {
        categoryId: firstCatalog.categoryId,
        code: suffix,
        name: 'Goi dau',
        normalizedName: suffix,
        slug: suffix,
        status: 'ACTIVE',
        minPriceAmount: 10_000,
        maxPriceAmount: 1_000_000,
        defaultDurationMinutes: 30,
      },
    });
    const second = await booking.prisma.providerService.create({
      data: {
        providerId: f.provider.id,
        serviceId: secondCatalog.id,
        sourceApplicationId: f.service.sourceApplicationId,
        priceAmount: 150_000,
        durationMinutes: 30,
        status: 'ACTIVE',
      },
    });
    locations.getPosition.mockResolvedValue(null);
    try {
      const body = {
        ...scheduledBody(f),
        providerServiceIds: [second.id, f.service.id],
      };
      const offlineQuote = await request(booking.app.getHttpServer())
        .post('/api/orders/quote')
        .auth(f.token, { type: 'bearer' })
        .send({ ...body, bookingType: 'ASAP', scheduledAt: undefined });
      expect(offlineQuote.status).toBe(409);
      const created = await quoteThenCreate(f.token, body, {
        expectedStatus: 201,
      });
      const orderId = (created.body as { data: { id: string } }).data.id;
      const saved = await booking.prisma.serviceOrder.findUniqueOrThrow({
        where: { id: orderId },
        include: { items: true, calendarBlock: true },
      });
      expect(saved).toMatchObject({
        servicePriceAmount: 250_000,
        durationMinutes: 90,
        status: 'PENDING_PROVIDER',
      });
      expect(saved.items.map((item) => item.providerServiceId).sort()).toEqual(
        [f.service.id, second.id].sort(),
      );
      if (!saved.calendarBlock) throw new Error('Booking must reserve time');
      expect(
        saved.calendarBlock.endAt.getTime() - saved.expectedStartAt.getTime(),
      ).toBe(90 * 60_000);
      expect(
        saved.providerResponseDeadlineAt.getTime() - saved.createdAt.getTime(),
      ).toBeGreaterThan(29 * 60_000);
    } finally {
      locations.getPosition.mockResolvedValue(point);
    }
  });

  it('requires authentication and an idempotency key', async () => {
    const f = await fixture();
    await request(booking.app.getHttpServer())
      .post('/api/orders')
      .send(scheduledBody(f))
      .expect(401);
    await request(booking.app.getHttpServer())
      .post('/api/orders')
      .auth(f.token, { type: 'bearer' })
      .send(scheduledBody(f))
      .expect(400);
    await quoteThenCreate(
      f.token,
      {
        ...scheduledBody(f),
        scheduledAt: '2026-10-20T14:00:00',
      },
      { expectedStatus: 400 },
    );
    await quoteThenCreate(
      f.token,
      { ...scheduledBody(f), totalAmount: 1 },
      { expectedStatus: 400 },
    );
  });

  it('rejects a changed price after quoting and a tampered quote token', async () => {
    const f = await fixture();
    const body = scheduledBody(f);
    const quote = await request(booking.app.getHttpServer())
      .post('/api/orders/quote')
      .auth(f.token, { type: 'bearer' })
      .send(body)
      .expect(200);
    const quoteToken = (quote.body as { data: { quoteToken: string } }).data
      .quoteToken;
    await request(booking.app.getHttpServer())
      .post('/api/orders')
      .auth(f.token, { type: 'bearer' })
      .set('Idempotency-Key', randomUUID())
      .send({ ...body, quoteToken: `${quoteToken}x` })
      .expect(409);
    await booking.prisma.providerService.update({
      where: { id: f.service.id },
      data: { priceAmount: f.service.priceAmount + 10000 },
    });
    const changed = await request(booking.app.getHttpServer())
      .post('/api/orders')
      .auth(f.token, { type: 'bearer' })
      .set('Idempotency-Key', randomUUID())
      .send({ ...body, quoteToken })
      .expect(409);
    expect((changed.body as { code?: string }).code).toBe('QUOTE_CHANGED');
  });

  it('rejects a quote when the saved address changes before booking', async () => {
    const f = await fixture();
    const body = scheduledBody(f);
    const quote = await request(booking.app.getHttpServer())
      .post('/api/orders/quote')
      .auth(f.token, { type: 'bearer' })
      .send(body)
      .expect(200);
    const quoteToken = (quote.body as { data: { quoteToken: string } }).data
      .quoteToken;
    await booking.prisma.customerAddress.update({
      where: { id: f.address.id },
      data: { addressLine: 'Different destination' },
    });
    const response = await request(booking.app.getHttpServer())
      .post('/api/orders')
      .auth(f.token, { type: 'bearer' })
      .set('Idempotency-Key', randomUUID())
      .send({ ...body, quoteToken })
      .expect(409);
    expect((response.body as { code?: string }).code).toBe('QUOTE_CHANGED');
    expect(
      await booking.prisma.serviceOrder.count({
        where: { customerId: f.customer.id },
      }),
    ).toBe(0);
  });

  it('paginates orders with an owner-scoped cursor', async () => {
    const f = await fixture();
    const other = await fixture();
    const first = await quoteThenCreate(f.token, scheduledBody(f), {
      expectedStatus: 201,
    });
    const firstId = (first.body as { data: { id: string } }).data.id;
    await request(booking.app.getHttpServer())
      .post(`/api/me/orders/${firstId}/cancel`)
      .auth(f.token, { type: 'bearer' })
      .send({ reason: 'Đổi lịch thử nghiệm.' })
      .expect(200);
    const second = await quoteThenCreate(f.token, scheduledBody(f), {
      expectedStatus: 201,
    });
    const secondId = (second.body as { data: { id: string } }).data.id;
    const list = (cursor?: string) =>
      request(booking.app.getHttpServer())
        .get('/api/me/orders')
        .auth(f.token, { type: 'bearer' })
        .query({ limit: 1, ...(cursor ? { cursor } : {}) });
    const page1 = await list().expect(200);
    const page1Body = page1.body as {
      data: { id: string }[];
      meta: { nextCursor: string | null };
    };
    expect(page1Body.data).toHaveLength(1);
    expect(page1Body.meta.nextCursor).toBe(page1Body.data[0].id);
    const page2 = await list(page1Body.meta.nextCursor!).expect(200);
    const page2Body = page2.body as {
      data: { id: string }[];
      meta: { nextCursor: string | null };
    };
    expect(new Set([page1Body.data[0].id, page2Body.data[0].id])).toEqual(
      new Set([firstId, secondId]),
    );
    expect(page2Body.meta.nextCursor).toBeNull();
    const otherOrder = await quoteThenCreate(
      other.token,
      scheduledBody(other),
      { expectedStatus: 201 },
    );
    const otherId = (otherOrder.body as { data: { id: string } }).data.id;
    await list(otherId).expect(400);
  });

  it('allows only one of 40 concurrent customers to reserve the same slot', async () => {
    const f = await fixture();
    const identities = await Promise.all(
      Array.from({ length: 40 }, async () => {
        const user = await booking.prisma.user.create({
          data: { phone: randomUUID(), fullName: marker },
        });
        const address = await booking.prisma.customerAddress.create({
          data: {
            userId: user.id,
            label: 'Home',
            addressLine: 'Test',
            ...point,
          },
        });
        return {
          token: await signUserToken(user),
          addressId: address.id,
        };
      }),
    );
    const quoted: { token: string; body: object; quoteToken: string }[] = [];
    const slot = scheduledBody(f);
    for (const identity of identities) {
      const body = { ...slot, customerAddressId: identity.addressId };
      const response = await request(booking.app.getHttpServer())
        .post('/api/orders/quote')
        .auth(identity.token, { type: 'bearer' })
        .send(body)
        .expect(200);
      quoted.push({
        token: identity.token,
        body,
        quoteToken: (response.body as { data: { quoteToken: string } }).data
          .quoteToken,
      });
    }
    const started = performance.now();
    const results = await Promise.all(
      quoted.map((item) =>
        createWithQuote(item.token, item.body, { quoteToken: item.quoteToken }),
      ),
    );
    expect(results.filter((result) => result.status === 201)).toHaveLength(1);
    expect(results.filter((result) => result.status === 409)).toHaveLength(39);
    expect(
      await booking.prisma.providerCalendarBlock.count({
        where: { providerId: f.provider.id, active: true },
      }),
    ).toBe(1);
    process.stdout.write(
      `booking contention: 40 HTTP requests in ${Math.round(performance.now() - started)} ms\n`,
    );
  });

  it('replays duplicate requests and refuses the same key with a different payload', async () => {
    const f = await fixture();
    const key = randomUUID();
    const body = scheduledBody(f);
    const quote = await request(booking.app.getHttpServer())
      .post('/api/orders/quote')
      .auth(f.token, { type: 'bearer' })
      .send(body)
      .expect(200);
    const quoteToken = (quote.body as { data: { quoteToken: string } }).data
      .quoteToken;
    const responses = await Promise.all(
      Array.from({ length: 12 }, () =>
        createWithQuote(f.token, body, { key, quoteToken }),
      ),
    );
    expect(responses.every((result) => result.status === 201)).toBe(true);
    const ids = responses.map(
      (result) => (result.body as { data: { id: string } }).data.id,
    );
    expect(new Set(ids).size).toBe(1);
    await request(booking.app.getHttpServer())
      .post('/api/orders')
      .auth(f.token, { type: 'bearer' })
      .set('Idempotency-Key', key)
      .send({ ...body, quoteToken, customerNote: 'different' })
      .expect(409);
    expect(
      await booking.prisma.serviceOrder.count({
        where: { customerId: f.customer.id },
      }),
    ).toBe(1);
  });

  it('releases expired holds even if the expiry worker has not run yet', async () => {
    const f = await fixture();
    const created = await quoteThenCreate(f.token, scheduledBody(f), {
      expectedStatus: 201,
    });
    const id = (created.body as { data: { id: string } }).data.id;
    await booking.prisma.serviceOrder.update({
      where: { id },
      data: { providerResponseDeadlineAt: new Date(Date.now() - 1000) },
    });
    await booking.prisma.providerCalendarBlock.update({
      where: { orderId: id },
      data: { holdExpiresAt: new Date(Date.now() - 1000) },
    });
    await quoteThenCreate(f.token, scheduledBody(f), { expectedStatus: 201 });
    expect(
      await booking.prisma.serviceOrder.findUnique({ where: { id } }),
    ).toMatchObject({ status: 'EXPIRED' });
    expect(
      await booking.prisma.providerCalendarBlock.findUnique({
        where: { orderId: id },
      }),
    ).toMatchObject({ active: false });
  });

  it('denies other owners, enforces radius, supports time off and suggests later slots', async () => {
    const f = await fixture();
    const stranger = await fixture();
    await quoteThenCreate(stranger.token, scheduledBody(f), {
      expectedStatus: 404,
    });
    const day = scheduledAt().slice(0, 10);
    const from = scheduledAt();
    const to = new Date(Date.parse(from) + 3600000).toISOString();
    const pause = await request(booking.app.getHttpServer())
      .post('/api/me/provider/calendar/time-off')
      .auth(f.providerToken, { type: 'bearer' })
      .send({ from, to, reason: 'Break' })
      .expect(201);
    const pauseId = (pause.body as { data: { id: string } }).data.id;
    const unavailable = await request(booking.app.getHttpServer())
      .post('/api/orders/quote')
      .auth(f.token, { type: 'bearer' })
      .send(scheduledBody(f))
      .expect(200);
    expect(
      (unavailable.body as { data: { available: boolean } }).data.available,
    ).toBe(false);
    const slots = await request(booking.app.getHttpServer())
      .get(`/api/providers/${f.provider.id}/availability`)
      .auth(f.token, { type: 'bearer' })
      .query({
        providerServiceId: f.service.id,
        customerAddressId: f.address.id,
        date: day,
      })
      .expect(200);
    expect(
      (slots.body as { data: { slots: unknown[] } }).data.slots.length,
    ).toBeGreaterThan(0);
    await request(booking.app.getHttpServer())
      .delete(`/api/me/provider/calendar/time-off/${pauseId}`)
      .auth(stranger.providerToken, { type: 'bearer' })
      .expect(404);
    await request(booking.app.getHttpServer())
      .delete(`/api/me/provider/calendar/time-off/${pauseId}`)
      .auth(f.providerToken, { type: 'bearer' })
      .expect(200);
    await booking.prisma.providerProfile.update({
      where: { id: f.provider.id },
      data: { serviceAreaLatitude: point.latitude + 0.1 },
    });
    await quoteThenCreate(f.token, scheduledBody(f), { expectedStatus: 409 });
  });

  it('uses the PostgreSQL exclusion constraint even when application locking is bypassed', async () => {
    const f = await fixture();
    const startAt = new Date(scheduledAt());
    const endAt = new Date(startAt.getTime() + 3600000);
    const results = await Promise.allSettled(
      Array.from({ length: 10 }, () =>
        booking.prisma.providerCalendarBlock.create({
          data: {
            providerId: f.provider.id,
            startAt,
            endAt,
            reason: 'DB contention test',
          },
        }),
      ),
    );
    expect(results.filter((r) => r.status === 'fulfilled')).toHaveLength(1);
    expect(results.filter((r) => r.status === 'rejected')).toHaveLength(9);
  });

  it('does not expose an unaccepted address on provider cancellation or permit other owners to mutate orders', async () => {
    const f = await fixture();
    const stranger = await fixture();
    const created = await quoteThenCreate(f.token, scheduledBody(f), {
      expectedStatus: 201,
    });
    const id = (created.body as { data: { id: string } }).data.id;
    await action(stranger.providerToken, id, 'reject', {
      reason: 'Not mine',
    }).expect(404);
    await request(booking.app.getHttpServer())
      .post(`/api/me/orders/${id}/cancel`)
      .auth(stranger.token, { type: 'bearer' })
      .send({ reason: 'Not mine' })
      .expect(404);
    const response = await action(f.providerToken, id, 'cancel', {
      reason: 'Cannot serve',
    }).expect(200);
    expect((response.body as { data: object }).data).toMatchObject({
      status: 'CANCELLED',
      addressLine: null,
      addressLatitude: null,
      contactPhone: null,
      customer: { phone: null },
    });
  });

  it('protects buffers between neighbouring bookings and refuses new bookings while a previous job overruns', async () => {
    const f = await fixture();
    const created = await quoteThenCreate(f.token, scheduledBody(f), {
      expectedStatus: 201,
    });
    const id = (created.body as { data: { id: string } }).data.id;
    await action(f.providerToken, id, 'accept').expect(200);
    const tooClose = new Date(
      Date.parse(scheduledAt()) - 60 * 60000,
    ).toISOString();
    const unavailable = await request(booking.app.getHttpServer())
      .post('/api/orders/quote')
      .auth(f.token, { type: 'bearer' })
      .send({ ...scheduledBody(f), scheduledAt: tooClose })
      .expect(200);
    expect(
      (unavailable.body as { data: { available: boolean } }).data.available,
    ).toBe(false);
    const now = new Date();
    await booking.prisma.serviceOrder.update({
      where: { id },
      data: {
        status: 'IN_PROGRESS',
        startedAt: new Date(now.getTime() - 90 * 60000),
      },
    });
    await booking.prisma.providerCalendarBlock.update({
      where: { orderId: id },
      data: {
        startAt: new Date(now.getTime() - 90 * 60000),
        endAt: new Date(now.getTime() - 30 * 60000),
      },
    });
    const quote = await request(booking.app.getHttpServer())
      .post('/api/orders/quote')
      .auth(f.token, { type: 'bearer' })
      .send({
        providerServiceId: f.service.id,
        customerAddressId: f.address.id,
        bookingType: 'ASAP',
      })
      .expect(200);
    expect((quote.body as { data: object }).data).toMatchObject({
      available: false,
      reason: 'PROVIDER_BUSY',
    });
    const blocks = await booking.app
      .get(BookingCalendarService)
      .read([f.provider.id], now, new Date(now.getTime() + 86400000));
    expect(blocks.get(f.provider.id)?.[0]).toMatchObject({
      estimated: true,
      executing: true,
    });
    expect(blocks.get(f.provider.id)![0].endAt.getTime()).toBeGreaterThan(
      now.getTime(),
    );
  });

  it('rechecks wallet funds at acceptance and keeps a failed acceptance atomic', async () => {
    const f = await fixture();
    const created = await quoteThenCreate(f.token, scheduledBody(f), {
      expectedStatus: 201,
    });
    const id = (created.body as { data: { id: string } }).data.id;
    await booking.prisma.providerWallet.update({
      where: { providerId: f.provider.id },
      data: { balanceAmount: 0 },
    });
    await action(f.providerToken, id, 'accept')
      .expect(409)
      .expect(({ body }: { body: { code: string } }) => {
        expect(body.code).toBe('PROVIDER_NOT_ACCEPTING_ORDERS');
      });
    expect(
      await booking.prisma.walletHold.count({ where: { orderId: id } }),
    ).toBe(0);
    expect(
      await booking.prisma.serviceOrder.findUnique({ where: { id } }),
    ).toMatchObject({ status: 'PENDING_PROVIDER' });
    expect(
      await booking.prisma.providerCalendarBlock.findUnique({
        where: { orderId: id },
      }),
    ).toMatchObject({ active: true });
  });

  it('lists only the providers accepted appointments in service-time order', async () => {
    const f = await fixture();
    const body = scheduledBody(f);
    const early = new Date(body.scheduledAt);
    const late = new Date(early.getTime() + 3 * 60 * 60_000);
    const later = await quoteThenCreate(
      f.token,
      {
        ...body,
        scheduledAt: late.toISOString(),
      },
      { expectedStatus: 201 },
    );
    const sooner = await quoteThenCreate(f.token, body, {
      expectedStatus: 201,
    });
    const lateId = (later.body as { data: { id: string } }).data.id;
    const earlyId = (sooner.body as { data: { id: string } }).data.id;
    await action(f.providerToken, lateId, 'accept').expect(200);
    await action(f.providerToken, earlyId, 'accept').expect(200);
    await quoteThenCreate(
      f.token,
      {
        ...body,
        scheduledAt: new Date(late.getTime() + 3 * 60 * 60_000).toISOString(),
      },
      { expectedStatus: 201 },
    );
    const path = '/api/me/provider/orders/upcoming';
    await request(booking.app.getHttpServer()).get(path).expect(401);
    const response = await request(booking.app.getHttpServer())
      .get(path)
      .auth(f.providerToken, { type: 'bearer' })
      .expect(200);
    const records = (response.body as { data: { id: string }[] }).data;
    expect(records.map((row) => row.id)).toEqual([earlyId, lateId]);
    const saved = await booking.prisma.serviceOrder.findUniqueOrThrow({
      where: { id: earlyId },
    });
    expect(records[0]).toHaveProperty(
      'travelDistanceKm',
      saved.travelDistanceKm,
    );
    expect(records[0]).not.toHaveProperty('commissionHold');
    const outsider = await fixture();
    const other = await request(booking.app.getHttpServer())
      .get(path)
      .auth(outsider.providerToken, { type: 'bearer' })
      .expect(200);
    expect((other.body as { data: unknown[] }).data).toEqual([]);
    await request(booking.app.getHttpServer())
      .post(`/api/me/provider/orders/${lateId}/cancel`)
      .auth(f.providerToken, { type: 'bearer' })
      .send({ reason: 'Thay đổi kế hoạch' })
      .expect(200);
    const refreshed = await request(booking.app.getHttpServer())
      .get(path)
      .auth(f.providerToken, { type: 'bearer' })
      .expect(200);
    expect(
      (refreshed.body as { data: { id: string }[] }).data.map((row) => row.id),
    ).toEqual([earlyId]);
  });

  it('accepts an address entered only for this order and snapshots recipient details', async () => {
    const f = await fixture();
    const inlineAddress = {
      label: 'Tại nhà bạn',
      addressLine: '123 Test Street, Hanoi',
      ...point,
      note: 'Tầng 2',
    };
    const body = {
      providerServiceId: f.service.id,
      bookingType: 'SCHEDULED',
      scheduledAt: scheduledAt(),
      inlineAddress,
      contactName: 'Nguyen Van A',
      contactPhone: '0912345678',
    };
    await quoteThenCreate(
      f.token,
      { ...body, customerAddressId: f.address.id },
      { expectedStatus: 400 },
    );
    const created = await quoteThenCreate(f.token, body, {
      expectedStatus: 201,
    });
    const id = (created.body as { data: { id: string } }).data.id;
    expect(
      await booking.prisma.customerAddress.count({
        where: { userId: f.customer.id },
      }),
    ).toBe(1);
    expect(
      await booking.prisma.serviceOrder.findUnique({ where: { id } }),
    ).toMatchObject({
      customerAddressId: null,
      contactName: body.contactName,
      contactPhone: body.contactPhone,
      addressLine: inlineAddress.addressLine,
    });
    await action(f.providerToken, id, 'accept').expect(200);
  });

  it('does not offer an ASAP provider after their live location disappears', async () => {
    const original = await fixture();
    const alternative = await fixture();
    await booking.prisma.providerService.create({
      data: {
        providerId: alternative.provider.id,
        serviceId: original.service.serviceId,
        sourceApplicationId: alternative.service.sourceApplicationId,
        priceAmount: 120000,
        durationMinutes: 60,
        status: 'ACTIVE',
      },
    });
    const first = await quoteThenCreate(
      original.token,
      {
        providerServiceId: original.service.id,
        customerAddressId: original.address.id,
        bookingType: 'ASAP',
      },
      { expectedStatus: 201 },
    );
    const sourceId = (first.body as { data: { id: string } }).data.id;
    await action(original.providerToken, sourceId, 'reject', {
      reason: 'Không thể nhận lịch hẹn này.',
    }).expect(200);
    locations.findNearby
      .mockResolvedValueOnce([
        { providerId: original.provider.id, distanceKm: 1 },
        { providerId: alternative.provider.id, distanceKm: 1 },
      ])
      .mockResolvedValueOnce([
        { providerId: original.provider.id, distanceKm: 1 },
      ]);
    const online = await request(booking.app.getHttpServer())
      .get(`/api/me/orders/${sourceId}/rematch-candidates`)
      .auth(original.token, { type: 'bearer' })
      .expect(200);
    expect(
      (
        online.body as { data: { candidates: { id: string }[] } }
      ).data.candidates.map((candidate) => candidate.id),
    ).toContain(alternative.provider.id);
    const offline = await request(booking.app.getHttpServer())
      .get(`/api/me/orders/${sourceId}/rematch-candidates`)
      .auth(original.token, { type: 'bearer' })
      .expect(200);
    expect(
      (offline.body as { data: { candidates: { id: string }[] } }).data
        .candidates,
    ).toEqual([]);
  });
});
