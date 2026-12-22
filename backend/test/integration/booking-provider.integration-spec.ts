import { randomUUID } from 'node:crypto';
import request from 'supertest';
import { ProviderDiscoveryService } from '../../src/modules/discovery/application/provider-discovery.service';
import { ScheduledProviderCandidatesService } from '../../src/modules/discovery/application/scheduled-provider-candidates.service';
import { setupBookingIntegration } from '../support/booking-test-app';

describe('booking HTTP + PostgreSQL — provider setup, discovery and guidance', () => {
  const booking = setupBookingIntegration('provider');
  const {
    point,
    scheduledAt,
    scheduledBody,
    fixture,
    quoteThenCreate,
    action,
  } = booking;

  it('manages provider service availability without bypassing pending orders or changing accepted snapshots', async () => {
    const f = await fixture();
    const outsider = await fixture();
    const path = `/api/me/provider/services/${f.service.id}`;
    await request(booking.app.getHttpServer())
      .get(path)
      .auth(outsider.providerToken, { type: 'bearer' })
      .expect(404);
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
    await request(booking.app.getHttpServer())
      .put(`${path}/availability`)
      .auth(f.providerToken, { type: 'bearer' })
      .send({ active: false })
      .expect(400);
    await action(f.providerToken, orderId, 'accept').expect(200);
    const paused = await request(booking.app.getHttpServer())
      .put(`${path}/availability`)
      .auth(f.providerToken, { type: 'bearer' })
      .send({ active: false })
      .expect(200);
    expect((paused.body as { data: { status: string } }).data.status).toBe(
      'INACTIVE',
    );
    expect(
      await booking.prisma.serviceOrder.findUnique({ where: { id: orderId } }),
    ).toMatchObject({ status: 'ACCEPTED', servicePriceAmount: 100000 });
    await booking.prisma.service.update({
      where: { id: f.service.serviceId },
      data: { minPriceAmount: 200000 },
    });
    const blocked = await request(booking.app.getHttpServer())
      .get(path)
      .auth(f.providerToken, { type: 'bearer' })
      .expect(200);
    expect(
      (blocked.body as { data: { blockerCode: string } }).data.blockerCode,
    ).toBe('PRICE_OUT_OF_RANGE');
    await request(booking.app.getHttpServer())
      .put(`${path}/availability`)
      .auth(f.providerToken, { type: 'bearer' })
      .send({ active: true })
      .expect(400);
    await booking.prisma.providerService.update({
      where: { id: f.service.id },
      data: { status: 'SUSPENDED' },
    });
    await request(booking.app.getHttpServer())
      .put(`${path}/availability`)
      .auth(f.providerToken, { type: 'bearer' })
      .send({ active: true })
      .expect(403);
  });

  it('manages provider service-change drafts, private documents and resubmission with owned targets only', async () => {
    const f = await fixture();
    const outsider = await fixture();
    const path = '/api/me/provider/service-change-requests';
    const authorized = (
      method: 'get' | 'post' | 'patch' | 'delete',
      url: string,
      token = f.providerToken,
    ) =>
      request(booking.app.getHttpServer())
        [method](url)
        .auth(token, { type: 'bearer' });
    const body = {
      type: 'UPDATE_OFFERING',
      providerServiceId: f.service.id,
      proposedPriceAmount: 150000,
      proposedDurationMinutes: 75,
    };
    await authorized('post', path)
      .send({ ...body, proposedPriceAmount: 9999 })
      .expect(400);
    await authorized('post', path, outsider.providerToken)
      .send(body)
      .expect(404);
    const concurrent = await Promise.all([
      authorized('post', path).send(body),
      authorized('post', path).send(body),
    ]);
    expect(concurrent.map((r) => r.status).sort()).toEqual([201, 409]);
    const id = (
      concurrent.find((r) => r.status === 201)!.body as { data: { id: string } }
    ).data.id;
    await authorized('get', `${path}/${id}`, outsider.providerToken).expect(
      404,
    );
    const png = Buffer.from(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a0j8AAAAASUVORK5CYII=',
      'base64',
    );
    const upload = await authorized(
      'post',
      `${path}/${id}/documents/PROFESSIONAL_CERTIFICATE`,
    )
      .attach('file', png, 'certificate.png')
      .expect(201);
    const doc = (upload.body as { data: { id: string; publicId?: unknown } })
      .data;
    expect(doc).not.toHaveProperty('publicId');
    await authorized(
      'get',
      `${path}/${id}/documents/${doc.id}/access`,
      outsider.providerToken,
    ).expect(404);
    const access = await authorized(
      'get',
      `${path}/${id}/documents/${doc.id}/access`,
    ).expect(200);
    expect(access.headers['cache-control']).toBe('no-store');
    await authorized('post', `${path}/${id}/submit`).expect(200);
    await authorized('patch', `${path}/${id}`)
      .send({ proposedPriceAmount: 160000 })
      .expect(409);
    await authorized('post', `${path}/${id}/documents/PORTFOLIO`)
      .attach('file', png, 'work.png')
      .expect(409);
    await booking.prisma.providerServiceChangeRequest.update({
      where: { id },
      data: {
        status: 'NEEDS_CHANGES',
        reviewNote: 'Bổ sung thông tin chuyên môn.',
      },
    });
    const edited = await authorized('patch', `${path}/${id}`)
      .send({
        proposedPriceAmount: 160000,
        proposedDurationMinutes: null,
        proposedDescription: null,
      })
      .expect(200);
    expect((edited.body as { data: unknown }).data).toMatchObject({
      status: 'DRAFT',
      reviewNote: null,
      proposedPriceAmount: 160000,
    });
    await authorized('delete', `${path}/${id}/documents/${doc.id}`).expect(200);
    await authorized('post', `${path}/${id}/submit`).expect(200);
    await authorized('post', `${path}/${id}/withdraw`).expect(200);
    await authorized('post', `${path}/${id}/submit`).expect(409);
    const category = await booking.prisma.service.findUniqueOrThrow({
      where: { id: f.service.serviceId },
      select: { categoryId: true },
    });
    await authorized('post', path)
      .send({
        type: 'ADD_EXISTING_SERVICE',
        serviceId: outsider.service.serviceId,
        proposedPriceAmount: 120000,
      })
      .expect(201);
    await authorized('post', path)
      .send({
        type: 'PROPOSE_NEW_SERVICE',
        categoryId: category.categoryId,
        name: `New ${randomUUID()}`,
        proposedPriceAmount: 150000,
      })
      .expect(201);
    const page = await authorized(
      'get',
      `${path}?status=DRAFT&page=1&limit=1`,
    ).expect(200);
    expect(
      (page.body as { meta: { total: number; totalPages: number } }).meta,
    ).toMatchObject({ total: 2, totalPages: 2 });
    expect(
      await booking.prisma.providerService.findUnique({
        where: { id: f.service.id },
      }),
    ).toMatchObject({ priceAmount: 100000, durationMinutes: 60 });
  });

  it('stores guidance progress only for the authenticated user and validates writes', async () => {
    const f = await fixture();
    const path = '/api/me/guidance/customer_home';
    await request(booking.app.getHttpServer())
      .put(path)
      .send({ version: 1, stepIndex: 0, status: 'STARTED' })
      .expect(401);
    await request(booking.app.getHttpServer())
      .put(path)
      .auth(f.token, { type: 'bearer' })
      .send({
        version: 1,
        stepIndex: 2,
        status: 'COMPLETED',
        userId: f.owner.id,
      })
      .expect(400);
    await request(booking.app.getHttpServer())
      .put('/api/me/guidance/unknown')
      .auth(f.token, { type: 'bearer' })
      .send({ version: 1, stepIndex: 0, status: 'STARTED' })
      .expect(400);
    await request(booking.app.getHttpServer())
      .put(path)
      .auth(f.token, { type: 'bearer' })
      .send({ version: 1, stepIndex: 2, status: 'COMPLETED' })
      .expect(200);
    await request(booking.app.getHttpServer())
      .put(path)
      .auth(f.token, { type: 'bearer' })
      .send({ version: 1, stepIndex: 0, status: 'STARTED' })
      .expect(200);
    const own = await request(booking.app.getHttpServer())
      .get('/api/me/guidance')
      .auth(f.token, { type: 'bearer' })
      .expect(200);
    expect(
      (own.body as { data: { status: string; userId?: string }[] }).data,
    ).toEqual([expect.objectContaining({ status: 'COMPLETED' })]);
    expect(
      (own.body as { data: { userId?: string }[] }).data[0],
    ).not.toHaveProperty('userId');
    const other = await request(booking.app.getHttpServer())
      .get('/api/me/guidance')
      .auth(f.providerToken, { type: 'bearer' })
      .expect(200);
    expect((other.body as { data: unknown[] }).data).toEqual([]);
  });

  it('finds a scheduled provider after the owner updates the fixed service area', async () => {
    const f = await fixture();
    await booking.prisma.providerProfile.update({
      where: { id: f.provider.id },
      data: { serviceAreaLatitude: point.latitude + 1 },
    });
    const candidates = booking.app.get(ScheduledProviderCandidatesService);
    expect(
      await candidates.find(
        f.service.serviceId,
        point.latitude,
        point.longitude,
        30,
      ),
    ).toHaveLength(0);
    const area = {
      serviceAreaName: 'Khu vực thử nghiệm',
      serviceAreaLatitude: point.latitude,
      serviceAreaLongitude: point.longitude,
      serviceRadiusKm: 5,
    };
    const save = () =>
      request(booking.app.getHttpServer())
        .patch('/api/me/provider/setup/service-area')
        .auth(f.providerToken, { type: 'bearer' });
    await save()
      .send({ ...area, workingHours: [] })
      .expect(400);
    await save()
      .send({ ...area, serviceAreaLatitude: 100 })
      .expect(400);
    await save().send(area).expect(200);
    expect(
      await candidates.find(
        f.service.serviceId,
        point.latitude,
        point.longitude,
        30,
      ),
    ).toHaveLength(1);
    expect(
      await booking.prisma.providerWorkingHour.count({
        where: { providerId: f.provider.id },
      }),
    ).toBe(7);
    await quoteThenCreate(f.token, scheduledBody(f), { expectedStatus: 201 });
    await booking.prisma.providerProfile.update({
      where: { id: f.provider.id },
      data: { status: 'SUSPENDED' },
    });
    await save().send(area).expect(403);
  });

  it('scheduled discovery works offline with each provider radius and shared calendar checks', async () => {
    const f = await fixture();
    const result = await booking.app
      .get(ProviderDiscoveryService)
      .search(f.customer.id, {
        serviceId: f.service.serviceId,
        customerAddressId: f.address.id,
        bookingType: 'SCHEDULED',
        scheduledAt: scheduledAt(),
      });
    expect(result.data).toEqual(
      expect.arrayContaining([
        expect.objectContaining({ id: f.provider.id, available: true }),
      ]),
    );
    await quoteThenCreate(f.token, scheduledBody(f), { expectedStatus: 201 });
    const second = await booking.app
      .get(ProviderDiscoveryService)
      .search(f.customer.id, {
        serviceId: f.service.serviceId,
        customerAddressId: f.address.id,
        bookingType: 'SCHEDULED',
        scheduledAt: scheduledAt(),
      });
    expect(second.data[0]).toMatchObject({ available: false });
    expect(second.data[0].suggestedSlots.length).toBeGreaterThan(0);
  });
});
