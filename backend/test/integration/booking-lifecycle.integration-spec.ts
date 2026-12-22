import { randomUUID } from 'node:crypto';
import request from 'supertest';
import { OrderPaymentDisputeService } from '../../src/modules/orders/application/payments/order-payment-dispute.service';
import { MaintenanceService } from '../../src/infrastructure/maintenance/maintenance.service';
import { OrderCancellationService } from '../../src/modules/orders/application/cancellation/order-cancellation.service';
import { setupBookingIntegration } from '../support/booking-test-app';

describe('booking HTTP + PostgreSQL — fulfilment, payment and cancellation', () => {
  const booking = setupBookingIntegration('lifecycle');
  const {
    point,
    scheduledBody,
    fixture,
    quoteThenCreate,
    action,
    arrive,
    uploadEvidence,
  } = booking;

  it('retains snapshots, holds funds once, and releases them on provider cancellation', async () => {
    const f = await fixture();
    const created = await quoteThenCreate(f.token, scheduledBody(f), {
      expectedStatus: 201,
    });
    const id = (created.body as { data: { id: string } }).data.id;
    await booking.prisma.customerAddress.delete({
      where: { id: f.address.id },
    });
    await booking.prisma.providerService.update({
      where: { id: f.service.id },
      data: { priceAmount: 200000, durationMinutes: 120 },
    });
    const results = await Promise.all([
      action(f.providerToken, id, 'accept'),
      action(f.providerToken, id, 'accept'),
    ]);
    expect(results.map((r) => r.status).sort()).toEqual([200, 409]);
    expect(
      await booking.prisma.walletHold.count({ where: { orderId: id } }),
    ).toBe(1);
    expect(
      await booking.prisma.providerWallet.findUnique({
        where: { providerId: f.provider.id },
      }),
    ).toMatchObject({ heldAmount: 10000, balanceAmount: 1000000 });
    expect(
      await booking.prisma.serviceOrder.findUnique({ where: { id } }),
    ).toMatchObject({ servicePriceAmount: 100000, durationMinutes: 60 });
    await action(f.providerToken, id, 'en-route').expect(409);
    await action(f.providerToken, id, 'cancel', {
      reason: 'Cannot serve',
    }).expect(200);
    expect(
      await booking.prisma.providerCalendarBlock.findUnique({
        where: { orderId: id },
      }),
    ).toMatchObject({ active: false });
    expect(
      await booking.prisma.providerWallet.findUnique({
        where: { providerId: f.provider.id },
      }),
    ).toMatchObject({ heldAmount: 0, balanceAmount: 1000000 });
  });

  it('allows ASAP before a distant scheduled appointment and completes cash settlement once', async () => {
    const f = await fixture();
    const scheduled = await quoteThenCreate(f.token, scheduledBody(f), {
      expectedStatus: 201,
    });
    await action(
      f.providerToken,
      (scheduled.body as { data: { id: string } }).data.id,
      'accept',
    ).expect(200);
    const immediate = await quoteThenCreate(
      f.token,
      {
        ...scheduledBody(f),
        bookingType: 'ASAP',
        scheduledAt: undefined,
      },
      { expectedStatus: 201 },
    );
    const id = (immediate.body as { data: { id: string } }).data.id;
    await action(f.providerToken, id, 'accept').expect(200);
    await action(f.providerToken, id, 'en-route').expect(200);
    await booking.prisma.orderEvidence.create({
      data: {
        orderId: id,
        type: 'ARRIVAL',
        publicId: `test/${randomUUID()}`,
        fileFormat: 'jpg',
        latitude: point.latitude,
        longitude: point.longitude,
      },
    });
    await arrive(f.providerToken, id).expect(200);
    await booking.prisma.orderEvidence.create({
      data: {
        orderId: id,
        type: 'BEFORE_WORK',
        publicId: `test/${randomUUID()}`,
        fileFormat: 'jpg',
      },
    });
    await action(f.providerToken, id, 'start').expect(200);
    await booking.prisma.orderEvidence.create({
      data: {
        orderId: id,
        type: 'AFTER_WORK',
        publicId: `test/${randomUUID()}`,
        fileFormat: 'jpg',
      },
    });
    await action(f.providerToken, id, 'complete', {
      cashReceived: false,
    }).expect(400);
    const results = await Promise.all([
      action(f.providerToken, id, 'complete', { cashReceived: true }),
      action(f.providerToken, id, 'complete', { cashReceived: true }),
    ]);
    expect(results.map((r) => r.status).sort()).toEqual([200, 409]);
    expect(
      await booking.prisma.walletTransaction.count({
        where: { orderId: id, type: 'COMMISSION' },
      }),
    ).toBe(1);
  });

  it('adds a customer-approved service once and settles the extended wallet hold', async () => {
    const f = await fixture();
    const catalogId = randomUUID();
    const catalog = await booking.prisma.service.create({
      data: {
        categoryId: (
          await booking.prisma.service.findUniqueOrThrow({
            where: { id: f.service.serviceId },
          })
        ).categoryId,
        code: `ADDON_${catalogId.replace(/-/g, '').slice(0, 20).toUpperCase()}`,
        name: 'Nhuộm tóc',
        normalizedName: catalogId,
        slug: catalogId,
        status: 'ACTIVE',
        minPriceAmount: 10000,
        maxPriceAmount: 1000000,
        defaultDurationMinutes: 30,
      },
    });
    const extra = await booking.prisma.providerService.create({
      data: {
        providerId: f.provider.id,
        serviceId: catalog.id,
        sourceApplicationId: f.provider.sourceApplicationId,
        priceAmount: 80000,
        durationMinutes: 30,
        status: 'ACTIVE',
      },
    });
    const created = await quoteThenCreate(
      f.token,
      {
        providerServiceId: f.service.id,
        customerAddressId: f.address.id,
        bookingType: 'ASAP',
      },
      { expectedStatus: 201 },
    );
    const orderId = (created.body as { data: { id: string } }).data.id;
    await action(f.providerToken, orderId, 'accept').expect(200);
    await action(f.providerToken, orderId, 'en-route').expect(200);
    await booking.prisma.orderEvidence.create({
      data: {
        orderId,
        type: 'ARRIVAL',
        publicId: `test/${randomUUID()}`,
        fileFormat: 'jpg',
        latitude: point.latitude,
        longitude: point.longitude,
      },
    });
    await arrive(f.providerToken, orderId).expect(200);
    await booking.prisma.orderEvidence.create({
      data: {
        orderId,
        type: 'BEFORE_WORK',
        publicId: `test/${randomUUID()}`,
        fileFormat: 'jpg',
      },
    });
    await action(f.providerToken, orderId, 'start').expect(200);

    const key = randomUUID();
    const propose = () =>
      request(booking.app.getHttpServer())
        .post(`/api/me/provider/orders/${orderId}/add-ons`)
        .auth(f.providerToken, { type: 'bearer' })
        .set('Idempotency-Key', key)
        .send({ providerServiceId: extra.id, note: 'Khách muốn thêm màu nâu' });
    const proposal = await propose().expect(201);
    const addOnId = (proposal.body as { data: { id: string } }).data.id;
    await propose().expect(201);
    expect(await booking.prisma.orderAddOn.count({ where: { orderId } })).toBe(
      1,
    );
    await action(f.providerToken, orderId, 'complete', {
      cashReceived: true,
    }).expect(409);

    const stranger = await fixture();
    await request(booking.app.getHttpServer())
      .post(`/api/me/orders/${orderId}/add-ons/${addOnId}/decision`)
      .auth(stranger.token, { type: 'bearer' })
      .send({ approve: true })
      .expect(404);
    await booking.prisma.providerService.update({
      where: { id: extra.id },
      data: { priceAmount: 90000 },
    });
    await request(booking.app.getHttpServer())
      .post(`/api/me/orders/${orderId}/add-ons/${addOnId}/decision`)
      .auth(f.token, { type: 'bearer' })
      .send({ approve: true })
      .expect(409);
    await booking.prisma.providerService.update({
      where: { id: extra.id },
      data: { priceAmount: 80000 },
    });
    await booking.prisma.providerWallet.update({
      where: { providerId: f.provider.id },
      data: { balanceAmount: 17000 },
    });
    await request(booking.app.getHttpServer())
      .post(`/api/me/orders/${orderId}/add-ons/${addOnId}/decision`)
      .auth(f.token, { type: 'bearer' })
      .send({ approve: true })
      .expect(409);
    expect(
      (
        await booking.prisma.serviceOrder.findUniqueOrThrow({
          where: { id: orderId },
        })
      ).totalAmount,
    ).toBe(100000);
    await booking.prisma.providerWallet.update({
      where: { providerId: f.provider.id },
      data: { balanceAmount: 1000000 },
    });
    const approved = await request(booking.app.getHttpServer())
      .post(`/api/me/orders/${orderId}/add-ons/${addOnId}/decision`)
      .auth(f.token, { type: 'bearer' })
      .send({ approve: true })
      .expect(200);
    expect(
      (
        approved.body as {
          data: { addOn: { status: string }; order: { totalAmount: number } };
        }
      ).data,
    ).toMatchObject({
      addOn: { status: 'ACCEPTED' },
      order: { totalAmount: 180000 },
    });
    const repeatedApproval = await request(booking.app.getHttpServer())
      .post(`/api/me/orders/${orderId}/add-ons/${addOnId}/decision`)
      .auth(f.token, { type: 'bearer' })
      .send({ approve: true })
      .expect(200);
    expect(repeatedApproval.body).toMatchObject({
      data: { addOn: { status: 'ACCEPTED' }, order: { totalAmount: 180000 } },
    });
    expect(
      await booking.prisma.walletHold.findUnique({ where: { orderId } }),
    ).toMatchObject({ amount: 18000, status: 'ACTIVE' });
    expect(
      await booking.prisma.walletTransaction.count({
        where: { orderId, type: 'HOLD' },
      }),
    ).toBe(2);
    await booking.prisma.orderEvidence.create({
      data: {
        orderId,
        type: 'AFTER_WORK',
        publicId: `test/${randomUUID()}`,
        fileFormat: 'jpg',
      },
    });
    await action(f.providerToken, orderId, 'complete', {
      cashReceived: true,
    }).expect(200);
    expect(
      await booking.prisma.walletHold.findUnique({ where: { orderId } }),
    ).toMatchObject({ amount: 18000, status: 'CAPTURED' });
  });

  it('serializes accept versus customer cancellation without orphaned holds', async () => {
    const f = await fixture();
    const created = await quoteThenCreate(f.token, scheduledBody(f), {
      expectedStatus: 201,
    });
    const id = (created.body as { data: { id: string } }).data.id;
    const [accepted, cancelled] = await Promise.all([
      action(f.providerToken, id, 'accept'),
      request(booking.app.getHttpServer())
        .post(`/api/me/orders/${id}/cancel`)
        .auth(f.token, { type: 'bearer' })
        .send({ reason: 'Changed plans' }),
    ]);
    expect([200, 409]).toContain(accepted.status);
    expect(cancelled.status).toBe(200);
    expect(
      await booking.prisma.serviceOrder.findUnique({ where: { id } }),
    ).toMatchObject({ status: 'CANCELLED' });
    expect(
      await booking.prisma.providerWallet.findUnique({
        where: { providerId: f.provider.id },
      }),
    ).toMatchObject({ heldAmount: 0, balanceAmount: 1000000 });
    expect(
      await booking.prisma.walletHold.count({
        where: { orderId: id, status: 'ACTIVE' },
      }),
    ).toBe(0);
    expect(
      await booking.prisma.providerCalendarBlock.findUnique({
        where: { orderId: id },
      }),
    ).toMatchObject({ active: false });
  });

  it('allows arrival without a photo but rejects stale and distant GPS', async () => {
    const f = await fixture();
    const created = await quoteThenCreate(
      f.token,
      {
        providerServiceId: f.service.id,
        customerAddressId: f.address.id,
        bookingType: 'ASAP',
      },
      { expectedStatus: 201 },
    );
    const id = (created.body as { data: { id: string } }).data.id;
    await action(f.providerToken, id, 'accept').expect(200);
    await action(f.providerToken, id, 'en-route').expect(200);
    await action(f.providerToken, id, 'arrive').expect(400);
    await arrive(f.providerToken, id, { accuracyMeters: 101 }).expect(400);
    await arrive(f.providerToken, id, {
      capturedAt: new Date(Date.now() - 31_000).toISOString(),
    }).expect(409);
    await arrive(f.providerToken, id, {
      latitude: point.latitude + 0.1,
    }).expect(409);
    await arrive(f.providerToken, id).expect(200);
    const order = await booking.prisma.serviceOrder.findUniqueOrThrow({
      where: { id },
    });
    expect(order.arrivalDistanceMeters).toBe(0);
    expect(order.arrivalAccuracyMeters).toBe(15);
    expect(
      await booking.prisma.orderEvidence.count({ where: { orderId: id } }),
    ).toBe(0);
    await action(f.providerToken, id, 'start').expect(409);
  });

  it('requires private stage evidence, protects access, and allows one completed-order review', async () => {
    const f = await fixture();
    const stranger = await fixture();
    const created = await quoteThenCreate(
      f.token,
      {
        providerServiceId: f.service.id,
        customerAddressId: f.address.id,
        bookingType: 'ASAP',
      },
      { expectedStatus: 201 },
    );
    const id = (created.body as { data: { id: string } }).data.id;
    await action(f.providerToken, id, 'accept').expect(200);
    await action(f.providerToken, id, 'en-route').expect(200);
    await arrive(f.providerToken, id, {
      latitude: point.latitude + 0.1,
    }).expect(409);
    await uploadEvidence(stranger.providerToken, id, 'ARRIVAL').expect(404);
    await request(booking.app.getHttpServer())
      .post(`/api/me/provider/orders/${id}/evidence/ARRIVAL`)
      .auth(f.providerToken, { type: 'bearer' })
      .query({ latitude: point.latitude + 0.1, longitude: point.longitude })
      .attach(
        'file',
        Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
        'photo.png',
      )
      .expect(409);
    const arrival = await uploadEvidence(f.providerToken, id, 'ARRIVAL').expect(
      201,
    );
    const evidenceId = (arrival.body as { data: { id: string } }).data.id;
    await request(booking.app.getHttpServer())
      .get(`/api/orders/${id}/evidence/${evidenceId}`)
      .auth(stranger.token, { type: 'bearer' })
      .expect(404);
    await request(booking.app.getHttpServer())
      .get(`/api/orders/${id}/evidence/${evidenceId}`)
      .auth(f.token, { type: 'bearer' })
      .expect(200);
    await arrive(f.providerToken, id).expect(200);
    await action(f.providerToken, id, 'start').expect(409);
    await uploadEvidence(f.providerToken, id, 'BEFORE_WORK').expect(201);
    await action(f.providerToken, id, 'start').expect(200);
    await action(f.providerToken, id, 'complete', {
      cashReceived: true,
    }).expect(409);
    await uploadEvidence(f.providerToken, id, 'AFTER_WORK').expect(201);
    await action(f.providerToken, id, 'complete', {
      cashReceived: true,
    }).expect(200);
    const reviewPath = `/api/me/orders/${id}/review`;
    await request(booking.app.getHttpServer())
      .post(reviewPath)
      .auth(stranger.token, { type: 'bearer' })
      .send({ rating: 5 })
      .expect(404);
    await request(booking.app.getHttpServer())
      .post(reviewPath)
      .auth(f.token, { type: 'bearer' })
      .send({ rating: 6 })
      .expect(400);
    await request(booking.app.getHttpServer())
      .post(reviewPath)
      .auth(f.token, { type: 'bearer' })
      .send({ rating: 5, comment: 'Rất tốt' })
      .expect(201);
    await request(booking.app.getHttpServer())
      .post(reviewPath)
      .auth(f.token, { type: 'bearer' })
      .send({ rating: 5 })
      .expect(409);
    const publicReviews = await request(booking.app.getHttpServer())
      .get(`/api/providers/${f.provider.id}/reviews`)
      .expect(200);
    expect((publicReviews.body as { data: { count: number } }).data.count).toBe(
      1,
    );
    const inbox = await request(booking.app.getHttpServer())
      .get('/api/me/notifications')
      .auth(f.token, { type: 'bearer' })
      .expect(200);
    expect(
      (inbox.body as { data: { event: string }[] }).data.map(
        (item) => item.event,
      ),
    ).toContain('ORDER_COMPLETED');
  });

  it('keeps commission held during a cash dispute and captures it only after staff confirms payment', async () => {
    const f = await fixture();
    const outsider = await fixture();
    const created = await quoteThenCreate(
      f.token,
      {
        providerServiceId: f.service.id,
        customerAddressId: f.address.id,
        bookingType: 'ASAP',
      },
      { expectedStatus: 201 },
    );
    const id = (created.body as { data: { id: string } }).data.id;
    await action(f.providerToken, id, 'accept').expect(200);
    await action(f.providerToken, id, 'en-route').expect(200);
    await arrive(f.providerToken, id).expect(200);
    await uploadEvidence(f.providerToken, id, 'BEFORE_WORK').expect(201);
    await action(f.providerToken, id, 'start').expect(200);
    await action(f.providerToken, id, 'payment-dispute', {
      reason: 'Khách chưa thanh toán đủ tiền mặt.',
    }).expect(409);
    await uploadEvidence(f.providerToken, id, 'AFTER_WORK').expect(201);
    await action(outsider.providerToken, id, 'payment-dispute', {
      reason: 'Khách chưa thanh toán đủ tiền mặt.',
    }).expect(404);
    await action(f.providerToken, id, 'payment-dispute', {
      reason: 'Khách chưa thanh toán đủ tiền mặt.',
    }).expect(200);
    await action(f.providerToken, id, 'payment-dispute', {
      reason: 'Khách chưa thanh toán đủ tiền mặt.',
    }).expect(409);

    const hold = await booking.prisma.walletHold.findUniqueOrThrow({
      where: { orderId: id },
    });
    const before = await booking.prisma.providerWallet.findUniqueOrThrow({
      where: { providerId: f.provider.id },
    });
    expect(hold.status).toBe('ACTIVE');
    expect(before.heldAmount).toBe(hold.amount);
    expect(
      await booking.prisma.providerCalendarBlock.findFirst({
        where: { orderId: id, active: true },
      }),
    ).toBeNull();
    const customerView = await request(booking.app.getHttpServer())
      .get(`/api/me/orders/${id}`)
      .auth(f.token, { type: 'bearer' })
      .expect(200);
    expect((customerView.body as { data: unknown }).data).toMatchObject({
      status: 'PAYMENT_DISPUTE',
      paymentDisputeReason: 'Khách chưa thanh toán đủ tiền mặt.',
    });
    expect((customerView.body as { data: unknown }).data).not.toHaveProperty(
      'commissionHold',
    );
    const providerView = await request(booking.app.getHttpServer())
      .get(`/api/me/provider/orders/${id}`)
      .auth(f.providerToken, { type: 'bearer' })
      .expect(200);
    expect(
      (providerView.body as { data: { commissionHold: unknown } }).data
        .commissionHold,
    ).toEqual({ amount: hold.amount, status: 'ACTIVE' });
    await request(booking.app.getHttpServer())
      .post(`/api/me/orders/${id}/review`)
      .auth(f.token, { type: 'bearer' })
      .send({ rating: 5 })
      .expect(409);

    const disputes = booking.app.get(OrderPaymentDisputeService);
    await disputes.decide(
      randomUUID(),
      id,
      {
        decision: 'CONFIRM_UNPAID',
        note: 'Đã đối chiếu và khách chưa thanh toán.',
      },
      {},
    );
    expect(
      await booking.prisma.walletHold.findUnique({ where: { orderId: id } }),
    ).toMatchObject({ status: 'ACTIVE' });
    expect(
      await booking.prisma.serviceOrder.findUnique({ where: { id } }),
    ).toMatchObject({ status: 'DISPUTED' });
    const disputeView = await request(booking.app.getHttpServer())
      .get(`/api/me/orders/${id}`)
      .auth(f.token, { type: 'bearer' })
      .expect(200);
    expect(
      (disputeView.body as { data: Record<string, unknown> }).data,
    ).not.toHaveProperty('paymentDisputeDecisionNote');
    await request(booking.app.getHttpServer())
      .post(`/api/me/orders/${id}/review`)
      .auth(f.token, { type: 'bearer' })
      .send({ rating: 5 })
      .expect(409);
    await disputes.decide(
      randomUUID(),
      id,
      {
        decision: 'CONFIRM_PAID',
        note: 'Khách đã thanh toán sau khi hỗ trợ.',
      },
      {},
    );
    const after = await booking.prisma.providerWallet.findUniqueOrThrow({
      where: { providerId: f.provider.id },
    });
    expect(after.heldAmount).toBe(0);
    expect(after.balanceAmount).toBe(before.balanceAmount - hold.amount);
    expect(
      await booking.prisma.walletHold.findUnique({ where: { orderId: id } }),
    ).toMatchObject({ status: 'CAPTURED' });
    const settledView = await request(booking.app.getHttpServer())
      .get(`/api/me/provider/orders/${id}`)
      .auth(f.providerToken, { type: 'bearer' })
      .expect(200);
    expect(
      (settledView.body as { data: { commissionHold: unknown } }).data
        .commissionHold,
    ).toEqual({ amount: hold.amount, status: 'CAPTURED' });
    await request(booking.app.getHttpServer())
      .post(`/api/me/orders/${id}/review`)
      .auth(f.token, { type: 'bearer' })
      .send({ rating: 5 })
      .expect(201);
    await expect(
      disputes.decide(
        randomUUID(),
        id,
        {
          decision: 'CONFIRM_PAID',
          note: 'Thử xác nhận lần nữa.',
        },
        {},
      ),
    ).rejects.toMatchObject({ status: 409 });
  });

  it('escalates a disputed provider cancellation without releasing the hold', async () => {
    const f = await fixture();
    const created = await quoteThenCreate(
      f.token,
      {
        providerServiceId: f.service.id,
        customerAddressId: f.address.id,
        bookingType: 'ASAP',
      },
      { expectedStatus: 201 },
    );
    const id = (created.body as { data: { id: string } }).data.id;
    await action(f.providerToken, id, 'accept').expect(200);
    await action(f.providerToken, id, 'en-route').expect(200);
    await uploadEvidence(f.providerToken, id, 'INCIDENT').expect(201);
    await action(f.providerToken, id, 'cancellation-request', {
      reason: 'TRANSPORT_ISSUE',
      detail: 'Xe bị hỏng trên đường di chuyển.',
    }).expect(200);
    await arrive(f.providerToken, id).expect(409);
    await request(booking.app.getHttpServer())
      .post(`/api/me/orders/${id}/cancellation/decision`)
      .auth(f.token, { type: 'bearer' })
      .send({ approve: false, note: 'Cần bộ phận hỗ trợ xem xét.' })
      .expect(200);
    expect(
      await booking.prisma.orderCancellationRequest.findUnique({
        where: { orderId: id },
      }),
    ).toMatchObject({ status: 'SUPPORT_REVIEW' });
    expect(
      await booking.prisma.walletHold.findUnique({ where: { orderId: id } }),
    ).toMatchObject({ status: 'ACTIVE' });
  });

  it('requires two spaced contact attempts before customer-unreachable cancellation', async () => {
    const f = await fixture();
    const created = await quoteThenCreate(
      f.token,
      {
        providerServiceId: f.service.id,
        customerAddressId: f.address.id,
        bookingType: 'ASAP',
      },
      { expectedStatus: 201 },
    );
    const id = (created.body as { data: { id: string } }).data.id;
    await action(f.providerToken, id, 'accept').expect(200);
    await action(f.providerToken, id, 'en-route').expect(200);
    await uploadEvidence(f.providerToken, id, 'ARRIVAL').expect(201);
    await arrive(f.providerToken, id).expect(200);
    const cancellation = {
      reason: 'CUSTOMER_UNREACHABLE',
      detail: 'Khách không nghe điện thoại ở địa chỉ hẹn.',
    };
    await action(
      f.providerToken,
      id,
      'cancellation-request',
      cancellation,
    ).expect(409);
    const first = await action(f.providerToken, id, 'contact-attempt').expect(
      200,
    );
    await booking.prisma.orderContactAttempt.update({
      where: { id: (first.body as { data: { id: string } }).data.id },
      data: { attemptedAt: new Date(Date.now() - 6 * 60_000) },
    });
    await action(f.providerToken, id, 'contact-attempt').expect(200);
    await action(
      f.providerToken,
      id,
      'cancellation-request',
      cancellation,
    ).expect(200);
    await request(booking.app.getHttpServer())
      .post(`/api/me/orders/${id}/cancellation/decision`)
      .auth(f.token, { type: 'bearer' })
      .send({ approve: true })
      .expect(200);
    expect(
      await booking.prisma.serviceOrder.findUnique({ where: { id } }),
    ).toMatchObject({ status: 'CANCELLED' });
    expect(
      await booking.prisma.walletHold.findUnique({ where: { orderId: id } }),
    ).toMatchObject({ status: 'RELEASED' });
  });

  it('lets support approve an escalated cancellation atomically', async () => {
    const f = await fixture();
    const created = await quoteThenCreate(
      f.token,
      {
        providerServiceId: f.service.id,
        customerAddressId: f.address.id,
        bookingType: 'ASAP',
      },
      { expectedStatus: 201 },
    );
    const id = (created.body as { data: { id: string } }).data.id;
    await action(f.providerToken, id, 'accept').expect(200);
    await action(f.providerToken, id, 'en-route').expect(200);
    await uploadEvidence(f.providerToken, id, 'INCIDENT').expect(201);
    await action(f.providerToken, id, 'cancellation-request', {
      reason: 'TRANSPORT_ISSUE',
      detail: 'Xe bị hỏng trên đường di chuyển.',
    }).expect(200);
    await request(booking.app.getHttpServer())
      .post(`/api/me/orders/${id}/cancellation/decision`)
      .auth(f.token, { type: 'bearer' })
      .send({ approve: false })
      .expect(200);
    const internal = await booking.prisma.internalAccount.create({
      data: {
        username: randomUUID(),
        normalizedUsername: randomUUID(),
        fullName: 'Support Test',
        status: 'ACTIVE',
      },
    });
    await booking.app
      .get(OrderCancellationService)
      .supportDecide(internal.id, id, { approve: true }, {});
    expect(
      await booking.prisma.serviceOrder.findUnique({ where: { id } }),
    ).toMatchObject({ status: 'CANCELLED' });
    expect(
      await booking.prisma.walletHold.findUnique({ where: { orderId: id } }),
    ).toMatchObject({ status: 'RELEASED' });
    expect(
      await booking.prisma.providerCalendarBlock.findUnique({
        where: { orderId: id },
      }),
    ).toMatchObject({ active: false });
  });

  it('escalates unanswered cancellation requests and notifies both parties', async () => {
    const f = await fixture();
    const created = await quoteThenCreate(
      f.token,
      {
        providerServiceId: f.service.id,
        customerAddressId: f.address.id,
        bookingType: 'ASAP',
      },
      { expectedStatus: 201 },
    );
    const id = (created.body as { data: { id: string } }).data.id;
    await action(f.providerToken, id, 'accept').expect(200);
    await action(f.providerToken, id, 'en-route').expect(200);
    await uploadEvidence(f.providerToken, id, 'INCIDENT').expect(201);
    await action(f.providerToken, id, 'cancellation-request', {
      reason: 'TRANSPORT_ISSUE',
      detail: 'Xe bị hỏng trên đường di chuyển.',
    }).expect(200);
    await booking.prisma.orderCancellationRequest.update({
      where: { orderId: id },
      data: { requestedAt: new Date(Date.now() - 31 * 60_000) },
    });
    await booking.app
      .get(MaintenanceService)
      .escalateStaleCancellationRequests();
    expect(
      await booking.prisma.orderCancellationRequest.findUnique({
        where: { orderId: id },
      }),
    ).toMatchObject({ status: 'SUPPORT_REVIEW' });
    expect(
      await booking.prisma.orderNotification.count({
        where: { orderId: id, event: 'CANCELLATION_ESCALATED' },
      }),
    ).toBe(2);
  });
});
