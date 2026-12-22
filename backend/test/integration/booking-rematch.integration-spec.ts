import { randomUUID } from 'node:crypto';
import request from 'supertest';
import { BookingCalendarService } from '../../src/modules/orders/application/scheduling/booking-calendar.service';
import { ObservabilityMetrics } from '../../src/infrastructure/observability/observability-metrics.service';
import { setupBookingIntegration } from '../support/booking-test-app';

describe('booking HTTP + PostgreSQL — vouchers and rematching', () => {
  const booking = setupBookingIntegration('rematch');
  const { point, scheduledBody, fixture, quoteThenCreate, action } = booking;

  it('allows only one concurrent order to reserve a limited platform voucher and releases it on cancellation', async () => {
    const first = await fixture();
    const second = await fixture();
    const voucher = await booking.prisma.voucher.create({
      data: {
        code: `TEST${randomUUID().replace(/-/g, '').slice(0, 20).toUpperCase()}`,
        issuer: 'PLATFORM',
        discountType: 'FIXED_AMOUNT',
        value: 10000,
        startsAt: new Date(Date.now() - 3600000),
        endsAt: new Date(Date.now() + 86400000),
        usageLimit: 1,
        perCustomerLimit: 1,
      },
    });
    const prepared: { token: string; body: object; quoteToken: string }[] = [];
    for (const identity of [first, second]) {
      const body = { ...scheduledBody(identity), voucherCode: voucher.code };
      const quote = await request(booking.app.getHttpServer())
        .post('/api/orders/quote')
        .auth(identity.token, { type: 'bearer' })
        .send(body)
        .expect(200);
      prepared.push({
        token: identity.token,
        body,
        quoteToken: (quote.body as { data: { quoteToken: string } }).data
          .quoteToken,
      });
    }
    const results = await Promise.all(
      prepared.map((item) =>
        request(booking.app.getHttpServer())
          .post('/api/orders')
          .auth(item.token, { type: 'bearer' })
          .set('Idempotency-Key', randomUUID())
          .send({ ...item.body, quoteToken: item.quoteToken }),
      ),
    );
    expect(results.map((result) => result.status).sort()).toEqual([201, 409]);
    const winnerIndex = results.findIndex((result) => result.status === 201);
    const winner = winnerIndex === 0 ? first : second;
    const loser = winnerIndex === 0 ? second : first;
    const orderId = (results[winnerIndex].body as { data: { id: string } }).data
      .id;
    expect(
      await booking.prisma.voucherRedemption.count({
        where: { voucherId: voucher.id, status: 'RESERVED' },
      }),
    ).toBe(1);
    expect(
      await booking.prisma.serviceOrder.findUnique({ where: { id: orderId } }),
    ).toMatchObject({
      servicePriceAmount: 100000,
      discountAmount: 10000,
      totalAmount: 90000,
      platformFundedAmount: 10000,
      commissionAmount: 10000,
    });
    await request(booking.app.getHttpServer())
      .post(`/api/me/orders/${orderId}/cancel`)
      .auth(winner.token, { type: 'bearer' })
      .send({ reason: 'Đổi lịch thử nghiệm.' })
      .expect(200);
    expect(
      await booking.prisma.voucherRedemption.count({
        where: { voucherId: voucher.id, status: 'RELEASED' },
      }),
    ).toBe(1);
    await quoteThenCreate(
      loser.token,
      {
        ...scheduledBody(loser),
        voucherCode: voucher.code,
      },
      { expectedStatus: 201 },
    );
  });

  it('uses the discounted service price as the provider voucher commission base', async () => {
    const f = await fixture();
    const voucher = await booking.prisma.voucher.create({
      data: {
        code: `TEST${randomUUID().replace(/-/g, '').slice(0, 20).toUpperCase()}`,
        issuer: 'PROVIDER',
        providerId: f.provider.id,
        discountType: 'PERCENTAGE',
        value: 10,
        maxDiscountAmount: 20000,
        startsAt: new Date(Date.now() - 3600000),
        endsAt: new Date(Date.now() + 86400000),
        usageLimit: 10,
        perCustomerLimit: 1,
      },
    });
    const result = await quoteThenCreate(
      f.token,
      {
        ...scheduledBody(f),
        voucherCode: voucher.code,
      },
      { expectedStatus: 201 },
    );
    const orderId = (result.body as { data: { id: string } }).data.id;
    expect(
      await booking.prisma.serviceOrder.findUnique({ where: { id: orderId } }),
    ).toMatchObject({
      servicePriceAmount: 100000,
      discountAmount: 10000,
      totalAmount: 90000,
      providerFundedAmount: 10000,
      commissionAmount: 9000,
    });
    await action(f.providerToken, orderId, 'accept').expect(200);
    expect(
      await booking.prisma.walletHold.findUnique({ where: { orderId } }),
    ).toMatchObject({ amount: 9000, status: 'ACTIVE' });
  });

  it('rematches only to a new provider and permits one concurrent retry', async () => {
    const metrics = booking.app.get(ObservabilityMetrics);
    const selectedBefore = metrics.snapshot().events.rematch.selected;
    const original = await fixture();
    const alternative = await fixture();
    const replacement = await booking.prisma.providerService.create({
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
      scheduledBody(original),
      { expectedStatus: 201 },
    );
    const firstId = (first.body as { data: { id: string } }).data.id;
    await action(original.providerToken, firstId, 'reject', {
      reason: 'Không thể nhận lịch hẹn này.',
    }).expect(200);

    await request(booking.app.getHttpServer())
      .get(`/api/me/orders/${firstId}/rematch-candidates`)
      .auth(alternative.providerToken, { type: 'bearer' })
      .expect(404);
    const response = await request(booking.app.getHttpServer())
      .get(`/api/me/orders/${firstId}/rematch-candidates`)
      .auth(original.token, { type: 'bearer' })
      .expect(200);
    const rematch = (
      response.body as {
        data: {
          orderDraft: Record<string, unknown>;
          candidates: { id: string; service: { id: string } }[];
        };
      }
    ).data;
    expect(rematch.candidates.map((item) => item.id)).not.toContain(
      original.provider.id,
    );
    expect(rematch.candidates.map((item) => item.id)).toContain(
      alternative.provider.id,
    );
    expect(rematch.orderDraft).toMatchObject({
      bookingType: 'SCHEDULED',
      contactName: original.customer.fullName,
      inlineAddress: { addressLine: original.address.addressLine },
    });
    const voucher = await booking.prisma.voucher.create({
      data: {
        code: `TEST${randomUUID().replace(/-/g, '').slice(0, 20).toUpperCase()}`,
        issuer: 'PLATFORM',
        discountType: 'FIXED_AMOUNT',
        value: 10000,
        startsAt: new Date(Date.now() - 3600000),
        endsAt: new Date(Date.now() + 86400000),
        usageLimit: 1,
        perCustomerLimit: 1,
      },
    });
    const quote = await booking
      .quote(original.token, {
        ...rematch.orderDraft,
        providerServiceId: replacement.id,
        voucherCode: voucher.code,
      })
      .expect(200);
    const quoteData = quote.body as {
      data: {
        quoteToken: string;
        servicePriceAmount: number;
        travelFeeAmount: number;
      };
    };
    const quoteToken = quoteData.data.quoteToken;
    expect(quoteToken).toBeTruthy();
    expect(quoteData.data.servicePriceAmount).toBe(120000);
    await request(booking.app.getHttpServer())
      .post(`/api/me/orders/${firstId}/retry`)
      .auth(alternative.providerToken, { type: 'bearer' })
      .set('Idempotency-Key', randomUUID())
      .send({
        providerServiceId: replacement.id,
        quoteToken,
        voucherCode: voucher.code,
      })
      .expect(404);
    await booking.prisma.providerService.update({
      where: { id: replacement.id },
      data: { status: 'SUSPENDED' },
    });
    await request(booking.app.getHttpServer())
      .post(`/api/me/orders/${firstId}/retry`)
      .auth(original.token, { type: 'bearer' })
      .set('Idempotency-Key', randomUUID())
      .send({
        providerServiceId: replacement.id,
        quoteToken,
        voucherCode: voucher.code,
      })
      .expect(404);
    await booking.prisma.providerService.update({
      where: { id: replacement.id },
      data: { status: 'ACTIVE' },
    });
    const competing = await quoteThenCreate(
      alternative.token,
      {
        providerServiceId: replacement.id,
        customerAddressId: alternative.address.id,
        bookingType: 'SCHEDULED',
        scheduledAt: rematch.orderDraft.scheduledAt,
      },
      { expectedStatus: 201 },
    );
    const competingId = (competing.body as { data: { id: string } }).data.id;
    await request(booking.app.getHttpServer())
      .post(`/api/me/orders/${firstId}/retry`)
      .auth(original.token, { type: 'bearer' })
      .set('Idempotency-Key', randomUUID())
      .send({
        providerServiceId: replacement.id,
        quoteToken,
        voucherCode: voucher.code,
      })
      .expect(409);
    await request(booking.app.getHttpServer())
      .post(`/api/me/orders/${competingId}/cancel`)
      .auth(alternative.token, { type: 'bearer' })
      .send({ reason: 'Giải phóng lịch thử nghiệm.' })
      .expect(200);
    const sendRetry = (key: string) =>
      request(booking.app.getHttpServer())
        .post(`/api/me/orders/${firstId}/retry`)
        .auth(original.token, { type: 'bearer' })
        .set('Idempotency-Key', key)
        .send({
          providerServiceId: replacement.id,
          quoteToken,
          voucherCode: voucher.code,
        });
    const firstKey = randomUUID();
    const secondKey = randomUUID();
    const [one, two] = await Promise.all([
      sendRetry(firstKey),
      sendRetry(secondKey),
    ]);
    expect([one.status, two.status].sort()).toEqual([201, 409]);
    const newId = (
      (one.status === 201 ? one : two).body as { data: { id: string } }
    ).data.id;
    const repeated = await sendRetry(one.status === 201 ? firstKey : secondKey);
    expect(repeated.status).toBe(201);
    expect((repeated.body as { data: { id: string } }).data.id).toBe(newId);
    expect(metrics.snapshot().events.rematch.selected - selectedBefore).toBe(1);
    const orders = await booking.prisma.serviceOrder.findMany({
      where: {
        bookingGroupId: (first.body as { data: { bookingGroupId: string } })
          .data.bookingGroupId,
      },
      orderBy: { bookingAttempt: 'asc' },
    });
    expect(orders.map((order) => order.id)).toEqual([firstId, newId]);
    expect(orders.map((order) => order.bookingAttempt)).toEqual([1, 2]);
    expect(orders[1]).toMatchObject({
      providerId: alternative.provider.id,
      servicePriceAmount: 120000,
      discountAmount: 10000,
      voucherCode: voucher.code,
      addressLine: original.address.addressLine,
      status: 'PENDING_PROVIDER',
    });
    expect(
      await booking.prisma.providerCalendarBlock.findUnique({
        where: { orderId: newId },
      }),
    ).toMatchObject({ providerId: alternative.provider.id });
    expect(
      await booking.prisma.walletHold.findUnique({ where: { orderId: newId } }),
    ).toBeNull();
    expect(
      await booking.prisma.voucherRedemption.count({
        where: { voucherId: voucher.id, orderId: newId, status: 'RESERVED' },
      }),
    ).toBe(1);
    await request(booking.app.getHttpServer())
      .get(`/api/me/orders/${firstId}/rematch-candidates`)
      .auth(original.token, { type: 'bearer' })
      .expect(409);
    await action(alternative.providerToken, newId, 'reject', {
      reason: 'Không thể nhận lịch hẹn này.',
    }).expect(200);
    expect(
      await booking.prisma.providerCalendarBlock.findUnique({
        where: { orderId: newId },
      }),
    ).toMatchObject({ active: false });
    expect(
      await booking.prisma.voucherRedemption.count({
        where: { voucherId: voucher.id, orderId: newId, status: 'RELEASED' },
      }),
    ).toBe(1);
    const third = await fixture();
    await booking.prisma.providerProfile.update({
      where: { id: third.provider.id },
      data: { serviceAreaLatitude: point.latitude + 0.03 },
    });
    const thirdService = await booking.prisma.providerService.create({
      data: {
        providerId: third.provider.id,
        serviceId: original.service.serviceId,
        sourceApplicationId: third.service.sourceApplicationId,
        priceAmount: 130000,
        durationMinutes: 60,
        status: 'ACTIVE',
      },
    });
    const thirdAttempt = await request(booking.app.getHttpServer())
      .get(`/api/me/orders/${newId}/rematch-candidates`)
      .auth(original.token, { type: 'bearer' })
      .expect(200);
    const thirdData = (
      thirdAttempt.body as {
        data: {
          orderDraft: Record<string, unknown>;
          candidates: { id: string }[];
        };
      }
    ).data;
    const remainingIds = thirdData.candidates.map((item) => item.id);
    expect(remainingIds).not.toContain(original.provider.id);
    expect(remainingIds).not.toContain(alternative.provider.id);
    expect(remainingIds).toContain(third.provider.id);
    const thirdQuote = await booking
      .quote(original.token, {
        ...thirdData.orderDraft,
        providerServiceId: thirdService.id,
      })
      .expect(200);
    const thirdQuoteData = thirdQuote.body as {
      data: {
        quoteToken: string;
        servicePriceAmount: number;
        travelFeeAmount: number;
      };
    };
    const thirdQuoteToken = thirdQuoteData.data.quoteToken;
    expect(thirdQuoteData.data.servicePriceAmount).toBe(130000);
    expect(thirdQuoteData.data.travelFeeAmount).toBeGreaterThan(
      quoteData.data.travelFeeAmount,
    );
    const thirdOrder = await request(booking.app.getHttpServer())
      .post(`/api/me/orders/${newId}/retry`)
      .auth(original.token, { type: 'bearer' })
      .set('Idempotency-Key', randomUUID())
      .send({ providerServiceId: thirdService.id, quoteToken: thirdQuoteToken })
      .expect(201);
    const thirdOrderId = (thirdOrder.body as { data: { id: string } }).data.id;
    await action(third.providerToken, thirdOrderId, 'accept').expect(200);
    expect(
      await booking.prisma.walletHold.findUnique({
        where: { orderId: thirdOrderId },
      }),
    ).toMatchObject({
      status: 'ACTIVE',
    });
  });

  it('retries an expired request with the original snapshot and rejects invalid targets', async () => {
    const original = await fixture();
    const alternative = await fixture();
    const replacement = await booking.prisma.providerService.create({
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
        ...scheduledBody(original),
        contactName: 'Khách nhận dịch vụ',
        contactPhone: '0912345678',
        customerNote: 'Gọi trước khi đến.',
      },
      { expectedStatus: 201 },
    );
    const sourceId = (first.body as { data: { id: string } }).data.id;
    await request(booking.app.getHttpServer())
      .get(`/api/me/orders/${sourceId}/rematch-candidates`)
      .auth(original.token, { type: 'bearer' })
      .expect(409);
    await booking.prisma.serviceOrder.update({
      where: { id: sourceId },
      data: { providerResponseDeadlineAt: new Date(Date.now() - 1000) },
    });
    await booking.prisma.$transaction((tx) =>
      booking.app
        .get(BookingCalendarService)
        .releaseExpired(tx, original.provider.id, new Date()),
    );
    const response = await request(booking.app.getHttpServer())
      .get(`/api/me/orders/${sourceId}/rematch-candidates`)
      .auth(original.token, { type: 'bearer' })
      .expect(200);
    const draft = (
      response.body as { data: { orderDraft: Record<string, unknown> } }
    ).data.orderDraft;
    const quoteFor = async (providerServiceId: string) => {
      const quote = await request(booking.app.getHttpServer())
        .post('/api/orders/quote')
        .auth(original.token, { type: 'bearer' })
        .send({
          providerServiceId,
          bookingType: draft.bookingType,
          scheduledAt: draft.scheduledAt,
          inlineAddress: draft.inlineAddress,
        })
        .expect(200);
      return (quote.body as { data: { quoteToken: string } }).data.quoteToken;
    };
    // Valid quotes do not authorize changing the original need or retrying a tried provider.
    for (const providerServiceId of [
      original.service.id,
      alternative.service.id,
    ]) {
      await request(booking.app.getHttpServer())
        .post(`/api/me/orders/${sourceId}/retry`)
        .auth(original.token, { type: 'bearer' })
        .set('Idempotency-Key', randomUUID())
        .send({
          providerServiceId,
          quoteToken: await quoteFor(providerServiceId),
        })
        .expect(409);
    }
    const quoteToken = await quoteFor(replacement.id);
    await request(booking.app.getHttpServer())
      .post(`/api/me/orders/${sourceId}/retry`)
      .auth(original.token, { type: 'bearer' })
      .send({ providerServiceId: replacement.id, quoteToken })
      .expect(400);
    await request(booking.app.getHttpServer())
      .post(`/api/me/orders/${sourceId}/retry`)
      .auth(original.token, { type: 'bearer' })
      .set('Idempotency-Key', randomUUID())
      .send({
        providerServiceId: replacement.id,
        quoteToken,
        contactPhone: '0988888888',
      })
      .expect(400);
    const retry = await request(booking.app.getHttpServer())
      .post(`/api/me/orders/${sourceId}/retry`)
      .auth(original.token, { type: 'bearer' })
      .set('Idempotency-Key', randomUUID())
      .send({ providerServiceId: replacement.id, quoteToken })
      .expect(201);
    const retryId = (retry.body as { data: { id: string } }).data.id;
    expect(
      await booking.prisma.serviceOrder.findUnique({ where: { id: sourceId } }),
    ).toMatchObject({ status: 'EXPIRED' });
    expect(
      await booking.prisma.serviceOrder.findUnique({ where: { id: retryId } }),
    ).toMatchObject({
      status: 'PENDING_PROVIDER',
      bookingAttempt: 2,
      contactName: 'Khách nhận dịch vụ',
      contactPhone: '0912345678',
      customerNote: 'Gọi trước khi đến.',
      addressLine: original.address.addressLine,
    });
    const metrics = booking.app.get(ObservabilityMetrics);
    const acceptedBefore = metrics.snapshot().events.rematch.accepted;
    const accepted = await Promise.all([
      action(alternative.providerToken, retryId, 'accept'),
      action(alternative.providerToken, retryId, 'accept'),
    ]);
    expect(accepted.map((result) => result.status).sort()).toEqual([200, 409]);
    expect(metrics.snapshot().events.rematch.accepted - acceptedBefore).toBe(1);
  });
});
